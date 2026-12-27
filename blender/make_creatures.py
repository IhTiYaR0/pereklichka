"""Чудовища главы 1, вылеплены формулами. blender -b -P blender/make_creatures.py -- assets/creatures.glb [картинка]
crawler: на четвереньках, руки и ноги длинные, голова запрокинута. Ноги в игре двигает код (crawler.gd).
hollow: голова того, кто притворялся другом."""
import sys, os
import bpy, openvdb
import numpy as np
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]; out = os.path.abspath(a[0])
V = lambda *q: np.array(q, float)
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)


class Clay:
    """Половина тела (x >= 0), вторая зеркальная. Каждую часть считаем только в её коробке."""
    def __init__(s, lo, hi, h):
        s.lo, s.h = V(*lo), h; s.ax = [np.arange(l, u, h, dtype=np.float32) for l, u in zip(lo, hi)]; s.f = np.full([len(q) for q in s.ax], .05, np.float32)

    def box(s, lo, hi, pad):
        i = [slice(max(0, np.searchsorted(q, l - pad)), min(len(q), np.searchsorted(q, u + pad) + 1)) for q, l, u in zip(s.ax, lo, hi)]; return tuple(i), np.meshgrid(*[q[j] for q, j in zip(s.ax, i)], indexing="ij")

    def limb(s, p, q, r0, r1, k=.02, mid=0, wob=0, squash=(1, 1, 1)):
        p, q = V(*p), V(*q); i, (x, y, z) = s.box(np.minimum(p, q), np.maximum(p, q), max(r0, r1) + mid + .06); d = q - p; t = np.clip(((x - p[0]) * d[0] + (y - p[1]) * d[1] + (z - p[2]) * d[2]) / d.dot(d), 0, 1)
        r = r0 + (r1 - r0) * t + mid * np.sin(np.pi * t) ** 1.5
        if wob: r = r * (1 + wob * np.sin(t * 26 + 4 * x / .05) * np.sin(z * 90 + y * 70))
        g = np.sqrt(((x - p[0] - d[0] * t) * squash[0]) ** 2 + ((y - p[1] - d[1] * t) * squash[1]) ** 2 + ((z - p[2] - d[2] * t) * squash[2]) ** 2) - r; s.f[i] = smin(s.f[i], g.astype(np.float32), k)

    def ball(s, c, r, k=.02, cut=False, turn=0):
        c, r = V(*c), V(*r); i, (x, y, z) = s.box(c - r, c + r, .05); y0, z0 = y - c[1], z - c[2]; y1, z1 = y0 * np.cos(turn) - z0 * np.sin(turn), y0 * np.sin(turn) + z0 * np.cos(turn)
        g = (np.sqrt(((x - c[0]) / r[0]) ** 2 + (y1 / r[1]) ** 2 + (z1 / r[2]) ** 2) - 1) * r.min(); s.f[i] = -smin(-s.f[i], g.astype(np.float32), k) if cut else smin(s.f[i], g.astype(np.float32), k)

    def mesh(s, name, faces, smooth=2):
        g = openvdb.FloatGrid(); full = np.concatenate([s.f[:0:-1], s.f], 0); g.copyFromArray(np.clip(full, -.03, .03)); p, t, q = g.convertToPolygons(isovalue=0.0, adaptivity=0.0)
        p = np.asarray(p) * s.h + V(s.lo[0] - (len(s.ax[0]) - 1) * s.h, s.lo[1], s.lo[2]); me = bpy.data.meshes.new(name); me.from_pydata(np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1).tolist(), [], [tuple(f[::-1]) for f in q.tolist()] + [tuple(f[::-1]) for f in t.tolist()])
        o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.objects.active = o; n = len(me.polygons)
        m = o.modifiers.new("s", "SMOOTH"); m.factor = .4; m.iterations = smooth; bpy.ops.object.modifier_apply(modifier="s"); m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1, faces / (n * 2)); bpy.ops.object.modifier_apply(modifier="d"); o.data.shade_smooth(); print("ИТОГ", name, n, "->", len(o.data.polygons)); return o


