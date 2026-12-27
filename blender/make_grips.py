"""Как рука держит каждую вещь. Пальцы подбираются по настоящей сетке вещи:
касаются её, не проходят насквозь, большой палец прижимает с другой стороны.
blender -b -P blender/make_grips.py -- assets/player/hands.glb assets/items.glb assets/player/grips.json [картинка.png]"""
import sys, os, json, math, random
import bpy
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree
a = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=a[0]); rig = bpy.data.objects["arm_R"]; hand = bpy.data.objects["hand_R"]
bpy.ops.import_scene.gltf(filepath=a[1])
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))              # оси игры -> Blender
RAD = {"index": (.0112, .0102, .0094, .0082), "middle": (.0114, .0104, .0096, .0084), "ring": (.0110, .0099, .0091, .0080), "pinky": (.0100, .0089, .0082, .0072), "thumb": (.0165, .0133, .0120, .0100)}
bones = rig.data.bones; REST = {b.name: b.matrix_local.copy() for b in bones}
END = {}
for f in RAD:
    for i in range(3): END[f"{f}{i}"] = (REST[f"{f}{i+1}"].translation - REST[f"{f}{i}"].translation).length if i < 2 else {"index": .0212, "middle": .0224, "ring": .0214, "pinky": .0184, "thumb": .0240}[f]
R3 = lambda x, y, z: Matrix((x, y, z)).transposed()                              # столбцы: куда смотрят X, Y, Z вещи
UP_THUMB = R3((0, 1, 0), (-1, 0, 0), (0, 0, 1)); FLIP = R3((0, -1, 0), (-1, 0, 0), (0, 0, -1))
HANG = Matrix.Identity(3); PALM_UP = R3((-1, 0, 0), (0, -1, 0), (0, 0, 1))
KEY = R3((0, 0, -1), (0, 1, 0), (1, 0, 0))
tilt = lambda t: Matrix.Rotation(t, 3, "Y")
# вещь: поворот в руке, примерное место (потом прижимаем к ладони)
SET = {"hand_lamp": (UP_THUMB, (-.012, -.05, -.076)), "mug": (FLIP, (.000, -.08, -.074)), "bottle": (UP_THUMB, (-.045, -.08, -.074)), "wrench": (tilt(-.18) @ KEY, (-.070, -.04, -.076)),
       "bucket": (HANG, (0, -.30, -.078)), "pot": (HANG, (0, -.24, -.078)), "fuel": (HANG, (0, -.24, -.078)), "brick": (HANG, (0, -.07, -.098)), "box": (HANG, (0, -.29, -.078)), "helmet": (HANG, (.004, -.12, -.100)), "stool": (PALM_UP, (.0, .16, -.232)),
       "book": (PALM_UP, (.056, -.06, -.178)), "fuse": (UP_THUMB, (-.006, -.05, -.076)), "crank": (UP_THUMB @ Matrix.Rotation(math.pi / 2, 3, "X"), (-.004, -.05, -.076)), "reel": (PALM_UP, (.030, -.05, -.150)), "battery": (HANG, (0, -.27, -.078))}
HARD = {"index": 1, "middle": 1, "ring": 1, "pinky": 1, "thumb": 1}
random.seed(3)
palm = [v.co.copy() for v in hand.data.vertices if -.012 > -v.co.y > -.100 and abs(v.co.x) < .036 and v.co.z < -.004][::9]


def dist(tree, p):
    q, n, _, d = tree.find_nearest(p)
    return d if (p - q).dot(n) >= 0 else -d


def chain(f, x):
    m = REST["palm"]; out = []
    for i in range(3):
        n = f"{f}{i}"; par = "palm" if i == 0 else f"{f}{i-1}"
        q = Quaternion((1, 0, 0), -x[i])
        if i == 0: q = q @ Quaternion((0, 0, 1), x[3]) @ Quaternion((0, 1, 0), x[4])
        m = m @ (REST[par].inverted() @ REST[n]) @ q.to_matrix().to_4x4()
        p0 = m.translation.copy(); p1 = m @ Vector((0, END[n], 0)); out.append((p0, p1, RAD[f][i], RAD[f][i + 1]))
    return out


TOP = {"book": .043, "stool": .036, "reel": .022}                                               # большой палец сверху плоской вещи этой толщины


def solve(f, tree, busy, over=None):
    th = f == "thumb"
    lo = (-.5, -.1, 0, -.9, -1.3) if th else (-.12, 0, 0, -.10, -.02); hi = (1.2, 1.05, 1.25, .9, 1.3) if th else (1.55, 1.75, 1.15, .10, .02)
    w = (.15, .7, 1.6) if th else (.5, 1, 1.3)

    def cost(x):
        c = 0
        for i, (p0, p1, r0, r1) in enumerate(chain(f, x)):
            best = 9
            for t in (.15, .4, .65, .9, 1.0):
                r = r0 + (r1 - r0) * t; q = p0.lerp(p1, t); s = dist(tree, q) - r + .0004
                if s < 0 and not (i == 0 and t < .3): c += s * s * 40
                best = min(best, abs(s))
                for b0, b1, br0, br1 in busy:
                    d = b1 - b0; u = min(1, max(0, (q - b0).dot(d) / d.length_squared)); g = (q - b0 - d * u).length - r - br0 - (br1 - br0) * u
                    if th and not over and i == 2: best = min(best, abs(g))     # можно лечь поверх своих пальцев
                    if g < 0: c += g * g * (25 if th else 6)
            if over is not None and i == 2: c += 3 * max(0, -over + .001 + r1 - (-p1.z)) ** 2 * 0 + 3 * max(0, p1.z - (over - r1)) ** 2 + 3 * max(0, p1.y * -1 + .068) ** 2
            c += w[i] * min(best, .06) ** 2
        c += (2e-5 * x[3] ** 2 + 3e-5 * x[4] ** 2 + 2e-5 * (x[2] - .8 * x[1]) ** 2) if th else (3e-5 * (x[2] - .62 * x[1]) ** 2 + 2e-4 * x[3] ** 2 + 1e-6 * x[0] ** 2)
        return c
    pool = sorted(([random.uniform(l, h) for l, h in zip(lo, hi)] for _ in range(700 if th else 160)), key=cost)[:7 if th else 4]; best = None
    for x in pool:
        c = cost(x); step = .22
        while step > .004:
            hit = False
            for k in range(5):
                for sg in (-1, 1):
                    y = list(x); y[k] = min(hi[k], max(lo[k], y[k] + sg * step)); d = cost(y)
                    if d < c: x, c, hit = y, d, True
            if not hit: step *= .55
        if best is None or c < best[0]: best = (c, x)
    return best[1]


