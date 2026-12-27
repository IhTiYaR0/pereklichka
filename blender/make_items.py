"""Вещи, которые можно взять, и фонарь. Гладкие, с фасками.
blender -b -P blender/make_items.py -- assets/items.glb
Оси игры: Y вверх, вперёд -Z. Начало в середине вещи. Имя материала = вид поверхности в scripts/things.gd."""
import sys, os, math
import bpy, bmesh
from mathutils import Vector, Matrix, Euler
out = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
bpy.ops.wm.read_factory_settings(use_empty=True)
mats, parts = {}, []


def mat(n):
    if n not in mats: mats[n] = bpy.data.materials.new(n)
    return mats[n]


def put(bm, m, at=(0, 0, 0), rot=(0, 0, 0), bevel=0, seg=3):
    me = bpy.data.meshes.new("p"); bm.to_mesh(me); bm.free(); me.transform(Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4())
    o = bpy.data.objects.new("p", me); bpy.context.scene.collection.objects.link(o); me.materials.append(mat(m)); me.shade_smooth()
    bpy.context.view_layer.objects.active = o
    if bevel:
        b = o.modifiers.new("b", "BEVEL"); b.width = bevel; b.segments = seg; b.limit_method = "ANGLE"; b.angle_limit = .6; bpy.ops.object.modifier_apply(modifier="b")
    parts.append(o); return o


def box(size, m, at=(0, 0, 0), rot=(0, 0, 0), bevel=.004):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bm.transform(Matrix.Diagonal((*size, 1))); return put(bm, m, at, rot, min(bevel, min(size) * .45))


def lathe(pro, m, at=(0, 0, 0), rot=(0, 0, 0), n=56, bevel=.0015, sx=1, sz=1):
    """pro: точки (радиус, высота) снизу вверх, вокруг оси Y."""
    bm = bmesh.new(); rings = []
    for r, y in pro:
        rings.append([bm.verts.new((math.cos(a) * r * sx, y, math.sin(a) * r * sz)) for a in (2 * math.pi * i / n for i in range(n))] if r > 1e-6 else [bm.verts.new((0, y, 0))])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            f = [a[i % len(a)], b[i % len(b)], b[j % len(b)], a[j % len(a)]]; f = list(dict.fromkeys(f))
            if len(f) > 2: bm.faces.new(f)
    for ring, rev in ((rings[0], False), (rings[-1], True)):
        if len(ring) > 1: bm.faces.new(ring[::-1] if rev else ring)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return put(bm, m, at, rot, bevel, 2)


def tube(pts, r, m, n=16, closed=False, flat=1.0, bevel=0):
    """Трубка по точкам, сглаженная."""
    P = [Vector(p) for p in pts]; Q = []
    k = len(P)
    for i in range(k if closed else k - 1):
        a, b, c, d = (P[(i + j) % k] if closed else P[min(max(i + j, 0), k - 1)] for j in (-1, 0, 1, 2))
        for s in range(8):
            t = s / 8; Q.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    if not closed: Q.append(P[-1])
    bm = bmesh.new(); rings = []; up = None
    for i, q in enumerate(Q):
        d = (Q[(i + 1) % len(Q)] - Q[i - 1]) if closed or 0 < i < len(Q) - 1 else (Q[1] - Q[0] if i == 0 else Q[-1] - Q[-2])
        d.normalize(); up = (d.orthogonal() if up is None else up - d * up.dot(d)).normalized(); s = d.cross(up)
        rings.append([bm.verts.new(q + up * math.cos(a) * r + s * math.sin(a) * r * flat) for a in (2 * math.pi * j / n for j in range(n))])
    for i in range(len(rings) if closed else len(rings) - 1):
        a, b = rings[i], rings[(i + 1) % len(rings)]
        for j in range(n): bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
    if not closed: bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return put(bm, m)