def finish(o, marks):
    """Место в покое кладём в UV, метки в цвет: по ним рисует flesh.gdshader."""
    me = o.data; n = len(me.vertices); Q = np.empty(n * 3); me.vertices.foreach_get("co", Q); Q = Q.reshape(-1, 3); P = np.stack([Q[:, 0], Q[:, 2], -Q[:, 1]], 1); li = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", li)
    E = np.empty(len(me.edges) * 2, int); me.edges.foreach_get("vertices", E); E = E.reshape(-1, 2); N = np.empty(n * 3); me.vertices.foreach_get("normal", N); N = N.reshape(-1, 3); c = np.zeros(n); w = np.zeros(n)
    for i, j in ((0, 1), (1, 0)): d = Q[E[:, j]] - Q[E[:, i]]; np.add.at(c, E[:, i], (d * N[E[:, i]]).sum(1) / (np.linalg.norm(d, axis=1) + 1e-9)); np.add.at(w, E[:, i], 1)
    c = c / np.maximum(w, 1)
    for _ in range(3): s = c.copy(); k = np.ones(n); np.add.at(s, E[:, 0], c[E[:, 1]]); np.add.at(s, E[:, 1], c[E[:, 0]]); np.add.at(k, E[:, 0], 1); np.add.at(k, E[:, 1], 1); c = s / k
    hollow = np.clip(c * 3.2, 0, 1); ridge = np.clip(-c * 3.2, 0, 1); col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT"); col.data.foreach_set("color", np.stack([hollow, ridge, marks(P), np.ones(n)], 1).astype(np.float32).ravel()); me.color_attributes.active_color = col
    for nm, uv in (("a", P[:, [0, 1]]), ("b", P[:, [2, 1]])): me.uv_layers.new(name=nm).data.foreach_set("uv", uv[li].astype(np.float32).ravel())
    return P


bpy.ops.wm.read_factory_settings(use_empty=True)
# --- Ползун ---------------------------------------------------------------------
J = {"hip": (0, .56, .34), "waist": (0, .62, .12), "chest": (0, .64, -.16), "neck": (0, .62, -.36), "head": (0, .60, -.50), "jaw": (0, .60, -.70),
     "arm": (.155, .60, -.27), "fore": (.50, .84, -.40), "hand": (.66, .16, -.74), "palm": (.67, .05, -.84), "leg": (.105, .54, .34), "shin": (.44, .82, .44), "foot": (.52, .14, .74), "toe": (.53, .04, .85)}
c = Clay((0, -.03, -1.12), (.86, 1.02, 1.08), .0056)
c.limb(J["hip"], J["waist"], .092, .066, .03, squash=(.80, 1, 1)); c.limb(J["waist"], J["chest"], .066, .118, .04, squash=(.78, 1, 1)); c.limb(J["chest"], (0, .63, -.29), .118, .085, .04, squash=(.75, 1, 1)); c.limb((0, .63, -.30), J["head"], .048, .046, .03)
for i in range(9):                                                                        # рёбра
    z = .02 - i * .034; w = .128 - abs(i - 4.5) * .005
    for k in range(6): t0, t1 = k / 6 * 2.5 + .25, (k + 1) / 6 * 2.5 + .25; p = lambda t: (np.sin(t) * w, .635 + np.cos(t) * (.120 - .0 * t), z - .035 * np.sin(t)); c.limb(p(t0), p(t1), .0095, .0095, .010)
for i in range(17): z = .36 - i * .042; y = np.interp(-z, [-.34, -.12, .16, .36], [.56, .62, .64, .62]) + np.interp(-z, [-.36, -.1, .16, .36], [.098, .070, .122, .050]); c.ball((0, y + .004, z), (.013, .020, .013), .010)      # хребет
c.limb((.02, .74, -.18), (.15, .62, -.27), .030, .044, .03); c.limb((.045, .60, .33), J["leg"], .058, .056, .03); c.ball((0, .52, -.02), (.085, .075, .16), .04, cut=True)
# руки: тонкие, с узлами суставов и жилами
for p, q, r0, r1, m in (("arm", "fore", .034, .019, .006), ("fore", "hand", .021, .014, .008), ("leg", "shin", .044, .022, .007), ("shin", "foot", .024, .015, .010)):
    c.limb(J[p], J[q], r0, r1, .016, m, .03); a_, b_ = V(*J[p]), V(*J[q]); s_ = np.cross(b_ - a_, V(0, 0, 1)); s_ /= np.linalg.norm(s_)
    for w_ in (-1, 1): c.limb(a_ + s_ * r0 * .75 * w_, b_ + s_ * r1 * .8 * w_, .0085, .0055, .010)          # сухожилия
