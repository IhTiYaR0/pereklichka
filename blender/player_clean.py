"""Чистит модель игрока: рост, гладкость, глаза с картинки, маска куртки.
blender -b -P blender/player_clean.py -- refs/player.glb refs/player_front.jpg refs/player_clean.blend assets/player"""
import sys, os
import bpy, bmesh
import numpy as np
from mathutils import Matrix

src, photo, out, tex_dir = sys.argv[sys.argv.index("--") + 1:][:4]
HEIGHT = 1.78
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
body = next(o for o in sc.objects if o.type == "MESH")
body.data.transform(body.matrix_world); body.parent = None; body.matrix_world = Matrix(); body.name = "player"
for o in list(sc.objects):
    if o is not body:
        bpy.data.objects.remove(o)
P = np.array([v.co[:] for v in body.data.vertices]); lo, hi = P.min(0), P.max(0)
k = HEIGHT / (hi[2] - lo[2])
body.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])))
bm = bmesh.new(); bm.from_mesh(body.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
bm.to_mesh(body.data); bm.free()
body.data.shade_smooth(); body.data.set_sharp_from_angle(angle=1.0)
if body.data.has_custom_normals:
    bpy.context.view_layer.objects.active = body; bpy.ops.mesh.customdata_custom_splitnormals_clear()


def pixels(im):
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(a)
    return a.reshape(im.size[1], im.size[0], 4)[..., :3].copy()


def skin(c):
    """Похоже ли на кожу: теплее серого, но не красная куртка."""
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    return (r > .24) & (r > g * 1.08) & (g > b * 1.02) & (r < g * 2.0)


im = next(n.image for n in body.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image)
T = pixels(im); H, W = T.shape[:2]
F = pixels(bpy.data.images.load(os.path.abspath(photo)))[::-1]          # строки сверху вниз
fh, fw = F.shape[:2]

# --- Точки текстуры лица и где они в пространстве
me = body.data; uv = me.uv_layers.active.data
rows = []
for p in me.polygons:
    co = [me.vertices[i].co for i in p.vertices]
    if min(c.z for c in co) < HEIGHT * .86 or p.normal.y > -.15:
        continue
    t = np.array([uv[l].uv[:] for l in p.loop_indices]) * (W, H); c3 = np.array([c[:] for c in co])
    x0, y0 = np.floor(t.min(0) - 1).astype(int); x1, y1 = np.ceil(t.max(0) + 1).astype(int)
    X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
    m = np.array([t[0] - t[2], t[1] - t[2]]).T
    if abs(np.linalg.det(m)) < 1e-6:
        continue
    ab = np.linalg.inv(m) @ np.stack([X.ravel() + .5 - t[2, 0], Y.ravel() + .5 - t[2, 1]])
    w = np.vstack([ab, 1 - ab.sum(0)]); ok = (w > -.06).all(0)
    rows.append(np.column_stack([X.ravel()[ok] % W, Y.ravel()[ok] % H, (w[:, ok].T @ c3)[:, [0, 2]]]))
R = np.vstack(rows); tx, ty = R[:, 0].astype(int), R[:, 1].astype(int); px, pz = R[:, 2], R[:, 3]
s = skin(T[ty, tx]) & (abs(px) < .09)
mz = np.percentile(pz[s], [3, 97]); mx = np.percentile(px[s], [3, 97])
head = np.zeros((fh, fw), bool); head[int(fh * .06):int(fh * .17), int(fw * .4):int(fw * .6)] = True
yy, xx = np.nonzero(skin(F) & head)
fz = np.percentile(yy, [3, 97]); fx = np.percentile(xx, [3, 97])
print("ИТОГ лицо модели z", mz.round(3), "x", mx.round(3), "| на картинке y", fz.round(), "x", fx.round(), "точек", int(s.sum()))
u = (px - mx[0]) / (mx[1] - mx[0]); v = (mz[1] - pz) / (mz[1] - mz[0])
gx, gy = fx[0] + u * (fx[1] - fx[0]), fz[0] + v * (fz[1] - fz[0])
ix, iy = np.clip(gx, 1, fw - 3), np.clip(gy, 1, fh - 3); a, b = (ix % 1)[:, None], (iy % 1)[:, None]; ix, iy = ix.astype(int), iy.astype(int)
C = (F[iy, ix] * (1 - a) + F[iy, ix + 1] * a) * (1 - b) + (F[iy + 1, ix] * (1 - a) + F[iy + 1, ix + 1] * a) * b
edge = np.minimum(np.minimum(u, 1 - u) / .12, np.minimum(v + .04, 1.04 - v) / .14).clip(0, 1)[:, None]
T[ty, tx] = T[ty, tx] * (1 - edge) + C * .82 * edge

# --- Куртка: маска, чтобы красить её в игре. Сама куртка в текстуре становится серой
Z = np.full((H, W), -1.0, np.float32)                       # высота на теле для каждой точки текстуры
for p in me.polygons:
    t = np.array([uv[l].uv[:] for l in p.loop_indices]) * (W, H); z = np.array([me.vertices[i].co.z for i in p.vertices])
    x0, y0 = np.floor(t.min(0) - 2).astype(int).clip(0); x1, y1 = (np.ceil(t.max(0) + 2).astype(int)).clip(None, W - 1)
    m = np.array([t[0] - t[2], t[1] - t[2]]).T
    if abs(np.linalg.det(m)) < 1e-6:
        continue
    X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
    ab = np.linalg.inv(m) @ np.stack([X.ravel() + .5 - t[2, 0], Y.ravel() + .5 - t[2, 1]]); w = np.vstack([ab, 1 - ab.sum(0)])
    ok = (w > -.12).all(0); Z[Y.ravel()[ok], X.ravel()[ok]] = (w.T @ z)[ok]
r, g, b = T[..., 0], T[..., 1], T[..., 2]
ratio = r / np.maximum(np.maximum(g, b), 1e-3)
red = np.clip((ratio - 1.22) / .28, 0, 1) * np.clip((r - .05) / .05, 0, 1)
red *= ((Z > .76) & (Z < HEIGHT * .872)) | ((Z >= HEIGHT * .872) & (ratio > 1.9))   # выше лицо, его не красим
for _ in range(2):                                          # без крапинок
    red = (red + np.roll(red, 1, 0) + np.roll(red, -1, 0) + np.roll(red, 1, 1) + np.roll(red, -1, 1)) / 5
os.makedirs(tex_dir, exist_ok=True)
med = np.median(r[red > .9]); print("ИТОГ куртка", round(float((red > .5).mean()), 3), "яркость", round(float(med), 3))
grey = np.clip((r / med) ** .8 * .6, 0, 1)
base = np.clip(T * 1.45, 0, 1); base = base * (1 - red[..., None]) + np.repeat(grey[..., None], 3, 2) * red[..., None]


def save(name, rgb):
    o = bpy.data.images.new(name, W, H); o.pixels.foreach_set(np.dstack([rgb, np.ones((H, W))]).astype(np.float32).ravel())
    o.filepath_raw = os.path.abspath(f"{tex_dir}/{name}.png"); o.file_format = "PNG"; o.save(); return o


col = save("player", base); save("player_mask", np.repeat(red[..., None], 3, 2))
print("ИТОГ граней", len(me.polygons), "точек", len(me.vertices))
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out))
