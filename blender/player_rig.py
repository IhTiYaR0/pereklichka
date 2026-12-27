"""Скелет и движения игрока. Сначала запустить player_clean.py.
blender -b -P blender/player_rig.py -- refs/player_clean.blend assets/player/player.glb [refs/player_rigged.blend]"""
import sys, os, math
import bpy
import numpy as np
from mathutils import Vector, Matrix, Quaternion

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[:2]
FPS = 30
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(src))
sc = bpy.context.scene; sc.render.fps = FPS
body = bpy.data.objects["player"]
P = np.array([v.co[:] for v in body.data.vertices])

# --- Суставы, метры. Смотрит на -Y, рост 1,78. Середину рук и ног уточняем по телу
J = {
    "pelvis": (0, .02, .86), "spine1": (0, .02, 1.0), "chest": (0, .02, 1.18), "neck": (0, .02, 1.42), "head": (0, 0, 1.52), "headend": (0, -.01, 1.77),
    "clav.L": (.05, .02, 1.38), "arm.L": (.19, .03, 1.385), "fore.L": (.33, .03, 1.155), "hand.L": (.425, 0, .955), "handend.L": (.46, -.02, .77),
    "hip.L": (.1, .02, .84), "shin.L": (.13, .01, .46), "foot.L": (.155, .03, .12), "toe.L": (.16, -.1, .05), "toeend.L": (.165, -.17, .04),
}
J = {k: Vector(v) for k, v in J.items()}
for n, r in (("fore", .11), ("hand", .09), ("shin", .12), ("foot", .1)):
    c = J[f"{n}.L"]
    near = P[np.linalg.norm(P - np.array(c), axis=1) < r]
    if len(near) > 6:
        m = (near.min(0) + near.max(0)) / 2
        c.y = float(m[1])
        if n in ("shin", "foot"):
            c.x = float(m[0])
    print("ИТОГ сустав", n, [round(x, 3) for x in c], len(near))
for k in list(J):
    if k.endswith(".L"):
        v = J[k]; J[k[:-1] + "R"] = Vector((-v.x, v.y, v.z))

BONES = [("pelvis", "spine1", None), ("spine1", "chest", "pelvis"), ("chest", "neck", "spine1"), ("neck", "head", "chest"), ("head", "headend", "neck")]
for s in "LR":
    BONES += [(f"clav.{s}", f"arm.{s}", "chest"), (f"arm.{s}", f"fore.{s}", f"clav.{s}"), (f"fore.{s}", f"hand.{s}", f"arm.{s}"), (f"hand.{s}", f"handend.{s}", f"fore.{s}"),
              (f"hip.{s}", f"shin.{s}", "pelvis"), (f"shin.{s}", f"foot.{s}", f"hip.{s}"), (f"foot.{s}", f"toe.{s}", f"shin.{s}"), (f"toe.{s}", f"toeend.{s}", f"foot.{s}")]
arm = bpy.data.objects.new("skeleton", bpy.data.armatures.new("skeleton")); sc.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for n, tail, parent in BONES:
    b = arm.data.edit_bones.new(n); b.head, b.tail = J[n], J[tail]
    if parent:
        b.parent = arm.data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
NAMES = [b[0] for b in BONES]; PARENT = {b[0]: b[2] for b in BONES}; TAIL = {b[0]: b[1] for b in BONES}
REST = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
index = {n: i for i, n in enumerate(NAMES)}


# --- Веса: руки и ноги отделяем по расстоянию вдоль поверхности, внутри части по близости к кости
def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t)


near = [set() for _ in P]
for e in body.data.edges:
    a, b = e.vertices; near[a].add(b); near[b].add(a)


def seg(a, b):
    a, b = np.array(a), np.array(b); d = b - a
    t = np.clip(((P - a) @ d) / (d @ d), 0, 1)
    return np.linalg.norm(P - a - t[:, None] * d, axis=1)