def outline(pts, thick, m, at=(0, 0, 0), rot=(0, 0, 0), bevel=.003):
    """Плоская деталь по контуру, толщина по Y."""
    bm = bmesh.new(); v = [bm.verts.new((x, -thick / 2, z)) for x, z in pts]; f = bm.faces.new(v)
    e = bmesh.ops.extrude_face_region(bm, geom=[f]); bmesh.ops.translate(bm, vec=(0, thick, 0), verts=[q for q in e["geom"] if isinstance(q, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return put(bm, m, at, rot, bevel)


def done(name):
    global parts
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.name = name; o.data.name = name
    w = o.modifiers.new("w", "WEIGHTED_NORMAL"); w.keep_sharp = True; bpy.ops.object.modifier_apply(modifier="w")
    o.data.transform(Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))); parts = []
    print("ИТОГ", name, len(o.data.polygons), [round(v, 3) for v in o.dimensions])


PI = math.pi
# кружка эмалированная, ручка сбоку
lathe([(.036, -.047), (.0385, -.044), (.040, .044), (.0420, .0475), (.0405, .0490), (.0375, .0470), (.0365, -.036), (0, -.037)], "enamel", bevel=0)
lathe([(.0419, .0455), (.0428, .0478), (.0405, .0500), (.0380, .0478)], "rim", bevel=0); lathe([(0, .020), (.0370, .020)], "tea", bevel=0)
tube([(.0385, .030, 0), (.056, .031, 0), (.066, .016, 0), (.064, -.010, 0), (.052, -.026, 0), (.0385, -.027, 0)], .0036, "enamel", flat=1.9); done("mug")
# бутылка
lathe([(0, -.134), (.030, -.137), (.0355, -.133), (.0365, -.124), (.0365, .020), (.0340, .040), (.0240, .062), (.0155, .080), (.0135, .100), (.0135, .122), (.0160, .124), (.0160, .134), (.0135, .136), (.0105, .136), (.0100, .110), (0, .109)], "bottle", bevel=0)
lathe([(.0369, -.095), (.0370, -.094), (.0370, -.012), (.0369, -.011)], "label", bevel=0); done("bottle")
# ведро с дужкой
lathe([(0, -.139), (.100, -.140), (.106, -.146), (.109, -.140), (.146, .118), (.151, .122), (.151, .128), (.146, .130), (.142, .122), (.104, -.130), (0, -.131)], "zinc", bevel=0)
for y, r in ((-.03, .1262), (.06, .1388)): lathe([(r - .002, y - .006), (r + .0022, y), (r - .001, y + .006)], "zinc", bevel=0)
for s in (-1, 1): box((.008, .045, .034), "zinc", (s * .147, .108, 0), bevel=.003)
tube([(-.152, .112, 0), (-.150, .170, 0), (-.105, .232, 0), (-.05, .254, 0), (.05, .254, 0), (.105, .232, 0), (.150, .170, 0), (.152, .112, 0)], .0035, "zinc")
lathe([(.0095, -.050), (.0125, -.046), (.0115, 0), (.0125, .046), (.0095, .050)], "wood", (0, .255, 0), (0, 0, PI / 2)); done("bucket")
# каска: купол, рёбра, козырёк
dome = [(.118 * math.cos(a), -.030 + .108 * math.sin(a)) for a in (i / 16 * PI / 2 for i in range(17))]; dome[-1] = (0, .078)
lathe([(.112, -.031)] + dome, "helmet", sz=1.16, bevel=0)
lathe([(.112, -.036), (.128, -.037), (.131, -.033), (.127, -.029), (.112, -.026)], "helmet", sz=1.17, bevel=0)
bill = [(math.cos(a) * .112, -math.sin(a) * .112 * 1.16) for a in (PI * (.16 + .68 * i / 24) for i in range(25))]; bill2 = [(x * (1 + .10 * (1 - abs(x) / .11)) * 1.10, z * 1.0 - .040 * (1 - (x / .125) ** 2)) for x, z in bill]
outline(bill + bill2[::-1], .006, "helmet", (0, -.033, 0), bevel=.002)
for x in (-.036, 0, .036): tube([(x, .071 - abs(x) * .22, .075), (x, .0835 - abs(x) * .28, .0), (x, .071 - abs(x) * .22, -.075)], .0055, "helmet", flat=1.5)
lathe([(.030, 0), (.032, .003), (.032, .016), (.026, .022), (0, .023)], "rubber", (0, .012, -.128), (-PI / 2 + .25, 0, 0)); lathe([(.024, 0), (.024, .004), (0, .006)], "lens", (0, .0175, -.1495), (-PI / 2 + .25, 0, 0)); done("helmet")
box((.240, .062, .104), "clay", bevel=.006); done("brick")
# табурет
lathe([(.0, -.018), (.168, -.018), (.176, -.012), (.177, .010), (.170, .018), (0, .018)], "wood", (0, .222, 0), bevel=0)
for x in (-1, 1):
    for z in (-1, 1): lathe([(.012, -.225), (.016, -.10), (.019, .215)], "wood", (x * .118, 0, z * .118), (-z * .09, 0, x * .09))
for z in (-1, 1): lathe([(.009, -.13), (.011, 0), (.009, .13)], "wood", (0, -.07, z * .125), (0, 0, PI / 2)); lathe([(.009, -.13), (.011, 0), (.009, .13)], "wood", (z * .125, -.03, 0), (PI / 2, 0, 0))
done("stool")
# книга
box((.178, .0045, .250), "cover", (0, .0190, 0), bevel=.0018); box((.178, .0045, .250), "cover", (0, -.0190, 0), bevel=.0018); box((.168, .0340, .240), "paper", (.001, 0, 0), bevel=.001)
lathe([(.0215, -.125), (.0215, .125)], "cover", (-.0830, 0, 0), (PI / 2, 0, 0), sx=.42); done("book")
# рожковый ключ
head = lambda s: [(math.cos(a) * .031 * s, math.sin(a) * .033 * s) for a in (PI * (.5 + .14 + .02) + 2 * PI * i / 40 * .86 for i in range(41))]
def jaw(s, w, d): 
    c = [(math.sin(a) * .031 * s, -math.cos(a) * .033 * s) for a in (math.asin(w / (.031 * s)) + (2 * PI - 2 * math.asin(w / (.031 * s))) * i / 44 for i in range(45))]
    return c + [(-w, d), (-w * .5, d + w * .8), (w * .5, d + w * .8), (w, d)]
outline(jaw(1.0, .0125, -.008), .0150, "steel", (0, 0, -.175), (0, .26, 0), .0022); outline([(-a, b) for a, b in jaw(.82, .0098, -.006)][::-1], .0135, "steel", (0, 0, .178), (0, PI + .26, 0), .0022)
outline([(-.0125, -.160), (.0125, -.160), (.0105, -.12), (.0100, 0), (.0100, .13), (.0115, .162), (-.0115, .162), (-.0100, .13), (-.0100, 0), (-.0105, -.12)], .0100, "steel", bevel=.0030); done("wrench")
# --- Предметы для дел: предохранитель, пусковая рукоятка, бобина № 41 ----------------
lathe([(.0205, -.040), (.0215, -.036), (.0215, .036), (.0205, .040)], "enamel", bevel=.001)
for s in (-1, 1): lathe([(.0230, -.012), (.0238, -.010), (.0238, .010), (.0225, .012), (.0120, .013), (.0110, .024), (0, .0245)] if s > 0 else [(0, -.0245), (.0110, -.024), (.0120, -.013), (.0225, -.012), (.0238, -.010), (.0238, .010), (.0230, .012)], "brass", (0, s * .046, 0), bevel=.0008)
box((.030, .026, .0008), "label", (0, .004, .0212), bevel=0); box((.022, .003, .0006), "ink", (0, .009, .0218), bevel=0); box((.014, .003, .0006), "red", (0, .001, .0218), bevel=0)
done("fuse")
tube([(0, 0, .185), (0, 0, .010), (0, .006, -.004), (0, .020, -.012), (0, .115, -.016), (0, .130, -.022), (0, .136, -.036), (0, .136, -.165)], .0095, "steel", n=20)
lathe([(.0150, -.056), (.0172, -.050), (.0180, 0), (.0172, .050), (.0150, .056)], "wood", (0, .136, -.102), (PI / 2, 0, 0)); lathe([(.0135, -.020), (.0150, -.018), (.0150, .018), (.0135, .020)], "iron", (0, 0, .172), (PI / 2, 0, 0), n=6)
done("crank")
for s in (-1, 1):
    lathe([(.018, -.0011), (.0895, -.0011), (.0905, 0), (.0895, .0011), (.018, .0011)], "steel", (0, s * .0085, 0), bevel=0)
    for i in range(3): a = i * 2 * PI / 3; lathe([(0, -.0004), (.0175, -.0004), (.0175, .0004), (0, .0004)], "ink", (math.cos(a) * .052, s * .0099, math.sin(a) * .052), n=26, bevel=0)
lathe([(.020, -.0076), (.073, -.0076), (.0735, 0), (.073, .0076), (.020, .0076)], "tape", bevel=0); lathe([(.0070, -.0108), (.0205, -.0108), (.0205, .0108), (.0070, .0108)], "dark", bevel=.0006); box((.040, .0006, .020), "label", (.052, .0104, -.030), (0, .5, 0), 0); box((.024, .0006, .004), "red", (.052, .0108, -.030), (0, .5, 0), 0)
done("reel")
box((.400, .225, .200), "dark", (0, -.010, 0), bevel=.010); box((.412, .030, .212), "bakelite", (0, .112, 0), bevel=.006); box((.180, .110, .002), "label", (0, -.010, .1015), bevel=0); box((.150, .018, .001), "red", (0, .025, .1030), bevel=0)
for i in range(3): box((.120, .004, .001), "ink", (0, -.004 - i * .014, .1030), bevel=0)
for i in range(6): lathe([(.017, 0), (.017, .008), (.014, .012), (0, .012)], "bakelite", (-.130 + i * .052, .127, .030), n=20, bevel=0)
for s, m in ((-1, "red"), (1, "steel")): lathe([(.0125, 0), (.0110, .026), (0, .027)], "brass", (s * .150, .126, -.055), n=20, bevel=0); lathe([(.019, 0), (.019, .006)], m, (s * .150, .126, -.055), n=24, bevel=0)
for s in (-1, 1): box((.012, .060, .030), "steel", (s * .206, .070, 0), bevel=.003)
tube([(-.206, .085, 0), (-.200, .170, 0), (-.150, .205, 0), (-.050, .214, 0), (.050, .214, 0), (.150, .205, 0), (.200, .170, 0), (.206, .085, 0)], .0100, "rope", n=18); done("battery")
# ящик
for y in (-.112, -.0373, .0373, .112):
    for z in (-1, 1): box((.396, .069, .016), "wood", (0, y, z * .158), bevel=.003)
    for x in (-1, 1): box((.016, .069, .300), "wood", (x * .190, y, 0), bevel=.003)
for x in (-1, 1):
    for z in (-1, 1): box((.034, .300, .020), "wood", (x * .178, 0, z * .175), bevel=.003)
for i in range(4): box((.099, .016, .336), "wood", (-.150 + i * .100, .154, 0), bevel=.003); box((.099, .014, .310), "wood", (-.150 + i * .100, -.152, 0), bevel=.003)
for x in (-1, 1):
    for z in (-1, 1):
        for y in (-.11, .11): lathe([(.0045, 0), (.004, .0025), (0, .003)], "steel", (x * .178, y, z * .185), (z * PI / 2, 0, 0), n=16, bevel=0)
tube([(-.100, .150, 0), (-.098, .200, 0), (-.080, .226, 0), (-.045, .232, 0), (.045, .232, 0), (.080, .226, 0), (.098, .200, 0), (.100, .150, 0)], .0110, "rope", n=20); done("box")
# котелок с дужкой
lathe([(0, -.095), (.090, -.097), (.108, -.088), (.113, -.070), (.113, .070), (.118, .074), (.118, .080), (.110, .080), (.108, -.080), (0, -.088)], "soot", bevel=0)
lathe([(0, .092), (.060, .090), (.112, .083), (.119, .080), (.119, .076), (0, .076)], "soot", bevel=0); lathe([(.006, 0), (.006, .010), (.013, .014), (.013, .022), (0, .025)], "rubber", (0, .090, 0))
for s in (-1, 1): box((.008, .034, .026), "steel", (s * .117, .058, 0), bevel=.003)
tube([(-.121, .058, 0), (-.122, .110, 0), (-.088, .168, 0), (-.045, .187, 0), (.045, .187, 0), (.088, .168, 0), (.122, .110, 0), (.121, .058, 0)], .0036, "steel"); lathe([(.0085, -.046), (.0112, -.042), (.0112, .042), (.0085, .046)], "wood", (0, .187, 0), (0, 0, PI / 2)); done("pot")
# канистра: ручка вдоль X, чтобы брать сверху
box((.340, .330, .165), "red", (0, -.045, 0), bevel=.030)
for z in (-1, 1):
    for a in (.62, -.62): box((.250, .014, .008), "red", (0, -.045, z * .0815), (0, 0, a), .0035)
    outline([(-.12, -.0), (.12, 0)] + [(.12 * math.cos(t), .0) for t in ()], .001, "red") if False else None
box((.344, .010, .012), "red", (0, -.045, .0825), bevel=.004) if False else None
tube([(-.105, .110, 0), (-.100, .165, 0), (-.078, .186, 0), (-.040, .190, 0), (.040, .190, 0), (.066, .186, 0), (.084, .165, 0), (.088, .110, 0)], .0115, "red", n=20)
lathe([(.026, 0), (.026, .030), (.030, .032), (.031, .050), (.028, .054), (0, .055)], "rubber", (.128, .112, 0), (0, 0, -.35)); done("fuel")
# фонарь: рукоятка вниз, свет вперёд. Середина рукоятки в нуле.
F = (-PI / 2, 0, 0)                       # ось Y детали смотрит вперёд
lathe([(.0150, -.066), (.0185, -.062), (.0170, -.040), (.0165, 0), (.0170, .035), (.0195, .060)], "rubber", bevel=0, sz=1.12); lathe([(.0205, -.006), (.0215, -.002), (.0205, .006)], "rubber", (0, -.064, 0), sz=1.12)
for i in range(5): lathe([(.0166, -.0025), (.0176, 0), (.0166, .0025)], "rubber", (0, -.040 + i * .016, 0), sz=1.12, bevel=0)
Yb = .098
lathe([(0, -.100), (.022, -.100), (.0270, -.097), (.0285, -.090), (.0285, -.074)], "rubber", (0, Yb, 0), F, bevel=0)          # задняя крышка
lathe([(.0300, -.076), (.0318, -.073), (.0318, .046), (.0305, .050)], "grey", (0, Yb, 0), F, bevel=0)                            # корпус
lathe([(.0300, .048), (.0325, .052), (.0415, .066), (.0430, .072), (.0430, .100)], "grey", (0, Yb, 0), F, bevel=0)              # голова
for y in (.074, .081, .088): lathe([(.0425, y - .0022), (.0446, y - .001), (.0446, y + .001), (.0425, y + .0022)], "grey", (0, Yb, 0), F, bevel=0)
lathe([(.0428, .096), (.0455, .098), (.0460, .102), (.0460, .110), (.0445, .113), (.0410, .113), (.0400, .104)], "yellow", (0, Yb, 0), F, bevel=0)
lathe([(.0405, .104), (.030, .1055), (0, .106)], "lens", (0, Yb, 0), F, bevel=0)
for i in range(7): lathe([(.0312, -.062 + i * .007 - .0022), (.0332, -.062 + i * .007 - .001), (.0332, -.062 + i * .007 + .001), (.0312, -.062 + i * .007 + .0022)], "rubber", (0, Yb, 0), F, bevel=0)
box((.030, .020, .052), "grey", (0, .064, .002), bevel=.007); lathe([(.0085, 0), (.0085, .004), (.0070, .0055), (0, .006)], "red", (0, Yb + .030, -.012), n=32, bevel=0); done("hand_lamp")
# --- Приборы станции. Лицом к +Z, начало посередине лицевой стороны ---------
Z = (PI / 2, 0, 0)                        # ось Y детали смотрит на нас


def screw(x, y, z, r=.007): lathe([(r, 0), (r * .9, .003), (0, .004)], "steel", (x, y, z), Z, n=14, bevel=0); box((r * 1.5, .0012, .002), "ink", (x, y, z + .0035), (0, 0, x * 40 + y * 90), 0)


def gauge(x, y, z, r, needle=.5, ticks=11):
    lathe([(r * 1.12, 0), (r * 1.16, .008), (r * 1.10, .022), (r * 1.0, .024), (r * .98, .012)], "bakelite", (x, y, z), Z, n=44, bevel=0)
    lathe([(0, .007), (r, .007), (r, .010), (0, .010)], "dial", (x, y, z), Z, n=40, bevel=0)
    for i in range(ticks):
        a = PI * (1.25 - 1.5 * i / (ticks - 1)); long = .20 if i % 5 == 0 else .11; q = r * (.90 - long / 2)
        box((r * long, r * (.045 if i % 5 == 0 else .025), .0012), "red" if i > ticks - 4 else "ink", (x + math.cos(a) * q, y + math.sin(a) * q, z + .0112), (0, 0, a), 0)
    a = PI * (1.25 - 1.5 * needle); box((r * .85, r * .035, .0015), "ink", (x + math.cos(a) * r * .34, y + math.sin(a) * r * .34, z + .0135), (0, 0, a), 0); lathe([(r * .09, 0), (r * .07, .005), (0, .006)], "brass", (x, y, z + .012), Z, n=14, bevel=0)
    box((r * .55, r * .10, .001), "ink", (x, y - r * .42, z + .0112), (0, 0, 0), 0)


def knob(x, y, z, r=.020): lathe([(r * 1.25, 0), (r * 1.25, .003), (r, .005), (r * .92, .022), (r * .7, .025), (0, .025)], "bakelite", (x, y, z), Z, n=26, bevel=0); box((r * .16, r * .8, .002), "strip", (x, y + r * .45, z + .0255), (0, 0, 0), 0)


def switch(x, y, z, on=True):
    lathe([(.013, 0), (.013, .004), (.009, .007), (0, .007)], "steel", (x, y, z), Z, n=18, bevel=0); a = .5 if on else -.5
    lathe([(.0035, 0), (.0048, .024), (.0048, .028), (0, .030)], "steel", (x, y, z + .005), (PI / 2 - a, 0, 0), n=12, bevel=0)


def pilot(x, y, z, m): lathe([(.013, 0), (.013, .006), (.010, .008)], "steel", (x, y, z), Z, n=18, bevel=0); lathe([(.0095, .006), (.0095, .012), (.006, .018), (0, .020)], m, (x, y, z), Z, n=18, bevel=0)


def tag(x, y, z, w): box((w, .013, .0012), "dial", (x, y, z + .0008), (0, 0, 0), 0); box((w * .72, .0035, .0006), "ink", (x, y, z + .0017), (0, 0, 0), 0)


def vents(x, y, z, w, n, gap=.018):
    for i in range(n): box((w, .0055, .004), "ink", (x, y - i * gap, z), (0, 0, 0), .001); box((w, .004, .010), "plate", (x, y - i * gap + .006, z + .003), (.5, 0, 0), .001)


# стойка радиорубки 1,3 x 1,1 x 0,45
box((1.29, 1.09, .43), "plate", (0, 0, -.225), bevel=.012)
for y, h in ((.36, .32), (.02, .32), (-.36, .36)):
    box((1.22, h, .012), "dark", (0, y, -.002), bevel=.004)
    for x in (-.59, .59):
        for q in (-.5, .5): screw(x, y + q * (h - .05), .005)
for i, n in enumerate((.35, .62, .18)): gauge(-.42 + i * .27, .37, .004, .098, n); tag(-.42 + i * .27, .235, .004, .10)
box((.24, .20, .010), "iron", (.44, .37, .006), bevel=.004); box((.215, .175, .004), "ink", (.44, .37, .011), bevel=.002)
for i in range(6): box((.006, .165, .006), "steel", (.355 + i * .034, .37, .014), bevel=.002)
for i in range(7): knob(-.52 + i * .145, .075, .004, .024 if i % 3 else .034); tag(-.52 + i * .145, .125, .004, .07)
for i in range(12): switch(-.52 + i * .092, -.045, .004, i % 3 != 1); tag(-.52 + i * .092, -.085, .004, .05)
for i in range(5): pilot(.40 + i * .045, .012, .004, "lampred" if i in (0, 3) else "lampgreen")
vents(-.33, -.26, .005, .46, 9); box((.42, .20, .006), "dial", (.30, -.33, .006), (0, 0, .02), .001)
for i in range(9): box((.34 - (i * 37 % 11) * .013, .005, .0006), "ink", (.29, -.255 - i * .018, .0096), (0, 0, .02), 0)
for i in range(3): lathe([(.017, 0), (.017, .008), (.011, .010), (.011, .004)], "brass", (.06 + i * .06, -.50, .004), Z, n=18, bevel=0)
tube([(.06, -.50, .01), (.05, -.56, .07), (.10, -.64, .09), (.17, -.60, .06), (.18, -.50, .01)], .0055, "rubber")
for x in (-.60, .60): tube([(x, .20, .0), (x, .20, .045), (x, .10, .05), (x, -.10, .05), (x, -.20, .045), (x, -.20, .0)], .009, "steel")
done("rack")
# щит генератора 0,9 x 0,62
box((.92, .64, .05), "iron", (0, 0, -.02), bevel=.008); box((.86, .58, .014), "plate", (0, 0, .010), bevel=.005)
for x in (-.40, .40):
    for y in (-.26, .26): screw(x, y, .017, .010)
gauge(-.27, .11, .017, .105, .15); gauge(.0, .11, .017, .105, .55); tag(-.27, -.035, .017, .11); tag(0, -.035, .017, .11)
for i in range(3): pilot(-.32 + i * .06, -.10, .017, ("lampred", "lampgreen", "lampred")[i])
for i in range(4): switch(-.10 + i * .055, -.10, .017, i % 2 == 0)
box((.20, .36, .016), "dark", (.28, .02, .020), bevel=.004); box((.028, .24, .008), "ink", (.28, .02, .028), bevel=.003)
lathe([(.011, 0), (.012, .10), (.017, .11), (.022, .13), (.018, .155), (0, .16)], "red", (.28, .08, .02), (PI / 2 - .55, 0, 0)); box((.30, .10, .003), "dial", (-.22, -.21, .018), (0, 0, -.015), .001)
for i in range(4): box((.24 - i % 2 * .05, .005, .0006), "ink", (-.22, -.178 - i * .02, .0202), (0, 0, -.015), 0)
done("genpanel")
# топка котла 0,8 x 0,62
box((.86, .68, .05), "iron", (0, 0, -.01), bevel=.012); box((.72, .54, .035), "soot", (0, 0, .025), bevel=.014); box((.60, .10, .012), "iron", (0, .16, .045), bevel=.006)
for i in range(5): box((.085, .020, .014), "ink", (-.22 + i * .11, .16, .051), bevel=.003)
for y in (-.17, .17): box((.16, .05, .03), "iron", (-.36, y, .038), bevel=.008); lathe([(.018, -.05), (.018, .05)], "steel", (-.40, y, .045), n=20)
tube([(.18, -.05, .05), (.20, -.05, .10), (.29, -.05, .105), (.31, -.05, .05)], .013, "steel"); box((.05, .16, .03), "iron", (.35, -.03, .045), bevel=.008)
for x in (-.38, -.13, .13, .38):
    for y in (-.31, .31): lathe([(.017, 0), (.015, .010), (0, .013)], "iron", (x, y, .014), Z, n=16, bevel=0)
done("firedoor")
# пульт насоса 0,95 x 0,75
box((.96, .76, .05), "iron", (0, 0, -.015), bevel=.010); box((.88, .68, .02), "plate", (0, 0, .015), bevel=.006); gauge(-.25, .14, .025, .13, .72); gauge(.10, .17, .025, .085, .4); gauge(.32, .17, .025, .085, .9)
for i in range(3): lathe([(.030, 0), (.030, .008), (.024, .012), (.022, .030), (0, .032)], ("red", "dark", "lampgreen")[i], (-.02 + i * .10, -.03, .025), Z, n=26, bevel=0); tag(-.02 + i * .10, -.085, .025, .07)
vents(.10, -.15, .026, .40, 6); box((.22, .15, .004), "dial", (-.27, -.18, .027), (0, 0, .03), .001)
for i in range(5): box((.17 - i % 2 * .04, .005, .0006), "ink", (-.27, -.13 - i * .022, .0296), (0, 0, .03), 0)
tube([(-.40, -.34, .02), (-.41, -.46, .05), (-.36, -.60, .03), (-.38, -.75, -.02)], .016, "rubber"); done("pumppanel")
# тумба лифта: табличка, лампы, прорезь рычага. 0,56 x 1,1
box((.54, 1.10, .02), "plate", (0, 0, .004), bevel=.006); box((.10, .40, .02), "dark", (0, .30, .016), bevel=.006); box((.030, .33, .012), "ink", (0, .30, .024), bevel=.004)
for y, m in ((.44, "lampgreen"), (.16, "lampred")): pilot(.13, y, .014, m); box((.05, .012, .001), "dial", (.20, y, .015), (0, 0, 0), 0)
box((.38, .26, .004), "dial", (0, -.16, .016), (0, 0, -.012), .001); box((.30, .030, .0008), "red", (0, -.075, .0186), (0, 0, -.012), 0)
for i in range(6): box((.29 - (i * 5 % 3) * .05, .008, .0008), "ink", (-.01, -.125 - i * .025, .0186), (0, 0, -.012), 0)
vents(0, -.36, .015, .34, 6)
for x in (-.24, .24):
    for y in (-.52, .52): screw(x, y, .014, .010)
done("liftpanel")
# катушечный магнитофон, клавиши к нам
box((.56, .15, .46), "wood", (0, -.075, -.23), bevel=.010); box((.52, .012, .42), "plate", (0, .004, -.23), bevel=.004)
for x in (-.135, .135):
    lathe([(.022, .0), (.022, .028), (.012, .032), (0, .032)], "steel", (x, .010, -.29)); lathe([(.115 if x < 0 else .070, .0), (.115 if x < 0 else .070, .011), (.030, .011), (.030, 0)], "tape", (x, .016, -.29), n=48, bevel=0)
    for a in range(3):
        for y in (.013, .030): box((.075, .0025, .034), "zinc", (x + math.cos(a * 2.094 + x) * .072, y, -.29 - math.sin(a * 2.094 + x) * .072), (0, a * 2.094 + x, 0), .001)
    for y in (.013, .030): tube([(x + math.cos(q * .5236) * .122, y, -.29 + math.sin(q * .5236) * .122) for q in range(12)], .0028, "zinc", n=8, closed=True)
box((.17, .040, .070), "dark", (0, .030, -.105), bevel=.006); tube([(-.135, .022, -.175), (-.06, .022, -.112), (0, .022, -.082), (.06, .022, -.112), (.135, .022, -.22)], .0016, "tape", n=6)
gauge(.20, -.075, .001, .040, .6, 7); box((.022, .050, .006), "lampgreen", (.115, -.075, .002), bevel=.002)
for i in range(6): box((.034, .022, .030), "red" if i == 1 else "bakelite", (-.24 + i * .038, .012, -.030), (.25, 0, 0), .004)
for i in range(3): knob(-.22 + i * .07, -.075, .001, .019)
for x in (-.27, .27):
    for z in (-.012, -.448):
        for y in (-.14, .0): box((.030, .022, .030), "brass", (x, y, z), bevel=.005)
done("deck")
# телефон на столе
box((.20, .045, .22), "bakelite", (0, .022, 0), bevel=.012); box((.17, .06, .13), "bakelite", (0, .070, -.035), (-.22, 0, 0), .020)
lathe([(.052, 0), (.054, .006), (.046, .010), (0, .010)], "strip", (0, .062, .060), (.45, 0, 0), n=40, bevel=0); lathe([(.018, .010), (.016, .015), (0, .016)], "bakelite", (0, .062, .060), (.45, 0, 0), n=24, bevel=0)
for i in range(10): a = i * .55 + .6; lathe([(.0068, .0104), (0, .0106)], "ink", (math.cos(a) * .034, .062 - .4 * -.0 + math.sin(a) * -.015, .060 + math.sin(a) * .031), (.45, 0, 0), n=12, bevel=0)
tube([(-.105, .122, -.045), (-.085, .140, -.045), (0, .146, -.045), (.085, .140, -.045), (.105, .122, -.045)], .016, "bakelite", n=18)
for x in (-.105, .105): lathe([(.030, -.016), (.032, .002), (.020, .016), (0, .017)], "bakelite", (x, .118, -.045), n=26, bevel=0)
tube([(-.10, .10, -.05), (-.16, .02, -.02), (-.15, .012, .06), (-.19, .012, .10), (-.14, .012, .13)], .004, "rubber", n=8); done("phone")
# щит с шестью рубильниками 1,5 x 0,9
box((1.52, .94, .10), "iron", (0, 0, -.05), bevel=.012); box((1.44, .86, .016), "plate", (0, 0, .004), bevel=.006)
for i in range(6):
    x = -.575 + i * .23; box((.17, .46, .018), "bakelite", (x, .04, .020), bevel=.006)
    for y in (.20, -.10): box((.05, .06, .035), "brass", (x, y, .038), bevel=.006)
    pilot(x, .34, .014, "lampred"); box((.10, .045, .002), "dial", (x, -.27, .014), bevel=0)
for x in (-.68, .68):
    for y in (-.38, .38): screw(x, y, .012, .012)
box((.60, .09, .003), "dial", (0, -.37, .014), (0, 0, .008), .001)
for x in (-.5, -.2, .1, .4): tube([(x, .47, -.04), (x, .80, -.05), (x + .04, 1.3, -.05), (x, 2.2, -.05)], .018, "rubber", n=10)
done("breaker")
box((.022, .22, .010), "brass", (-.030, .11, 0), bevel=.003); box((.022, .22, .010), "brass", (.030, .11, 0), bevel=.003); box((.11, .024, .030), "bakelite", (0, .225, .006), bevel=.008); lathe([(.010, 0), (.013, .05), (.011, .085), (0, .088)], "red", (0, .225, .012), Z, n=20); done("knife")
# швабра, шкаф и дверца
lathe([(.013, -.75), (.013, .62)], "wood", n=18); box((.30, .05, .07), "wood", (0, -.76, 0), bevel=.008)
for i in range(26): tube([(-.14 + i * .011, -.77, (i % 3 - 1) * .02), (-.15 + i * .012, -.86, (i % 5 - 2) * .02), (-.17 + i * .0135, -.97, (i % 4 - 1.5) * .035)], .006, "rope", n=6)
done("mop")
for at, sz in (((0, .95, -.235), (.62, 1.9, .02)), ((-.30, .95, 0), (.02, 1.9, .48)), ((.30, .95, 0), (.02, 1.9, .48)), ((0, 1.89, 0), (.62, .02, .48)), ((0, .06, 0), (.62, .02, .48)), ((0, 1.55, -.02), (.58, .015, .42))): box(sz, "plate", at, bevel=.004)
done("locker")
box((.58, 1.80, .02), "plate", (.29, .97, 0), bevel=.006); vents(.29, 1.70, .012, .34, 6); vents(.29, .40, .012, .34, 6); box((.03, .12, .03), "steel", (.53, 1.0, .02), bevel=.006); box((.16, .07, .002), "dial", (.29, 1.45, .012), (0, 0, .02), .001); done("lockerdoor")
# банка с мутной водой, коробка плёнки, фотография, верстак, табурет врача
lathe([(0, 0), (.055, 0), (.060, .008), (.060, .150), (.046, .168), (.046, .180), (.043, .180), (.043, .166), (.056, .148), (.056, .010), (0, .008)], "bottle", bevel=0); lathe([(0, .010), (.055, .010), (.055, .120), (0, .120)], "tape", bevel=0); lathe([(.049, .172), (.050, .195), (0, .197)], "steel", bevel=0); done("jar")
box((.19, .19, .022), "label", (0, .095, 0), bevel=.003); box((.12, .05, .001), "dial", (0, .12, .0118), (0, 0, .03), 0); box((.09, .004, .001), "ink", (0, .125, .0124), (0, 0, .03), 0); done("reelbox")
box((2.2, .07, .75), "wood", (0, .86, 0), bevel=.008); box((.20, .16, .16), "iron", (.80, .97, .20), bevel=.015); box((.10, .13, .12), "iron", (.80, 1.05, .32), bevel=.010); lathe([(.010, -.13), (.010, .13)], "steel", (.80, 1.02, .42), (0, 0, PI / 2), n=16)
for x in (-1.02, 1.02):
    for z in (-.30, .30): box((.09, .83, .09), "wood", (x, .415, z), bevel=.006)
box((2.0, .04, .60), "wood", (0, .22, 0), bevel=.005)
for i, x in enumerate((-.7, -.45, -.2, .1)): box((.03 + i * .01, .025, .24 + i * .03), "steel", (x, .91, -.05 + i * .06), (0, i * .7, 0), .005); lathe([(.014, -.05), (.014, .05)], "red", (x + .02, .915, .10 + i * .05), (PI / 2, 0, i * .7), n=14)
done("bench")
lathe([(.33, -.10), (.335, -.06), (.335, .06), (.33, .10), (.20, .10), (.19, .05), (.19, -.05), (.20, -.10)], "rubber", n=52, bevel=0)
for i in range(26): a = i * 2 * PI / 26; box((.035, .17, .020), "rubber", (math.cos(a) * .335, 0, math.sin(a) * .335), (0, -a, 0), .004)
done("tyre")
# --- Куртка на крючке: клеёнка в складках -----------------------------------
import numpy as np, openvdb
H = .0065; lo = np.array((-.36, -1.0, -.20)); hi = np.array((.36, .10, .20)); gx = [np.arange(lo[i], hi[i], H, dtype=np.float32) for i in range(3)]; X, Y, W = np.meshgrid(*gx, indexing="ij")
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
smin = lambda a, b, k: (lambda h: b + (a - b) * h - k * h * (1 - h))(np.clip(.5 + .5 * (b - a) / k, 0, 1))
down = np.clip(-Y, 0, 1); wide = .045 + .125 * ss(.02, .16, down) + .055 * ss(.2, .9, down); deep = .035 + .035 * ss(.02, .2, down) + .035 * ss(.3, .9, down); ang = np.arctan2(W / deep, X / wide)
pleat = 1 + ss(.18, .85, down) * (.085 * np.sin(ang * 5 + 1.5 * np.sin(down * 4)) + .045 * np.sin(ang * 11 + 4 + down * 5)) + .012 * np.sin(down * 26 + ang * 2) * ss(.1, .3, down)
coat = (np.sqrt((X / (wide * pleat)) ** 2 + (W / (deep * pleat)) ** 2) - 1) * deep * .8; coat = np.maximum(coat, np.maximum(-Y - .86 - .012 * np.sin(ang * 5), Y + .015))


def limb(a, b, ra, rb, f):
    a, b = np.array(a), np.array(b); d = b - a; t = np.clip(((X - a[0]) * d[0] + (Y - a[1]) * d[1] + (W - a[2]) * d[2]) / d.dot(d), 0, 1); r = ra + (rb - ra) * t
    q = np.sqrt((X - a[0] - d[0] * t) ** 2 + (Y - a[1] - d[1] * t) ** 2 + ((W - a[2] - d[2] * t) * 1.25) ** 2); return q - r * (1 + .035 * np.sin(t * f * .8 + 2 * np.sin(t * 9) + X * 25) + .05 * np.exp(-((t - .93) / .08) ** 2))


for sx in (-1, 1):
    arm = limb((sx * .155, -.13, .0), (sx * .225, -.40, .018), .050, .052, 21); arm = smin(arm, limb((sx * .225, -.40, .018), (sx * .235, -.68, .05), .050, .056, 24), .02); coat = smin(coat, arm, .012)
hood = np.sqrt((X / .105) ** 2 + ((Y + .10) / .115) ** 2 + ((W + .062) / .048) ** 2) - 1; coat = smin(coat, hood * .048 + .003 * np.sin(X * 60 + 2) * np.sin(Y * 45), .014)
collar = np.maximum(np.abs(np.sqrt((X / .085) ** 2 + ((W - .012) / .052) ** 2) - 1) * .052 - .007, np.abs(Y + .035 + .25 * np.maximum(W, 0)) - .038); coat = smin(coat, collar, .008)
flap = np.maximum(np.abs(X - .012 * np.sin(down * 9)) - .026, np.maximum(np.abs(coat - .004) - .005, np.maximum(-Y - .80, Y + .13))); flap = np.where(W > 0, flap, 9); coat = np.minimum(coat, flap)
for sx in (-1, 1): p_ = np.maximum(np.maximum(np.abs(X - sx * .115) - .052, np.abs(Y + .60) - .012 - .008 * (sx * X > .1)), np.abs(coat - .004) - .006); coat = np.minimum(coat, np.where(W > 0, p_, 9))
g_ = openvdb.FloatGrid(); g_.copyFromArray(np.clip(coat, -.04, .04).astype(np.float32)); pt, tr, qd = g_.convertToPolygons(isovalue=0.0, adaptivity=0.0); pt = lo + np.asarray(pt) * H
me = bpy.data.meshes.new("c"); me.from_pydata(pt.tolist(), [], [tuple(q[::-1]) for q in qd.tolist()] + [tuple(t[::-1]) for t in tr.tolist()]); ob = bpy.data.objects.new("c", me); bpy.context.scene.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
me.materials.append(mat("oilskin")); me.materials.append(mat("strip"))
m_ = ob.modifiers.new("s", "SMOOTH"); m_.iterations = 3; bpy.ops.object.modifier_apply(modifier="s"); m_ = ob.modifiers.new("d", "DECIMATE"); m_.ratio = min(1, 9000 / (len(me.polygons) * 2)); bpy.ops.object.modifier_apply(modifier="d")
for f in ob.data.polygons: f.material_index = 1 if -.735 < f.center.y < -.700 else 0
ob.data.shade_smooth(); parts.append(ob)
for i in range(5): lathe([(.011, 0), (.011, .003), (.007, .0045), (0, .003)], "bakelite", (.0, -.19 - i * .13, .080 + .010 * i), Z, n=16, bevel=0)
tube([(0, .0, .0), (0, .035, .0), (0, .05, .018)], .004, "steel"); done("coat")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, export_apply=True); print("ИТОГ готово", os.path.getsize(out) // 1024, "КБ")
