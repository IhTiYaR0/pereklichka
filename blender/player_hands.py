"""Руки от первого лица, вылеплены формулами: пять пальцев, суставы, перчатка, рукав.
Правая: пальцы вперёд (-Z игры), ладонь вниз, большой палец слева. Левая зеркальная.
blender -b -P blender/player_hands.py -- assets/player/hands.glb"""
import sys, os
import bpy
import numpy as np
import openvdb
from mathutils import Vector

out = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
V = lambda *a: np.array(a, float)
# палец: точки суставов и радиусы. Метры, оси игры.
FINGERS = {
    "index": ([V(-.031, .002, -.094), V(-.0375, .003, -.137), V(-.040, .001, -.163), V(-.041, -.002, -.184)], (.0112, .0102, .0094, .0082)),
    "middle": ([V(-.0095, .005, -.099), V(-.0105, .006, -.146), V(-.0110, .004, -.175), V(-.0112, .000, -.197)], (.0114, .0104, .0096, .0084)),
    "ring": ([V(.0120, .003, -.094), V(.0160, .004, -.137), V(.0180, .002, -.165), V(.0190, -.002, -.186)], (.0110, .0099, .0091, .0080)),
    "pinky": ([V(.0320, -.002, -.084), V(.0405, -.002, -.117), V(.0440, -.004, -.138), V(.0460, -.007, -.156)], (.0100, .0089, .0082, .0072)),
    "thumb": ([V(-.0240, -.010, -.026), V(-.0480, -.019, -.061), V(-.0620, -.023, -.092), V(-.0700, -.025, -.115)], (.0165, .0133, .0120, .0100)),
}
H = .0014
lo, hi = V(-.10, -.075, -.215), V(.09, .075, .30)
ax = [np.arange(lo[i], hi[i], H, dtype=np.float32) for i in range(3)]
X, Y, Z = np.meshgrid(*ax, indexing="ij")


def seg(a, b, ra, rb, flat=1.0, p=None):
    x, y, z = p or (X, Y, Z)
    d = b - a; f = V(1, flat, 1)
    t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1] + (z - a[2]) * d[2]) / d.dot(d), 0, 1)
    q = np.sqrt((x - a[0] - d[0] * t) ** 2 + ((y - a[1] - d[1] * t) * flat) ** 2 + (z - a[2] - d[2] * t) ** 2)
    return q - (ra + (rb - ra) * t), t


def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


# --- пальцы
chains = {}
for name, (p, r) in FINGERS.items():
    d = None
    for i in range(3):
        s, _ = seg(p[i], p[i + 1], r[i], r[i + 1]); d = s if d is None else smin(d, s, .003)
    for i in (1, 2):                                                             # чуть заметный сгиб, без шишек
        axis = p[i + 1] - p[i]; axis /= np.linalg.norm(axis)
        u = (X - p[i][0]) * axis[0] + (Y - p[i][1]) * axis[1] + (Z - p[i][2]) * axis[2]
        d += np.exp(-(u / .0050) ** 2) * (1 - ss(-.005, .003, Y - p[i][1])) * .0007
    for i in range(3):                                                           # подушечка: палец снизу полнее
        m = (p[i] + p[i + 1]) / 2 - V(0, .0016, 0); d = smin(d, np.sqrt((X - m[0]) ** 2 + (Y - m[1]) ** 2 + ((Z - m[2]) * .55) ** 2) - (r[i] + r[i + 1]) / 2 * .97, .004)
    chains[name] = d
# --- ладонь: пястные кости, подушки
palm = None
for name, wx, w in (("index", -.019, .0135), ("middle", -.006, .0140), ("ring", .008, .0135), ("pinky", .020, .0125)):
    s, _ = seg(V(wx, -.001, -.004), FINGERS[name][0][0] + V(0, -.002, .004), .0165, w)
    palm = s if palm is None else smin(palm, s, .012)
for c, r in ((V(-.026, -.013, -.045), .0175), (V(.023, -.012, -.036), .0150), (V(.000, -.008, -.080), .0135)):
    palm = smin(palm, np.sqrt((X - c[0]) ** 2 + ((Y - c[1]) * 1.25) ** 2 + ((Z - c[2]) * .62) ** 2) - r, .012)
for name in ("index", "middle", "ring", "pinky"):                                # костяшки кулака
    c = FINGERS[name][0][0] + V(0, .0055, .002)
    palm = smin(palm, np.sqrt((X - c[0]) ** 2 + (Y - c[1]) ** 2 + (Z - c[2]) ** 2) - .0066, .010)