res = {}; only = os.environ.get("ONLY", "").split(",") if os.environ.get("ONLY") else SET
for kind in SET:
    ob = bpy.data.objects[kind]; rot, at = SET[kind]
    base = C @ (Matrix.Translation(at) @ rot.to_4x4()) @ C.inverted()
    V0 = [ob.matrix_world @ v.co for v in ob.data.vertices]; P = [list(p.vertices) for p in ob.data.polygons]
    # прижать к ладони: двигаем вдоль нормали ладони (вниз по Y игры)
    lo_, hi_ = (-.020 if kind == "wrench" else -.08), .12
    for _ in range(12):
        mid = (lo_ + hi_) / 2; M = Matrix.Translation((0, 0, -mid)) @ base; tree = BVHTree.FromPolygons([M @ v for v in V0], P)
        s = min(dist(tree, p) for p in palm)
        if s < -.0012: lo_ = mid
        else: hi_ = mid
    M = Matrix.Translation((0, 0, -hi_)) @ base; tree = BVHTree.FromPolygons([M @ v for v in V0], P)
    busy = []; pose = {}
    for f in ("middle", "index", "ring", "pinky", "thumb"):
        pose[f] = solve(f, tree, busy, max(-.018 - TOP[kind], -9) if f == "thumb" and kind in TOP else None); busy += chain(f, pose[f])
    G = C.inverted() @ M @ C; res[kind] = {"place": [round(G[r][c], 5) for c in range(4) for r in range(3)], "fingers": {f: [round(v, 4) for v in x] for f, x in pose.items()}}
    gap = {f: round(1000 * (min(dist(tree, p0.lerp(p1, t)) - (r0 + (r1 - r0) * t) for p0, p1, r0, r1 in chain(f, pose[f])[1:] for t in (.2, .5, .8, 1))), 1) for f in pose}
    print("ИТОГ", kind, "зазор, мм:", gap)
res["fuel"]["fingers"]["thumb"] = res["box"]["fingers"]["thumb"]                # ручки одинаковые
json.dump(res, open(a[2], "w"))
if len(a) > 3:
    rig.data.pose_position = "POSE"
    for o in list(sc.objects):
        if o.name.endswith("_L"): bpy.data.objects.remove(o)
    def mt(n, c, r): 
        m = bpy.data.materials.new(n); m.use_nodes = True; q = m.node_tree.nodes["Principled BSDF"]; q.inputs[0].default_value = (*c, 1); q.inputs["Roughness"].default_value = r; return m
    skin, thing = mt("g", (.42, .27, .14), .6), mt("t", (.10, .22, .30), .35)
    names = list(SET); dep = None
    for n, kind in enumerate(names):
        for f, x in res[kind]["fingers"].items():
            for i in range(3):
                pb = rig.pose.bones[f"{f}{i}"]; pb.rotation_mode = "QUATERNION"; q = Quaternion((1, 0, 0), -x[i])
                pb.rotation_quaternion = q @ Quaternion((0, 0, 1), x[3]) @ Quaternion((0, 1, 0), x[4]) if i == 0 else q
        bpy.context.view_layer.update(); me = bpy.data.meshes.new_from_object(hand.evaluated_get(bpy.context.evaluated_depsgraph_get())); me.materials.clear(); me.materials.append(skin)
        g = res[kind]["place"]; G = Matrix([[g[c * 3 + r] for c in range(4)] for r in range(3)] + [[0, 0, 0, 1]]); M = C @ G @ C.inverted()
        it = bpy.data.objects[kind].data.copy(); it.transform(M @ bpy.data.objects[kind].matrix_world); it.materials.clear(); it.materials.append(thing)
        for k, turn in enumerate((Euler_ := [(0, math.radians(75), 0), (0, math.radians(-100), 0)])):
            T = Matrix.Translation(((n % 6) * .36 - .9, .60 - .62 * (n // 6) * 1 - .31 * k, 0)) @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Translation((0, .05, 0))
            for q in (me, it):
                o = bpy.data.objects.new("v", q); o.matrix_world = T; sc.collection.objects.link(o)
    for o in list(sc.objects):
        if o.name in SET or o.name.startswith(("hand_R", "arm_R")): o.hide_render = True
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.35, .37, .4, 1)
    l = bpy.data.lights.new("s", "SUN"); l.energy = 3.5; lo = bpy.data.objects.new("s", l); lo.rotation_euler = (.5, .5, 0); sc.collection.objects.link(lo)
    c = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(c); sc.camera = c; c.location = (0, .12, 4); c.data.type = "ORTHO"; c.data.ortho_scale = 2.2
    r = sc.render; r.engine = "BLENDER_EEVEE"; r.resolution_x = 2000; r.resolution_y = 1160; r.filepath = a[3]; bpy.ops.render.render(write_still=True)
print("ИТОГ готово")