for n, r in (("fore", .031), ("shin", .036), ("hand", .021), ("foot", .025)): c.ball(J[n], (r, r, r), .018)
c.ball((.52, .88, -.40), (.020, .030, .020), .014); c.limb(J["hand"], J["palm"], .026, .036, .016, squash=(1, 1.25, 1)); c.limb(J["foot"], J["toe"], .030, .038, .018, squash=(1, 1.3, 1))
FI = {}
for i, (dx, dz, L) in enumerate(((-.085, .02, .10), (-.052, -.10, .185), (-.010, -.125, .205), (.034, -.115, .19), (.076, -.085, .155))):          # пальцы длинные, в три сустава
    b = V(*J["palm"]) + V(dx * .45, 0, -.02); d = V(dx, 0, dz - .02); d /= np.linalg.norm(d); k1, k2, tip = b + d * L * .42 + V(0, .045, 0), b + d * L * .78 + V(0, .015, 0), b + d * L + V(0, -.040, 0); c.limb(b, k1, .0135, .0105, .010); c.limb(k1, k2, .0105, .0085, .006); c.limb(k2, tip, .0085, .0032, .005); c.ball(k1, (.0135, .0135, .0135), .008)
for dx, L in ((-.045, .10), (-.015, .13), (.020, .125), (.050, .10)): b = V(*J["toe"]) + V(dx * .6, 0, .0); tip = b + V(dx * .5, -.030, L); c.limb(b, b + V(dx * .3, .028, L * .5), .0135, .010, .010); c.limb(b + V(dx * .3, .028, L * .5), tip, .010, .0035, .006)
# голова: вытянутый череп, рот до ушей, глаз нет
c.ball((0, .625, -.60), (.078, .080, .125), .02, turn=.15); c.ball((0, .565, -.67), (.058, .040, .080), .03, turn=-.10); c.ball((.052, .625, -.655), (.026, .018, .040), .02); c.ball((0, .655, -.70), (.030, .030, .040), .02)
c.ball((.034, .640, -.708), (.023, .017, .030), .010, cut=True); c.ball((.010, .612, -.735), (.006, .011, .020), .005, cut=True); c.ball((0, .578, -.725), (.054, .024, .085), .008, cut=True); c.ball((.050, .588, -.665), (.020, .012, .045), .008, cut=True)
for i in range(7):                                                                         # зубы
    x = .006 + i * .0078; z = -.742 + (x / .055) ** 2 * .055; c.limb((x, .606, z), (x * .98, .582 - .004 * (i % 2), z - .004), .0042, .0012, .002); c.limb((x, .556, z + .006), (x * .98, .575, z), .0038, .0012, .002)
o = c.mesh("crawler", 46000, 1); P = finish(o, lambda P: np.clip(np.where((np.abs(P[:, 0]) < .060) & (P[:, 2] < -.64) & (P[:, 2] > -.80) & (np.abs(P[:, 1] - .580) < .023), 1, 0) + ss(.30, .02, P[:, 1]) * .55, 0, 1))
arm = bpy.data.armatures.new("crawler_rig"); rig = bpy.data.objects.new("crawler_rig", arm); bpy.context.scene.collection.objects.link(rig); bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode="EDIT"); cv = lambda p: Vector((p[0], -p[2], p[1]))
B_ = [("hip", J["hip"], J["waist"], None), ("chest", J["waist"], J["neck"], "hip"), ("neck", J["neck"], J["head"], "chest"), ("head", J["head"], J["jaw"], "neck")]
mir = lambda p, s: (p[0] * s, p[1], p[2])
for n, s in (("L", 1), ("R", -1)): B_ += [("arm" + n, mir(J["arm"], s), mir(J["fore"], s), "chest"), ("fore" + n, mir(J["fore"], s), mir(J["hand"], s), "arm" + n), ("hand" + n, mir(J["hand"], s), mir((.67, .0, -.98), s), "fore" + n), ("leg" + n, mir(J["leg"], s), mir(J["shin"], s), "hip"), ("shin" + n, mir(J["shin"], s), mir(J["foot"], s), "leg" + n), ("foot" + n, mir(J["foot"], s), mir((.53, .0, .96), s), "shin" + n)]
for n, h, t, p in B_:
    e = arm.edit_bones.new(n); e.head, e.tail = cv(h), cv(t)
    if p: e.parent = arm.edit_bones[p]
bpy.ops.object.mode_set(mode="OBJECT")


def near(p, q): p, q = V(*p), V(*q); d = q - p; t = np.clip(((P - p) @ d) / d.dot(d), 0, 1); return np.linalg.norm(P - p - t[:, None] * d, axis=1)