hand = palm
fingers = np.minimum.reduce([chains[n] for n in ("index", "middle", "ring", "pinky")])
hand = smin(hand, fingers, .0055)
hand = smin(hand, chains["thumb"], .012)
# Накладка на костяшках: мягкая пластина с прострочкой
padc = smin(np.abs(X - .001) - .037, 0 * X - 9, .001); padz = np.abs(Z + .080 + .10 * (X - .0) ** 2 * 9) - .0150
q = np.sqrt(np.maximum(padc + .006, 0) ** 2 + np.maximum(padz + .006, 0) ** 2) - .006      # скруглённый прямоугольник
pad = np.maximum(q, np.maximum(hand - .0024, -hand - .003)); pad = np.where(Y > .004, pad, 9)
seam = np.exp(-((q + .0032) / .0007) ** 2) * (Y > .004) * .0007
hand = smin(hand, pad + seam, .0012)
# Шов сбоку ладони и вдоль большого пальца
edge = np.exp(-((Y + .003) / .0009) ** 2) * ss(-.080, -.070, Z) * ss(.008, -.004, Z)
hand = hand + edge * .0008
# --- запястье, вязаная манжета
ang = np.arctan2(Y, X)
el = np.sqrt((X * .86) ** 2 + (Y * 1.14) ** 2)
wrist = np.maximum(el - (.0235 + .002 * ss(.0, .04, Z)), np.maximum(-Z - .010, Z - .075))
hand = smin(hand, wrist, .014)
cuff = np.maximum(np.abs(el - (.0285 + .0035 * ss(.0, .05, Z) + .0008 * np.cos(ang * 40))) - .0022, np.abs(Z - .034) - .026)
strap = np.maximum(np.abs(el - .0322) - .0022, np.abs(Z - .020) - .0075)          # ремешок
glove = smin(np.minimum(hand, 9), cuff, .003); glove = smin(glove, strap, .0012)
# --- рукав: плотная ткань, складки, отвёрнутый край
base = .0405 + .0190 * ss(.045, .30, Z)
fold = .0030 * np.sin(Z * 105 + 1.3 * np.sin(ang + .6) + .7 * np.sin(ang * 2)) * (.45 + .55 * np.sin(ang * 1 + Z * 14)) * ss(.062, .10, Z) + .0016 * np.sin(Z * 210 + ang * 2.0 + 2) * np.sin(ang * 1.5 + 1) * ss(.07, .10, Z)
sx = X - .0; sy = Y + .002
rs = np.sqrt((sx * .95) ** 2 + (sy * 1.05) ** 2)
sleeve = np.maximum(np.abs(rs - (base + fold)) - .0021, np.maximum(.046 - Z, Z - .294))
hem = np.maximum(np.abs(rs - .0418) - .0036, np.abs(Z - .054) - .0085)            # подгиб
stitch = np.exp(-((Z - .0605) / .0009) ** 2) * .0012
sleeve = smin(sleeve, hem, .003) + stitch
band = np.maximum(np.abs(rs - (base + fold * .7 + .0020)) - .0016, np.abs(Z - .150) - .0150)   # светлая полоса
sleeve = np.minimum(sleeve, band)
full = np.minimum(glove, sleeve)

for zz in (-.05, -.065, -.08, -.095):
    k = int((zz - lo[2]) / H); print("ИТОГ ладонь", zz, [round(float(lo[1] + H * np.argmax(hand[int((xx - lo[0]) / H), :, k] < 0)), 4) for xx in (-.03, -.015, 0, .015, .03)])
grid = openvdb.FloatGrid(); grid.copyFromArray(np.clip(full, -.01, .01).astype(np.float32))
pts, tris, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
pts = lo + np.asarray(pts) * H
faces = [tuple(q[::-1]) for q in quads.tolist()] + [tuple(t[::-1]) for t in tris.tolist()]
print("ИТОГ сетка", len(pts), len(faces))


def sample(field, P):
    i = np.clip(np.round((P - lo) / H).astype(int), 0, np.array(field.shape) - 1); return field[i[:, 0], i[:, 1], i[:, 2]]