D = np.stack([seg(J[n], J[TAIL[n]]) for n in NAMES], 1)
allow = np.zeros_like(D, bool)
part = []
for i, (x, y, z) in enumerate(P):
    s = "L" if x > 0 else "R"; ax = abs(x)
    # Линия подмышки: от плеча вниз рука уходит наружу от куртки
    side = .2 + max(0, 1.3 - z) * .42
    if z > 1.56:
        names = ["head", "neck"] if z < 1.6 else ["head"]
    elif ax > side - .04 and .74 < z < 1.46 and ax > .15:
        names = [f"arm.{s}", f"fore.{s}", f"hand.{s}"] + ([f"clav.{s}", "chest"] if z > 1.24 else [])
    elif z < .8:
        names = [f"hip.{s}", f"shin.{s}", f"foot.{s}", f"toe.{s}"] + (["pelvis"] if z > .7 else [])
    else:
        names = ["pelvis", "spine1", "chest"] + ([f"clav.{s}"] if z > 1.2 else []) + (["neck", "head"] if z > 1.4 else [])
    part.append(names[0]); allow[i, [index[n] for n in names]] = True
W = np.where(allow, 1 / (D + .015) ** 4, 0); W /= W.sum(1, keepdims=True)
for i in np.flatnonzero((P[:, 2] >= .76) & (P[:, 2] < .98) & np.array([p == "pelvis" for p in part])):      # низ куртки идёт и за бёдрами
    k = .5 * (1 - smooth(.78, .98, P[i, 2])); r = smooth(-.09, .09, P[i, 0])
    W[i] = 0; W[i, index["pelvis"]] = 1 - k; W[i, index["hip.L"]] = k * r; W[i, index["hip.R"]] = k * (1 - r)
for _ in range(5):                                                   # мягкие сгибы
    W = np.stack([W[i] * .5 + W[list(near[i])].mean(0) * .5 if near[i] else W[i] for i in range(len(P))])
groups = {n: body.vertex_groups.new(name=n) for n in NAMES}
for i in range(len(P)):
    top = np.argsort(-W[i])[:4]; tot = W[i, top].sum()
    for k in top:
        if W[i, k] / tot > .01:
            groups[NAMES[k]].add([i], float(W[i, k] / tot), "REPLACE")
body.parent = arm
body.modifiers.new("Armature", "ARMATURE").object = arm


# --- Поза. Наклон вперёд +x для тела, -x для рук и ног
def rot(x=0, y=0, z=0):
    return (Matrix.Rotation(math.radians(z), 3, "Z") @ Matrix.Rotation(math.radians(y), 3, "Y") @ Matrix.Rotation(math.radians(x), 3, "X"))


def bend(s, deg):
    """Сгиб локтя вперёд: ось поперёк руки, как она стоит в исходной позе."""
    d = (J[f"hand.{s}"] - J[f"fore.{s}"]).normalized(); axis = Vector((0, -1, 0)).cross(d).normalized()
    return Matrix.Rotation(math.radians(-deg), 3, axis)


DOWN = 27                    # на столько опустить руку из исходной позы, чтобы висела вдоль тела


def hang(s, swing=0, out=0, twist=0):
    """Рука вниз, потом мах вперёд (swing) и в сторону (out)."""
    k = 1 if s == "L" else -1
    return rot(x=-swing) @ rot(y=k * (DOWN - out)) @ rot(z=k * twist)


def frame(d, side):
    d = d.normalized(); x = (side - d * side.dot(d)).normalized()
    return Matrix((x, d, x.cross(d))).transposed()


SIDE = Vector((1, 0, 0))


