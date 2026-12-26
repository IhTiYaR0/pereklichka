"""Собирает «Подражателя»: тело + отдельная голова.
blender -b -P blender/monster_merge.py -- refs/monster.glb refs/monster_head.glb refs/monster_full.glb"""
import sys, math
import bpy, bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

body_f, head_f, out_f = sys.argv[sys.argv.index("--") + 1:][:3]
TALL = 2.7                 # рост, м
HEAD = 0.252               # размер головы относительно тела ростом 1
HEAD_LOW = 0.268           # насколько низ головы ниже макушки старого капюшона
HEAD_TRIS = 22000
FACE_LIFT = 0.78           # меньше 1: светлее лицо, зубы и рот

bpy.ops.wm.read_factory_settings(use_empty=True)


def load(path, name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    ob = next(o for o in new if o.type == "MESH")
    ob.data.transform(ob.matrix_world); ob.parent = None; ob.matrix_world = Matrix()
    for o in new:
        if o is not ob:
            bpy.data.objects.remove(o)
    ob.name = name; ob.data.materials[0].name = name
    return ob


def box(ob):
    a = np.array([v.co[:] for v in ob.data.vertices])
    return a.min(0), a.max(0)


def pixels(ob):
    im = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image)
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(a)
    return im, a.reshape(im.size[1], im.size[0], 4)


def heal(ob, spots, pic):
    """Латает дырки: заливает отверстия и красит пятно цветом чистой кожи или ткани рядом."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    edges = [e for e in bm.edges if e.is_boundary]
    print("ИТОГ открытых рёбер", len(edges))
    filled = bmesh.ops.holes_fill(bm, edges=edges, sides=80)["faces"]
    print("ИТОГ залатано отверстий", len(filled))
    bmesh.ops.triangulate(bm, faces=filled)
    bm.normal_update(); bm.faces.ensure_lookup_table()
    uv = bm.loops.layers.uv.active
    tree = BVHTree.FromBMesh(bm)
    for origin, d, off, radius in spots:
        bm.faces.ensure_lookup_table()
        clean = tree.ray_cast(origin + off, d)
        side = d.cross(Vector((0, 0, 1))).normalized()
        rim, tones = [], []
        for k in range(14):                       # край латки лежит на целой коже вокруг дырки
            a = math.tau * k / 14
            h = tree.ray_cast(origin + (side * math.cos(a) + Vector((0, 0, 1)) * math.sin(a)) * radius, d)
            if h[0] is not None and abs(h[3] - clean[3]) < 0.08:
                rim.append(h[0] - d * 0.0003)
                t = bm.faces[h[2]].loops[0][uv].uv.copy()
                tones.append((t, pic[int(t.y % 1 * (pic.shape[0] - 1)), int(t.x % 1 * (pic.shape[1] - 1)), :3]))
        print("ИТОГ латка из точек", len(rim))
        if len(rim) < 6:
            continue
        mean = np.median([c for _, c in tones], axis=0)       # самый типичный цвет вокруг дырки
        src = min(tones, key=lambda x: float(np.abs(x[1] - mean).sum()))[0]
        mid_v = bm.verts.new(sum(rim, Vector()) / len(rim) - d * 0.0035)
        ring = [bm.verts.new(r) for r in rim]
        for a, b in zip(ring, ring[1:] + ring[:1]):
            f = bm.faces.new((mid_v, a, b)); f.normal_update(); f.smooth = True
            if f.normal.dot(d) > 0:
                f.normal_flip()
            for l in f.loops:
                l[uv].uv = src
    bm.to_mesh(ob.data); bm.free()


body, head = load(body_f, "body"), load(head_f, "head")

# --- голова: латки, упрощение, цвет под плащ
lo, hi = box(head); mid = Vector((lo + hi) / 2); px = 1.06 * (hi[2] - lo[2]) / 1000
heal(head, [
    (Vector((mid.x - 10 * px, lo[1] - 1, mid.z - 227 * px)), Vector((0, 1, 0)), Vector((0.045, 0, -0.01)), 0.0215),
    (Vector((mid.x + 40 * px, hi[1] + 1, mid.z + 343 * px)), Vector((0, -1, 0)), Vector((-0.07, 0, 0.0)), 0.028),
], pixels(head)[1])
mod = head.modifiers.new("d", "DECIMATE"); mod.ratio = HEAD_TRIS / sum(len(p.vertices) - 2 for p in head.data.polygons)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = head; head.select_set(True)
bpy.ops.object.modifier_apply(modifier="d")

ib, pb = pixels(body); ih, ph = pixels(head)


def yellow(p):
    return (p[..., 0] > 0.3) & (p[..., 0] > p[..., 2] * 2.2) & (p[..., 1] > p[..., 2] * 1.5)


mb, mh = pb[yellow(pb)][:, :3].mean(0), ph[yellow(ph)][:, :3].mean(0)
print("ИТОГ жёлтый тела", mb.round(2), "головы", mh.round(2))
w = np.clip((ph[..., 0] - ph[..., 2] * 1.7) * 6, 0, 1)[..., None]
ph[..., :3] = np.clip(ph[..., :3] * (1 + w * (mb / mh - 1)), 0, 1)
ph[..., :3] = np.where(w < 0.5, np.clip(ph[..., :3], 0, 1) ** FACE_LIFT, ph[..., :3])     # лицо должно читаться в сумерках
ih.pixels.foreach_set(ph.ravel()); ih.update(); ih.pack()

# --- тело: срезаем старый капюшон наклонной плоскостью (спереди ниже, сзади выше)
lo, hi = box(body); top, cx = hi[2], (lo[0] + hi[0]) / 2
bm = bmesh.new(); bm.from_mesh(body.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
neck = [v.co.y for v in bm.verts if abs(v.co.z - (top - 0.17)) < 0.02 and abs(v.co.x - cx) < 0.06]
cy = sum(neck) / len(neck)
gone = []
for f in bm.faces:
    p = f.calc_center_median()
    if abs(p.x - cx) < 0.088 and p.z > top - 0.185 + (p.y - cy) * 0.62:
        gone.append(f)
print("ИТОГ срезано граней", len(gone), "шея y", round(cy, 3))
bmesh.ops.delete(bm, geom=gone, context="FACES")
bm.to_mesh(body.data); bm.free()

# --- ставим голову
lo, hi = box(head)
c = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))
head.data.transform(Matrix.Translation((cx, cy + 0.004, top - HEAD_LOW)) @ Matrix.Scale(HEAD / (hi[2] - lo[2]), 4) @ Matrix.Translation(-c))

for o in (body, head):
    o.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
lo, hi = box(body); k = TALL / (hi[2] - lo[2])
body.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation((-cx, -cy, -lo[2])))
body.data.shade_smooth()
body.name = body.data.name = "monster"
print("ИТОГ треугольников", sum(len(p.vertices) - 2 for p in body.data.polygons), "рост", round(max(v.co.z for v in body.data.vertices), 2))
bpy.ops.export_scene.gltf(filepath=out_f, export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=92)