def build(side):
    sg = 1 if side == "R" else -1
    me = bpy.data.meshes.new("hand_" + side)
    conv = lambda P: np.stack([P[:, 0] * sg, -P[:, 2], P[:, 1]], 1)              # оси Blender: экспорт вернёт
    me.from_pydata(conv(pts).tolist(), [], faces if sg == 1 else [f[::-1] for f in faces]); me.update()
    ob = bpy.data.objects.new("hand_" + side, me); bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    m = ob.modifiers.new("s", "SMOOTH"); m.factor = .4; m.iterations = 5; bpy.ops.object.modifier_apply(modifier="s")
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = min(1, 52000 / (len(faces) * 2)); bpy.ops.object.modifier_apply(modifier="d")
    me = ob.data; me.shade_smooth()
    n = len(me.vertices); Q = np.empty(n * 3); me.vertices.foreach_get("co", Q); Q = Q.reshape(-1, 3)
    P = np.stack([Q[:, 0] * sg, Q[:, 2], -Q[:, 1]], 1)
    # Метки: R кожа, G рукав, B светлая полоса, A впадины. Место в покое кладём в UV: по нему рисует шейдер.
    slv = sample(sleeve, P) < sample(glove, P); strip = slv & (np.abs(P[:, 2] - .150) < .0155) & (sample(band, P) < .0012)
    fz = P[:, 2]; lea = ((sample(q, P) < -.0002) & (P[:, 1] > .006)) | (np.abs(fz - .020) < .0078)
    near = np.sort(np.stack([sample(c, P) for c in chains.values()], 1), 1); cav = 1 - np.clip(near[:, 1] / .012, 0, 1) * 1
    cav = np.where(slv, 0, np.clip(cav * 1.4 - .4, 0, 1) * .6); cav = np.maximum(cav, np.where(~slv & (fz > .040), 1, 0)); cav = np.maximum(cav, np.where(slv & (np.abs(fz - .0605) < .0016), .7, 0))
    col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    col.data.foreach_set("color", np.stack([lea & ~slv, slv, strip, 1 - cav], 1).astype(np.float32).ravel())
    me.color_attributes.active_color = col
    li = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", li)
    for nm, uv in (("rest_a", P[:, [0, 1]]), ("rest_b", P[:, [2, 1]])):
        me.uv_layers.new(name=nm).data.foreach_set("uv", uv[li].astype(np.float32).ravel())
    # Кости
    ar = bpy.data.armatures.new("arm_" + side); rig = bpy.data.objects.new("arm_" + side, ar); bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode="EDIT")
    c1 = lambda p: Vector((p[0] * sg, -p[2], p[1]))

    def bone(name, a, b, parent, up):
        e = ar.edit_bones.new(name); e.head, e.tail = c1(a), c1(b); e.align_roll(Vector((up[0] * sg, -up[2], up[1])))
        if parent: e.parent = ar.edit_bones[parent]
    bone("fore", V(0, 0, .29), V(0, 0, .02), None, V(0, 1, 0)); bone("palm", V(0, 0, .02), V(0, 0, -.08), "fore", V(0, 1, 0))
    for name, (p, r) in FINGERS.items():
        for i in range(3):
            bone(f"{name}{i}", p[i], p[i + 1], "palm" if i == 0 else f"{name}{i - 1}", V(-.55, .80, .0) if name == "thumb" else V(0, 1, 0))
    bpy.ops.object.mode_set(mode="OBJECT")
    W = {"fore": ss(-.004, .040, fz)}; W["palm"] = 1 - W["fore"]
    D = np.stack([sample(c, P) for c in chains.values()], 1); own = D.argmin(1)
    for k, (name, (p, r)) in enumerate(FINGERS.items()):
        mine = own == k
        def along(j):
            a = (p[j] - p[j - 1]) / np.linalg.norm(p[j] - p[j - 1]) if j else V(0, 0, 0)
            b = (p[j + 1] - p[j]) / np.linalg.norm(p[j + 1] - p[j]); ax_ = a + b; ax_ /= np.linalg.norm(ax_)
            return (P - p[j]) @ ax_
        w0 = ss(-.012, .010, along(0)) if name != "thumb" else ss(-.006, .022, along(0)) * ss(.020, .002, D[:, k])
        w1 = ss(-.007, .007, along(1)); w2 = ss(-.006, .006, along(2))
        w0 = w0 * mine if name != "thumb" else w0 * np.where(mine, 1, .0)
        a = [w0 * (1 - w1), w0 * w1 * (1 - w2), w0 * w1 * w2]
        for i in range(3): W[f"{name}{i}"] = a[i]
        W["palm"] = W["palm"] * (1 - w0)
    # Сгладить веса по соседям, чтобы складка у корня пальца не рвалась
    E = np.empty(len(me.edges) * 2, int); me.edges.foreach_get("vertices", E); E = E.reshape(-1, 2)
    names = list(W); M = np.stack([W[k] for k in names], 1); M[slv] = 0; M[slv, names.index("fore")] = 1
    cnt = np.bincount(E.ravel(), minlength=n)[:, None] + 1
    for _ in range(3):
        A = M.copy(); np.add.at(A, E[:, 0], M[E[:, 1]]); np.add.at(A, E[:, 1], M[E[:, 0]]); M = A / cnt
    keep = np.argsort(-M, 1)[:, :4]; T = np.zeros_like(M); np.put_along_axis(T, keep, np.take_along_axis(M, keep, 1), 1); T /= T.sum(1, keepdims=True)
    for j, nm in enumerate(names):
        g = ob.vertex_groups.new(name=nm)
        for i in np.nonzero(T[:, j] > .004)[0]: g.add([int(i)], float(T[i, j]), "REPLACE")
    ob.parent = rig; ob.modifiers.new("a", "ARMATURE").object = rig
    print("ИТОГ", side, len(me.polygons), Q.min(0).round(3), Q.max(0).round(3))


bpy.ops.wm.read_factory_settings(use_empty=True)
for s in "RL": build(s); bpy.ops.object.select_all(action="DESELECT")
bpy.ops.object.select_all(action="SELECT")
os.makedirs(os.path.dirname(out), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="NONE")
print("ИТОГ готово", os.path.getsize(out) // 1024, "КБ")