def solve(q, move, feet):
    """q: повороты костей; move: сдвиг таза; feet: {сторона: (сдвиг стопы, наклон)} или None, если ноги висят свободно"""
    Wm, pos = {}, {"pelvis": J["pelvis"] + move}
    for n in NAMES:
        p = PARENT[n]
        if p:
            pos[n] = pos[p] + Wm[p] @ (J[n] - J[p])
        base = Wm[p] if p else Matrix.Identity(3)
        s = n[-1]
        if feet and n.startswith("hip."):
            goal = J[f"foot.{s}"] + feet[s][0]; H = pos[n]
            a, b = (J[f"shin.{s}"] - J[n]).length, (J[f"foot.{s}"] - J[f"shin.{s}"]).length
            d = goal - H; L = max(.05, min(d.length, (a + b) * .998)); d.normalize(); goal = H + d * L
            c = max(-1, min(1, (a * a + L * L - b * b) / (2 * a * L))); h = a * math.sqrt(max(0, 1 - c * c))
            fwd = Vector((0, -1, 0)); fwd = (fwd - d * fwd.dot(d)).normalized()
            knee = H + d * a * c + fwd * h
            Wm[n] = frame(knee - H, SIDE) @ frame(J[f"shin.{s}"] - J[n], SIDE).transposed()
            Wm[f"_shin.{s}"] = frame(goal - knee, SIDE) @ frame(J[f"foot.{s}"] - J[f"shin.{s}"], SIDE).transposed()
        elif feet and n.startswith("shin."):
            Wm[n] = Wm[f"_shin.{s}"]
        elif feet and n.startswith("foot."):
            Wm[n] = rot(x=feet[s][1])
        else:
            Wm[n] = base @ q.get(n, Matrix.Identity(3))
    local = {}
    for n in NAMES:
        p = PARENT[n]; base = Wm[p] if p else Matrix.Identity(3)
        local[n] = (REST[n].transposed() @ (base.transposed() @ Wm[n]) @ REST[n]).to_quaternion()
    return local, REST["pelvis"].transposed() @ move


def bake(name, count, pose):
    act = bpy.data.actions.new(name); act.use_fake_user = True
    arm.animation_data_create(); arm.animation_data.action = act
    last = {}
    for f in range(count + 1):
        local, loc = solve(*pose((f % count) / count))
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


S, C, T = math.sin, math.cos, math.tau
LR = (("L", 1), ("R", -1))


# Стопа. Ось вращения: пятка при касании, носок при отрыве. Лодыжка едет за ней, поэтому нога не скользит
HEEL, TOE = Vector((0, .055, -.112)), Vector((0, -.135, -.095))


def about(pivot, deg):
    return pivot - rot(x=deg) @ pivot


def step(p, half, duty, lift, strike=18, off=42, reach=.0):
    """Сдвиг лодыжки и наклон стопы. Стоит: пятка, вся стопа, носок. Потом нога складывается и выносится вперёд."""
    p %= 1; n = p / duty
    if n < 1:
        y = -half + 2 * half * n
        if n < .16: a = -strike * (1 - smooth(0, .16, n)); d = about(HEEL, a)
        else: a = off * smooth(.55, 1, n) ** 1.35; d = about(TOE, a)
        return Vector((0, y, 0)) + d, a
    k = (p - duty) / (1 - duty)
    a0, a1 = off, -strike
    a = a0 + (a1 - a0) * smooth(.12, .92, k) + 12 * S(math.pi * k)
    start, end = Vector((0, half, 0)) + about(TOE, a0), Vector((0, -half, 0)) + about(HEEL, a1)
    e = k + .10 * S(math.pi * 2 * k) * -1                                    # сперва подбирает, потом выносит быстро
    pos = start.lerp(end, e); pos.z += lift * S(math.pi * min(1, k * 1.15) ** .8) * (1 - .25 * k); pos.y -= reach * S(math.pi * k)
    return pos, a


LEG = {s: ((J[f"shin.{s}"] - J[f"hip.{s}"]).length + (J[f"foot.{s}"] - J[f"shin.{s}"]).length) for s in "LR"}


