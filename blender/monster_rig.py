"""Скелет и движения «Подражателя».
blender -b -P blender/monster_rig.py -- refs/monster_full.glb refs/monster_rigged.glb [папка для кадров]"""
import sys, math, random
import bpy
import numpy as np
from mathutils import Vector, Matrix, Quaternion

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[:2]
FPS = 30
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene; sc.render.fps = FPS
bpy.ops.import_scene.gltf(filepath=src)
body = next(o for o in sc.objects if o.type == "MESH")
body.data.transform(body.matrix_world); body.parent = None; body.matrix_world = Matrix(); body.name = "monster"
for o in list(sc.objects):
    if o is not body:
        bpy.data.objects.remove(o)
P = np.array([v.co[:] for v in body.data.vertices])
mid = (P.min(0) + P.max(0)) / 2

# --- Суставы. x, z сняты с вида спереди, y уточняем по самому телу
J = {
    "pelvis": (0, .06, 1.09), "spine1": (0, .06, 1.36), "spine2": (0, .06, 1.66), "chest": (0, .06, 1.92), "neck": (0, .03, 2.12), "head": (0, -.01, 2.27), "headend": (0, -.03, 2.68),
    "clav.L": (.07, .05, 2.10), "arm.L": (.27, .06, 2.17), "fore.L": (.355, .10, 1.65), "hand.L": (.44, -.03, 1.235), "fing.L": (.43, -.09, 1.03), "fingend.L": (.38, -.13, .87),
    "hip.L": (.18, .04, 1.08), "shin.L": (.185, .02, .74), "foot.L": (.21, .075, .13), "toe.L": (.225, -.09, .045), "toeend.L": (.23, -.2, .035),
}
J = {k: Vector(v) + Vector((mid[0], mid[1], 0)) for k, v in J.items()}
for k in list(J):
    if k.endswith(".L"):
        v = J[k]; J[k[:-1] + "R"] = Vector((2 * mid[0] - v.x, v.y, v.z))
for n, r in (("fore", .13), ("hand", .12), ("shin", .13), ("foot", .12)):
    for s in "LR":
        c = J[f"{n}.{s}"]
        near = P[(abs(P[:, 2] - c.z) < .035) & (np.hypot(P[:, 0] - c.x, P[:, 1] - c.y) < r * 1.6)]
        if len(near) > 8:
            c.x, c.y = (near[:, 0].min() + near[:, 0].max()) / 2, (near[:, 1].min() + near[:, 1].max()) / 2
        print("ИТОГ сустав", n, s, [round(x, 2) for x in c])

BONES = [("pelvis", "spine1", None), ("spine1", "spine2", "pelvis"), ("spine2", "chest", "spine1"), ("chest", "neck", "spine2"), ("neck", "head", "chest"), ("head", "headend", "neck")]
for s in "LR":
    BONES += [(f"clav.{s}", f"arm.{s}", "chest"), (f"arm.{s}", f"fore.{s}", f"clav.{s}"), (f"fore.{s}", f"hand.{s}", f"arm.{s}"), (f"hand.{s}", f"fing.{s}", f"fore.{s}"), (f"fing.{s}", f"fingend.{s}", f"hand.{s}"),
              (f"hip.{s}", f"shin.{s}", "pelvis"), (f"shin.{s}", f"foot.{s}", f"hip.{s}"), (f"foot.{s}", f"toe.{s}", f"shin.{s}"), (f"toe.{s}", f"toeend.{s}", f"foot.{s}")]
arm = bpy.data.objects.new("skeleton", bpy.data.armatures.new("skeleton")); sc.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for n, tail, parent in BONES:
    b = arm.data.edit_bones.new(n); b.head, b.tail = J[n], J[tail]
    if parent:
        b.parent = arm.data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
NAMES = [b[0] for b in BONES]; PARENT = {b[0]: b[2] for b in BONES}
REST = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}

# --- Веса: рукав и пола плаща почти касаются, поэтому сначала узнаём,
#     какие точки по поверхности ведут к кисти, а какие к стопе
import heapq
key, node = {}, np.empty(len(P), int)
for i, c in enumerate(np.round(P / 2e-4).astype(int)):
    node[i] = key.setdefault(tuple(c), len(key))