D = np.stack([near(h, t) for _, h, t, _ in B_], 1); names = [q[0] for q in B_]
for i, n in enumerate(names):
    if n[-1] in "LR" and n not in ("neck",): D[(P[:, 0] > .02) if n[-1] == "R" else (P[:, 0] < -.02), i] = 9
trunk = np.abs(P[:, 0]) < .13
for i, n in enumerate(names):
    if n[-1] in "LR" and not n.startswith(("arm", "leg")): D[trunk, i] = 9
    if n in ("hip", "chest", "neck", "head"): D[np.abs(P[:, 0]) > .24, i] = 9
W = 1 / (D + .008) ** 5; W /= W.sum(1, keepdims=True); E = np.empty(len(o.data.edges) * 2, int); o.data.edges.foreach_get("vertices", E); E = E.reshape(-1, 2); cnt = np.bincount(E.ravel(), minlength=len(P))[:, None] + 1
for _ in range(6): A = W.copy(); np.add.at(A, E[:, 0], W[E[:, 1]]); np.add.at(A, E[:, 1], W[E[:, 0]]); W = A / cnt
top = np.argsort(-W, 1)[:, :4]; T = np.zeros_like(W); np.put_along_axis(T, top, np.take_along_axis(W, top, 1), 1); T /= T.sum(1, keepdims=True)
for i, n in enumerate(names):
    g = o.vertex_groups.new(name=n)
    for v in np.nonzero(T[:, i] > .01)[0]: g.add([int(v)], float(T[v, i]), "REPLACE")
o.parent = rig; o.modifiers.new("a", "ARMATURE").object = rig
# --- Пустое лицо: голова в шапке, а вместо лица провал ------------------------------
h = Clay((0, -.17, -.20), (.15, .20, .16), .0030)
h.ball((0, .030, .0), (.092, .125, .108), .02); h.ball((0, -.055, -.028), (.070, .070, .080), .03); h.limb((0, -.09, .02), (0, -.17, .035), .058, .064, .02); h.ball((.093, .0, .012), (.012, .030, .018), .01)
for i, (r, z) in enumerate(((.076, -.108), (.060, -.092), (.046, -.074), (.033, -.054), (.022, -.034), (.013, -.012))): h.ball((0, -.012 + i * .002, z), (r, r * 1.28, .024), .006, cut=True)          # воронка кольцами
for i in range(11):                                                                       # края порваны
    t = .1 + i * .29; x, y = np.sin(t) * .074, -.012 + np.cos(t) * .094; h.limb((x, y, -.094 + abs(x) * .25), (x * .62, -.012 + (y + .012) * .62, -.118 - .012 * (i % 3)), .0075, .0014, .004)
q = h.mesh("hollow", 15000, 1); finish(q, lambda P: ss(-.085, -.055, P[:, 2]) * ss(.085, .06, np.hypot(P[:, 0], (P[:, 1] + .01) * .8)) * (P[:, 2] < .0))
bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="NONE"); print("ИТОГ готово", os.path.getsize(out) // 1024, "КБ")
if len(a) > 1:
    m = bpy.data.materials.new("m"); m.use_nodes = True; n = m.node_tree; b = n.nodes["Principled BSDF"]; b.inputs[0].default_value = (.42, .36, .30, 1); b.inputs["Roughness"].default_value = .38
    for k in (o, q): k.data.materials.clear(); k.data.materials.append(m)
    q.location = (1.35, .1, .62); q.scale = (2.6,) * 3; sc = bpy.context.scene; w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.05, .06, .075, 1)
    for e, r in ((3.6, (.9, .3, .6)), (1.0, (1.2, 0, -2.2))): l = bpy.data.lights.new("s", "SUN"); l.energy = e; lo_ = bpy.data.objects.new("s", l); lo_.rotation_euler = r; sc.collection.objects.link(lo_)
    r = sc.render; r.engine = "BLENDER_EEVEE"; r.resolution_x = 1500; r.resolution_y = 900
    for i, (p, t) in enumerate((((1.2, 2.6, 1.1), (.45, .1, .45)), ((-.35, 1.65, .62), (0, .62, .60)))): cm = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cm); cm.location = p; cm.rotation_euler = (Vector(t) - cm.location).to_track_quat("-Z", "Y").to_euler(); sc.camera = cm; r.filepath = a[1].replace(".png", f"{i}.png"); bpy.ops.render.render(write_still=True)