def height(feet, y, bend_):
    """На какой высоте таз, чтобы опорные ноги были почти прямыми. bend_: 1 прямая, меньше: согнутая."""
    best = 9
    for s in "LR":
        pos, _, load = feet[s]
        g = J[f"foot.{s}"] + pos; h = J[f"hip.{s}"]; L = LEG[s] * bend_
        flat = math.hypot(g.x - h.x, g.y - h.y - y); z = g.z + math.sqrt(max(.01, L * L - flat * flat)) - h.z
        best = min(best, z + (1 - load) * .25)
    return best


def cycle(name, count, half, duty, lift, bend_, **kw):
    """Высоту таза считаем на весь круг заранее и сглаживаем, чтобы тело плыло, а не дёргалось."""
    N = 60; zs = []
    for i in range(N):
        p = i / N; feet = {}
        for s, o in (("L", 0), ("R", .5)):
            q = (p + o) % 1; feet[s] = (*step(q, half, duty, lift, **kw), 1 if q < duty else 0)
        zs.append(height(feet, 0, bend_) if feet["L"][2] + feet["R"][2] else np.nan)
    hard = np.array(zs); air = np.isnan(hard); at = np.arange(N * 3); all_ = np.tile(hard, 3)      # в полёте высоту берём между шагами
    hard = np.interp(at, at[~np.isnan(all_)], all_[~np.isnan(all_)])[N:2 * N]; z = hard.copy()
    for _ in range(9): z = (np.roll(z, 1) + 2 * z + np.roll(z, -1)) / 4
    z -= max(0, (z - hard)[~air].max())                                             # ниже предела: стоящая нога всегда достаёт до земли
    return lambda p: float(np.interp((p % 1) * N, range(N + 1), list(z) + [z[0]]))


def arm_swing(q, p, fwd, back, elbow, more, out, inward=6):
    """Рука идёт против ноги: назад дальше, чем вперёд, локоть сгибается впереди. Кисть чуть опаздывает."""
    for s, k in LR:
        w = -k * C(T * (p - .02)); late = -k * C(T * (p - .09)); f = fwd if w > 0 else back
        q[f"clav.{s}"] = rot(z=k * 3 * w, y=-k * 2)
        q[f"arm.{s}"] = hang(s, w * f, out, inward)
        q[f"fore.{s}"] = bend(s, elbow + more * (late * .5 + .5))
        q[f"hand.{s}"] = bend(s, 4 + 5 * late)


def idle(p):
    """Стоит свободно: вес на одной ноге, дышит, изредка оглядывается и переминается."""
    br, sway = S(T * p * 4), S(T * p)
    look = 26 * (smooth(.10, .20, p) - smooth(.34, .44, p)) - 22 * (smooth(.58, .68, p) - smooth(.82, .92, p))
    feet = {"L": (Vector((.012, -.045, 0)), 0), "R": (Vector((-.022, .035, 0)), 0)}
    side = .018 + .012 * sway
    q = {"pelvis": rot(x=-1, y=-2.2 - 1.2 * sway, z=-3), "spine1": rot(x=1.5 + br * .4, y=1.5 + .8 * sway), "chest": rot(x=2 + br * .9, y=.8, z=look * .16 + 2), "neck": rot(x=2, z=look * .30), "head": rot(x=-1.5 + 3 * abs(look) / 26, z=look * .54)}
    for s, k in LR:
        q[f"clav.{s}"] = rot(y=-k * (1.5 + br * .9)); q[f"arm.{s}"] = hang(s, 2 + k * 2 + br, 3.5 + .5 * br, 8); q[f"fore.{s}"] = bend(s, 13 + 1.5 * br + 2 * k); q[f"hand.{s}"] = bend(s, 6)
    z = height({s: (*feet[s], 1) for s in "LR"}, 0, .992)
    return q, Vector((side, 0, z + .002 * br)), feet