Q = np.zeros((len(key), 3)); Q[node] = P
near = [set() for _ in key]
for e in body.data.edges:
    a, b = node[e.vertices[0]], node[e.vertices[1]]
    if a != b:
        near[a].add(b); near[b].add(a)


Nrm = np.zeros((len(Q), 3))
for v in body.data.vertices:
    Nrm[node[v.index]] += v.normal[:]
Nrm /= np.maximum(np.linalg.norm(Nrm, axis=1, keepdims=True), 1e-9)
ARMPIT = 1.95


def outward(s):
    """Рукав смотрит наружу от кости руки, а бок плаща смотрит на неё: так их и различаем."""
    pts = [np.array(J[f"{n}.{s}"]) for n in ("arm", "fore", "hand", "fing", "fingend")]
    best, res = np.full(len(Q), 1e9), np.zeros(len(Q))
    for a, b in zip(pts, pts[1:]):
        d = b - a; t = np.clip(((Q - a) @ d) / (d @ d), 0, 1); v = Q - a - t[:, None] * d; l = np.linalg.norm(v, axis=1)
        k = l < best; best[k] = l[k]; res[k] = ((v * Nrm).sum(1) / np.maximum(l, 1e-6))[k]
    return (res > -.15) & (best < .24)


def spread(seeds, inside=None):
    d = np.full(len(Q), 1e9); heap = [(0.0, i) for i in seeds]; d[list(seeds)] = 0
    while heap:
        x, i = heapq.heappop(heap)
        if x > d[i]:
            continue
        for k in near[i]:
            if inside is not None and not inside[k]:
                continue
            y = x + float(np.linalg.norm(Q[i] - Q[k]))
            if y < d[k]:
                d[k] = y; heapq.heappush(heap, (y, k))
    return d


X = Q[:, 0] - mid[0]
label = np.full(len(Q), "", object)
for s, sg in (("L", 1), ("R", -1)):
    for kind, seed, tip, lim in (("arm", (Q[:, 2] < 1.0) & (X * sg > .3), J[f"fingend.{s}"], 2.36), ("leg", (Q[:, 2] < .12) & (X * sg > 0), J[f"foot.{s}"], 1.25)):
        inside = (outward(s) | (Q[:, 2] > ARMPIT) | (Q[:, 2] < 1.15)) & (X * sg > .2) if kind == "arm" else None
        geo = spread(np.flatnonzero(seed), inside); straight = np.linalg.norm(Q - np.array(tip), axis=1)
        ok = (geo < straight * 1.17 + .1) & (Q[:, 2] < lim) & (X * sg > (.2 if kind == "arm" else -.02))
        label[ok] = f"{kind}.{s}"
        print("ИТОГ часть", kind, s, int(ok.sum()))


# Одиночные точки, зажатые среди чужих, относим к соседям
for _ in range(3):
    for i in np.flatnonzero(Q[:, 2] > 1.15):
        votes = [label[k] for k in near[i]]
        if votes and votes.count(label[i]) * 3 < len(votes):
            label[i] = max(set(votes), key=votes.count)
is_arm = np.array([str(l).startswith("arm") for l in label])


def torn(a, b):
    return is_arm[a] != is_arm[b] and Q[a, 2] < ARMPIT and Q[b, 2] < ARMPIT


for a in range(len(Q)):
    near[a] = {b for b in near[a] if not torn(a, b)}
webs = [p.index for p in body.data.polygons if any(torn(node[p.vertices[k]], node[p.vertices[k - 1]]) for k in range(3))]
print("ИТОГ разрезано склеек", len(webs))


def seg(a, b):
    a, b = np.array(a), np.array(b); d = b - a
    t = np.clip(((Q - a) @ d) / (d @ d), 0, 1)
    return np.linalg.norm(Q - a - t[:, None] * d, axis=1)


index = {n: i for i, n in enumerate(NAMES)}
D = np.stack([seg(J[n], J[t]) for n, t, _ in BONES], 1)
allow = np.zeros_like(D, bool)
trunk = ["pelvis", "spine1", "spine2", "chest", "neck", "clav.L", "clav.R"]
chain = {"arm": ["clav", "arm", "fore", "hand", "fing"], "leg": ["hip", "shin", "foot", "toe"]}
for i, l in enumerate(label):
    names = [f"{b}.{l[-1]}" for b in chain[l[:3]]] if l else trunk
    allow[i, [index[n] for n in names]] = True