def gait(p, way, half, duty, lift, lean, twist, tip, arms, sway=.022, **kw):
    w = C(T * p); m = S(T * p)                                                # w: +1 левая нога впереди, m: +1 опора на левой
    feet = {"L": step(p, half, duty, lift, **kw), "R": step(p + .5, half, duty, lift, **kw)}
    q = {"pelvis": rot(x=lean * .35, y=-tip * S(T * p + .5), z=-twist * w), "spine1": rot(x=lean * .30, y=tip * .7 * S(T * p + .5), z=twist * .9 * w), "chest": rot(x=lean * .35 + 1.0 * C(2 * T * p + .6), y=tip * .45 * S(T * p + .5), z=twist * 1.15 * w),
         "neck": rot(x=-lean * .35, z=-twist * .5 * w), "head": rot(x=-lean * .55 - .8 * C(2 * T * p + .6), z=-twist * .5 * w)}
    arm_swing(q, p, *arms)
    return q, Vector((sway * m, 0, way(p))), feet


WALKZ = cycle("walk", 0, .36, .58, .035, .998)
RUNZ = cycle("run", 0, .50, .34, .16, .975, strike=6, off=52)
SNEAKZ = cycle("sneak", 0, .27, .66, .07, .845, strike=4, off=34)


def walk(p):
    return gait(p, WALKZ, .36, .58, .035, 5, 6, 3.4, (18, 26, 12, 17, 4), .026)


def run(p):
    q, m, f = gait(p, lambda x: RUNZ(x) + .030 * max(0, -C(2 * T * (x - .17))), .50, .34, .16, 13, 9, 3, (20, 48, 88, 16, 9, 14), .012, strike=6, off=52, reach=.05)
    return q, m, f


def crouch(p):
    """Присел и слушает: одно колено ниже, руки на бедре и у земли."""
    br, look = S(T * p * 3), 18 * S(T * p)
    q = {"pelvis": rot(x=14, z=4), "spine1": rot(x=13 + br * .6), "chest": rot(x=11 + br, z=look * .25), "neck": rot(x=-10, z=look * .25), "head": rot(x=-20, z=look * .5)}
    q["arm.L"], q["fore.L"], q["hand.L"] = hang("L", 40, 8, 10), bend("L", 48), bend("L", 10)
    q["arm.R"], q["fore.R"], q["hand.R"] = hang("R", 26, 10, 10), bend("R", 40), bend("R", 6)
    f = {"L": (Vector((.035, -.20, 0)), 0), "R": (Vector((-.04, .20, 0)) + about(TOE, 34), 34)}
    return q, Vector((.01, .03, -.40 + .004 * br)), f


def sneak(p):
    q, m, f = gait(p, SNEAKZ, .27, .66, .07, 24, 5, 3, (12, 14, 38, 12, 8, 10), .03, strike=4, off=34)
    for s, k in LR:
        q[f"arm.{s}"] = hang(s, 16 - k * C(T * p) * 9, 9, 10)
    q["neck"], q["head"] = rot(x=-9), rot(x=-15)
    return q, m, f


def sit(p):
    """За пультом: руки на столе, голова к микрофону."""
    br = S(T * p)
    q = {"pelvis": rot(x=4), "spine1": rot(x=8 + br * .6), "chest": rot(x=10 + br), "neck": rot(x=6), "head": rot(x=-6, z=7 * S(T * p))}
    for s, k in LR:
        q[f"arm.{s}"] = hang(s, 42, 8); q[f"fore.{s}"] = bend(s, 58 + 3 * S(T * p * 2 + k)); q[f"hand.{s}"] = bend(s, -8)
    return q, Vector((0, .1, -.34)), {"L": (Vector((.02, -.3, 0)), 0), "R": (Vector((-.02, -.24, 0)), 0)}