Wt = np.where(allow, 1 / (D + .02) ** 5, 0); Wt /= Wt.sum(1, keepdims=True)


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t)


for i in np.flatnonzero((label == "") & (Q[:, 2] < 1.32)):          # пола плаща идёт и за тазом, и за бёдрами
    k = .62 * (1 - smooth(1.0, 1.32, Q[i, 2])); r = smooth(-.13, .13, X[i])
    Wt[i] = 0; Wt[i, index["pelvis"]] = 1 - k; Wt[i, index["hip.L"]] = k * r; Wt[i, index["hip.R"]] = k * (1 - r)
for _ in range(7):                                                   # мягкие сгибы
    Wt = np.stack([Wt[i] * .5 + Wt[list(near[i])].mean(0) * .5 if near[i] else Wt[i] for i in range(len(Q))])
head_mat = {v for p in body.data.polygons if p.material_index == 1 for v in p.vertices}
groups = {n: body.vertex_groups.new(name=n) for n in NAMES}
for v in body.data.vertices:
    w = Wt[node[v.index]].copy()
    if v.index in head_mat:                      # голова цельная, гнётся только низ капюшона
        t = smooth(2.02, 2.2, v.co.z); w[:] = 0
        w[index["head"]], w[index["neck"]], w[index["chest"]] = t, (1 - t) * .45, (1 - t) * .55
    top = np.argsort(-w)[:4]; tot = w[top].sum()
    for k in top:
        if w[k] / tot > .01:
            groups[NAMES[k]].add([v.index], float(w[k] / tot), "REPLACE")
import bmesh
bm = bmesh.new(); bm.from_mesh(body.data); bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.faces[i] for i in webs], context="FACES")
bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if v.link_faces and v.link_faces[0].material_index == 0], dist=2e-4)
seen, scraps = set(), []                          # клочки, которые после разреза ни на чём не держатся
for f in bm.faces:
    if f in seen or f.material_index != 0:
        continue
    seen.add(f); stack, part = [f], [f]
    while stack:
        for e in stack.pop().edges:
            for g in e.link_faces:
                if g not in seen:
                    seen.add(g); stack.append(g); part.append(g)
    if len(part) < 150:
        scraps += part
print("ИТОГ убрано клочков, граней", len(scraps))
bmesh.ops.delete(bm, geom=scraps, context="FACES")
im = next(n.image for n in body.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image)
tex = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(tex); tex = tex.reshape(im.size[1], im.size[0], 4)
uv = bm.loops.layers.uv.active
def tone(f):
    t = f.loops[0][uv].uv; return tex[int(t.y % 1 * (im.size[1] - 1)), int(t.x % 1 * (im.size[0] - 1)), :3]
dark = min((f for f in bm.faces if f.material_index == 0), key=lambda f: float(np.abs(tone(f) - np.array((.09, .065, .04))).sum())).loops[0][uv].uv.copy()
rim = [e for e in bm.edges if e.is_boundary and e.link_faces[0].material_index == 0 and all(1.1 < v.co.z < 2.02 for v in e.verts)]
new = bmesh.ops.holes_fill(bm, edges=rim, sides=0)["faces"]
new = bmesh.ops.triangulate(bm, faces=new)["faces"]
for f in new:
    f.material_index = 0
    for l in f.loops:
        l[uv].uv = dark
print("ИТОГ закрыто изнанкой, граней", len(new))
bm.to_mesh(body.data); bm.free()
body.data.materials[0].use_backface_culling = False
body.parent = arm
body.modifiers.new("Armature", "ARMATURE").object = arm

# --- Поза: повороты в осях мира. Монстр смотрит на -Y.
#     наклон вперёд +x для тела, -x для рук и ног (вперёд)
def rot(x=0, y=0, z=0):
    return (Matrix.Rotation(math.radians(z), 3, "Z") @ Matrix.Rotation(math.radians(y), 3, "Y") @ Matrix.Rotation(math.radians(x), 3, "X"))


def frame(d, side):
    d = d.normalized(); x = (side - d * side.dot(d)).normalized()
    return Matrix((x, d, x.cross(d))).transposed()


SIDE = Vector((1, 0, 0))