def lie(p):
    """Лежит ровно, как уложили: руки вдоль тела. В игре кладём на спину."""
    br = S(T * p)
    q = {"chest": rot(x=-2 - br * 1.4), "head": rot(x=8, z=14)}
    for s, k in LR:
        q[f"arm.{s}"] = hang(s, 3, 3); q[f"fore.{s}"] = bend(s, 12)
        q[f"hip.{s}"] = rot(y=-k * 2); q[f"foot.{s}"] = rot(x=24)
    return q, Vector(), None


def carried(p):
    """Висит на плече: перегнулся в поясе, руки и голова болтаются."""
    w, u = S(T * p), S(2 * T * p)
    q = {"pelvis": rot(x=88 + 3 * u), "spine1": rot(x=34 + 3 * u, y=4 * w), "chest": rot(x=26 + 4 * S(2 * T * p - .7), y=5 * w), "neck": rot(x=14), "head": rot(x=12 + 8 * S(2 * T * p - 1.2), z=7 * w)}
    for s, k in LR:
        q[f"arm.{s}"] = hang(s, 138 + 9 * S(2 * T * p - 1 + .4 * k), 6) ; q[f"fore.{s}"] = bend(s, 14 + 8 * S(2 * T * p - 1.6)); q[f"hand.{s}"] = bend(s, 14)
        q[f"hip.{s}"] = rot(x=-62 + 5 * S(2 * T * p + k)); q[f"shin.{s}"] = rot(x=24 + 9 * S(2 * T * p + 1 + k)); q[f"foot.{s}"] = rot(x=20)
    return q, Vector(), None


def grabbed(p):
    """Схватили: отшатнулся, руками отталкивает, трясётся."""
    a, b = S(T * p * 4), S(T * p * 7 + 1)
    q = {"pelvis": rot(x=-8, z=3 * a), "spine1": rot(x=-7 + a), "chest": rot(x=-9 + 2 * b, z=4 * a), "neck": rot(x=2), "head": rot(x=-10 + 3 * b, z=-6 * a)}
    for s, k in LR:
        q[f"clav.{s}"] = rot(y=-k * 8); q[f"arm.{s}"] = hang(s, 60 + 7 * S(T * p * 4 + k), 16); q[f"fore.{s}"] = bend(s, 48 - 10 * k * a); q[f"hand.{s}"] = bend(s, -34)
    return q, Vector((.01 * a, .06, -.07)), {"L": (Vector((.03, -.14, 0)), 0), "R": (Vector((-.03, .3, .01)), 22)}


def jump(p):
    """В воздухе: колени поджаты, руки вверх для равновесия."""
    w = S(T * p)
    q = {"pelvis": rot(x=10), "spine1": rot(x=8), "chest": rot(x=6 + w), "neck": rot(x=-4), "head": rot(x=-10)}
    for s, k in LR:
        q[f"arm.{s}"] = hang(s, 34 + 14 * k + 4 * w, 26); q[f"fore.{s}"] = bend(s, 58); q[f"hand.{s}"] = bend(s, 6)
    return q, Vector((0, 0, .02)), {"L": (Vector((.02, -.2, .30)), 8), "R": (Vector((-.02, .14, .20)), 34)}


ACTIONS = [("idle", 300, idle), ("walk", 30, walk), ("run", 24, run), ("crouch", 90, crouch), ("sneak", 30, sneak), ("sit", 90, sit), ("lie", 120, lie), ("carried", 24, carried), ("grabbed", 30, grabbed), ("jump", 20, jump)]
for a in ACTIONS:
    bake(*a)
for pb in arm.pose.bones:
    pb.rotation_quaternion = Quaternion(); pb.location = Vector()

# Текстуры лежат рядом файлами, в модель кладём только форму, кости и движения
body.data.materials.clear(); body.data.materials.append(bpy.data.materials.new("player"))
if len(args) > 2:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args[2]))
os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT"); arm.select_set(True); body.select_set(True); bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB", use_selection=True, export_animation_mode="ACTIONS", export_force_sampling=True)
print("ИТОГ готово", os.path.getsize(os.path.abspath(out)) // 1024, "КБ")