def solve(q, move, feet):
    """q: повороты костей; move: сдвиг таза; feet: {сторона: (сдвиг стопы, наклон стопы)} -> локальные повороты"""
    Wm, pos = {}, {"pelvis": J["pelvis"] + move}
    for n in NAMES:
        p = PARENT[n]
        if p:
            pos[n] = pos[p] + Wm[p] @ (J[n] - J[p])
        base = Wm[p] if p else Matrix.Identity(3)
        s = n[-1]
        if n.startswith("hip."):
            goal = J[f"foot.{s}"] + feet[s][0]; H = pos[n]
            a, b = (J[f"shin.{s}"] - J[n]).length, (J[f"foot.{s}"] - J[f"shin.{s}"]).length
            d = goal - H; L = min(d.length, (a + b) * .998); d.normalize(); goal = H + d * L
            c = (a * a + L * L - b * b) / (2 * a * L); h = a * math.sqrt(max(0, 1 - c * c))
            fwd = Vector((0, -1, 0)); fwd = (fwd - d * fwd.dot(d)).normalized()
            knee = H + d * a * c + fwd * h
            Wm[n] = frame(knee - H, SIDE) @ frame(J[f"shin.{s}"] - J[n], SIDE).transposed()
            Wm[f"_shin.{s}"] = frame(goal - knee, SIDE) @ frame(J[f"foot.{s}"] - J[f"shin.{s}"], SIDE).transposed()
        elif n.startswith("shin."):
            Wm[n] = Wm[f"_shin.{s}"]
        elif n.startswith("foot."):
            Wm[n] = rot(x=feet[s][1])
        else:
            Wm[n] = base @ q.get(n, Matrix.Identity(3))
    local = {}
    for n in NAMES:
        p = PARENT[n]; base = Wm[p] if p else Matrix.Identity(3)
        local[n] = (REST[n].transposed() @ (base.transposed() @ Wm[n]) @ REST[n]).to_quaternion()
    return local, REST["pelvis"].transposed() @ move


def bake(name, count, pose, loop=True):
    act = bpy.data.actions.new(name); act.use_fake_user = True
    arm.animation_data_create(); arm.animation_data.action = act
    last = {}
    for f in range(count + 1):
        q, move, feet = pose((f % count if loop else f) / count, (f % count if loop else f) / FPS)
        local, loc = solve(q, move, feet)
        for n in NAMES:
            pb = arm.pose.bones[n]; pb.rotation_mode = "QUATERNION"
            r = local[n]
            if n in last and last[n].dot(r) < 0:
                r = -r
            last[n] = r; pb.rotation_quaternion = r
            pb.keyframe_insert("rotation_quaternion", frame=f)
        arm.pose.bones["pelvis"].location = loc
        arm.pose.bones["pelvis"].keyframe_insert("location", frame=f)
    print("ИТОГ движение", name, count, "кадров")
    return act


S, C, T = math.sin, math.cos, math.tau


def keys(t, pts):
    """Плавно между ключами [(время, значение), ...]"""
    if t <= pts[0][0]:
        return pts[0][1]
    for (a, x), (b, y) in zip(pts, pts[1:]):
        if t <= b:
            return x + (y - x) * smooth(a, b, t)
    return pts[-1][1]


def idle(p, t):
    """Стоит и слушает: дышит, качается, голова рывком на звук."""
    sway, br = S(T * p), S(T * p * 3)
    roll = keys(t, [(0, 8), (1.1, 8), (1.2, -34), (2.3, -31), (2.42, 27), (3.6, 30), (4.0, 8)])
    yaw = keys(t, [(0, 0), (1.1, 0), (1.2, 32), (2.3, 30), (2.42, -38), (3.6, -36), (4.0, 0)])
    shake = 1.3 * S(T * p * 38) * (1 if 1.2 < t < 1.6 or 2.42 < t < 2.9 else .25)
    q = {"pelvis": rot(x=4, y=1.5 * sway), "spine1": rot(x=7 + br * .5, y=-1.5 * sway), "spine2": rot(x=8 + br, z=yaw * .06), "chest": rot(x=9 + br * 1.2, z=yaw * .1, y=roll * .08),
         "neck": rot(x=2, z=yaw * .3, y=roll * .3), "head": rot(x=-14 + shake * .5, z=yaw * .6 + shake, y=roll * .7)}
    for s, k in (("L", 1), ("R", -1)):
        q[f"clav.{s}"] = rot(y=k * (3 + br))
        q[f"arm.{s}"] = rot(x=-24 + 2.5 * S(T * p + k), y=-k * 3); q[f"fore.{s}"] = rot(x=-16 + 2 * S(T * p + .8 + k))
        q[f"hand.{s}"] = rot(x=6 + 5 * S(T * p * 2 + k)); q[f"fing.{s}"] = rot(y=k * (6 + 9 * S(T * p * 4 + 2 * k)))
    return q, Vector((.035 * sway, 0, -.035 + .006 * br)), {"L": (Vector((.03, -.07, 0)), 0), "R": (Vector((-.03, .09, 0)), 0)}


def step(p, half, duty, lift, drag=0.0):
    """Стопа в шаге: стоит и уезжает назад, потом переносится вперёд."""
    p %= 1
    if p < duty:
        k = p / duty; y = -half + 2 * half * k
        return Vector((0, y, max(0, (k - .75) / .25) * .06)), -10 * max(0, 1 - k * 5) + 30 * max(0, (k - .7) / .3)
    k = (p - duty) / (1 - duty)
    return Vector((0, half - 2 * half * smooth(0, 1, k), .06 * (1 - k) + lift * S(math.pi * k))), 30 * (1 - k) * (1 + drag) - 10 * k + 25 * S(math.pi * k) * (1 - drag)


def walk(p, t):
    """Бродит: сутулится, правую ногу подволакивает, голова висит набок."""
    a, b = step(p, .46, .58, .15), step(p + .47, .40, .62, .035, .8)
    w = S(T * p)
    q = {"pelvis": rot(x=7, y=5 * w, z=7 * C(T * p)), "spine1": rot(x=9, y=-3 * w, z=-3 * C(T * p)), "spine2": rot(x=10, y=-3 * w, z=-4 * C(T * p)), "chest": rot(x=11 + 2 * C(2 * T * p), z=-5 * C(T * p)),
         "neck": rot(x=8, y=8), "head": rot(x=-22 + 4 * S(2 * T * p + 1), y=16 + 5 * S(T * p + .6), z=6 * S(T * p + 2))}
    for s, k, o in (("L", 1, math.pi), ("R", -1, 0)):
        sw = C(T * p + o - .5)
        q[f"arm.{s}"] = rot(x=-36 - 13 * sw, y=-k * 2); q[f"fore.{s}"] = rot(x=-12 - 8 * C(T * p + o - 1.2)); q[f"hand.{s}"] = rot(x=8 + 9 * C(T * p + o - 1.8)); q[f"fing.{s}"] = rot(y=k * 10)
    return q, Vector((-.045 * w, 0, -.115 + .028 * C(2 * T * p + .5))), {"L": a, "R": b}


def run(p, t):
    """Бежит на крик: тело вперёд, руки тянутся к тебе, лицо не опускает."""
    a, b = step(p, .55, .40, .34), step(p + .5, .55, .40, .30)
    w = S(T * p); jerk = 3.5 * S(T * p * 3 + 1)
    q = {"pelvis": rot(x=16, y=5 * w, z=10 * C(T * p)), "spine1": rot(x=11, z=-5 * C(T * p)), "spine2": rot(x=11 + jerk * .5, z=-6 * C(T * p)), "chest": rot(x=10 + jerk, z=-7 * C(T * p)),
         "neck": rot(x=-10, y=-6), "head": rot(x=-36 - jerk, y=-12 + 5 * w, z=4 * S(2 * T * p))}
    for s, k, o in (("L", 1, 0), ("R", -1, math.pi)):
        sw = C(T * p + o)
        q[f"clav.{s}"] = rot(x=-8 - 8 * sw, z=-k * 6)
        q[f"arm.{s}"] = rot(x=-108 - 26 * sw, y=k * 6); q[f"fore.{s}"] = rot(x=-24 + 20 * sw); q[f"hand.{s}"] = rot(x=26 - 12 * sw); q[f"fing.{s}"] = rot(x=-10 - 22 * max(0, -sw))
    return q, Vector((-.03 * w, -.05, -.13 + .06 * C(2 * T * p - .9))), {"L": a, "R": b}


def grab(p, t):
    """Хватает: замах, рывок с распахнутыми руками, руки смыкаются, трясёт."""
    k = lambda *v: keys(t, list(zip((0, .2, .42, .58, 1.2), v)))
    sh = 3 * S(t * 55) * smooth(.58, .66, t)
    q = {"pelvis": rot(x=k(8, -4, 18, 20, 18)), "spine1": rot(x=k(8, -4, 14, 16, 15)), "spine2": rot(x=k(8, -6, 14, 17, 16) + sh * .4), "chest": rot(x=k(9, -8, 13, 18, 17) + sh, z=sh * .7),
         "neck": rot(x=k(4, -6, -8, -2, -2)), "head": rot(x=k(-14, -4, -36, -40, -38) - sh, y=k(8, 14, 0, -10, -12) + sh * .8)}
    for s, d in (("L", 1), ("R", -1)):
        q[f"clav.{s}"] = rot(z=-d * k(0, -8, 0, 10, 10))
        q[f"arm.{s}"] = rot(x=k(-26, -62, -112, -100, -98), z=0) @ rot(y=d * -k(2, 40, 30, -14, -14))
        q[f"fore.{s}"] = rot(x=k(-16, -58, -18, -46, -48)) @ rot(z=-d * k(0, 0, 0, 26, 28))
        q[f"hand.{s}"] = rot(x=k(6, 30, 30, 4, 4)); q[f"fing.{s}"] = rot(x=k(0, 20, 26, -38, -42))
    y = k(0, .1, -.42, -.46, -.44)
    return q, Vector((0, y, k(-.05, -.14, -.16, -.12, -.12))), {"L": (Vector((.03, k(-.07, -.07, -.72, -.72, -.72), .18 * S(math.pi * smooth(.2, .42, t)))), 0), "R": (Vector((-.03, .09, 0)), k(0, 0, 26, 28, 28))}


ACTIONS = [("idle", 120, idle, True), ("walk", 34, walk, True), ("run", 19, run, True), ("grab", 36, grab, False)]
made = {n: bake(n, c, f, l) for n, c, f, l in ACTIONS}

# --- Кадры для проверки
if len(args) > 2:
    sc.render.engine = "BLENDER_EEVEE"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); bg.inputs[0].default_value = (.32, .36, .4, 1); bg.inputs[1].default_value = 1.3
    l = bpy.data.lights.new("s", "SUN"); l.energy = 3; lo = bpy.data.objects.new("s", l); lo.rotation_euler = (.9, 0, .6); sc.collection.objects.link(lo)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 3.35
    N, w0, h0 = 6, 300, 330
    sc.render.resolution_x, sc.render.resolution_y = w0, h0
    sheet = np.zeros((h0 * len(ACTIONS), w0 * N, 4), np.float32)
    for r, (n, c, _, _) in enumerate(ACTIONS):
        arm.animation_data.action = made[n]
        if made[n].slots:
            arm.animation_data.action_slot = made[n].slots[0]
        for i in range(N):
            sc.frame_set(round(c * i / (N if n != "grab" else N - 1)))
            ang = math.radians(62 if n in ("walk", "run") else 32)
            d = Vector((math.sin(ang), -math.cos(ang), .08)); cam.location = Vector((mid[0], mid[1] - {"grab": .35, "run": .35}.get(n, 0), 1.3)) + d * 8
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = f"{args[2]}/tmp.png"; bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(sc.render.filepath, check_existing=False)
            a = np.empty(w0 * h0 * 4, np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im)
            y = h0 * (len(ACTIONS) - 1 - r); sheet[y:y + h0, w0 * i:w0 * (i + 1)] = a.reshape(h0, w0, 4)
    im = bpy.data.images.new("sheet", w0 * N, h0 * len(ACTIONS)); im.pixels.foreach_set(sheet.ravel())
    im.filepath_raw = f"{args[2]}/sheet.png"; im.file_format = "PNG"; im.save()
    for o in (cam, lo):
        bpy.data.objects.remove(o)

for pb in arm.pose.bones:
    pb.rotation_quaternion = Quaternion(); pb.location = Vector()
bpy.ops.object.select_all(action="DESELECT"); arm.select_set(True); body.select_set(True); bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_animation_mode="ACTIONS", export_image_format="JPEG", export_jpeg_quality=92, export_force_sampling=True)
print("ИТОГ готово")
