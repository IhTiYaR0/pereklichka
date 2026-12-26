"""Строит модели леса. Запуск: blender -b -P blender/make_models.py -- assets/models"""
import sys, math, random
import bpy
from mathutils import Vector, Matrix, noise

OUT = sys.argv[sys.argv.index("--") + 1]
UP = Vector((0, 0, 1))


class Build:
    """Копит вершины и грани, потом отдаёт одну модель. Имя материала читает игра."""
    def __init__(self, seed=1):
        self.v, self.f, self.uv, self.m, self.names = [], [], [], [], []
        self.r = random.Random(seed)

    def mat(self, name):
        if name not in self.names:
            self.names.append(name)
        return self.names.index(name)

    def face(self, idx, uvs, name):
        self.f.append(idx); self.uv.append(uvs); self.m.append(self.mat(name))

    def quad(self, pts, uvs, name):
        i = len(self.v); self.v += [Vector(p) for p in pts]
        self.face(list(range(i, i + len(pts))), uvs, name)

    def tube(self, pts, radii, sides, name, tile=(1, 1), cap=None, rough=0.0):
        """Труба по точкам: ствол, ветка, бревно."""
        rings, along, n = [], 0.0, None
        for k, p in enumerate(pts):
            d = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
            n = (n - d * n.dot(d)).normalized() if n else d.orthogonal().normalized()
            b = d.cross(n)
            if k:
                along += (p - pts[k - 1]).length
            ring = []
            for s in range(sides + 1):
                a = math.tau * s / sides
                r = radii[k]
                if rough:
                    r *= 1 + rough * noise.noise(Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, along * 1.3 + 5 * rough)))
                ring.append((len(self.v), s / sides * tile[0], along * tile[1]))
                self.v.append(p + (n * math.cos(a) + b * math.sin(a)) * r)
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for s in range(sides):
                q = [a[s], a[s + 1], b[s + 1], b[s]]
                self.face([x[0] for x in q], [x[1:] for x in q], name)
        if cap:
            for ring, p in ((rings[0][::-1], pts[0]), (rings[-1], pts[-1])):
                q = ring[:-1] if ring is rings[-1] else ring[1:]
                self.face([x[0] for x in q], [(0.5 + 0.5 * math.cos(i), 0.5 + 0.5 * math.sin(i)) for i in range(len(q))], cap)

    def box(self, size, at=(0, 0, 0), rot=None, name="wood", scale=0.45):
        x, y, z = (s / 2 for s in size)
        m = Matrix.Translation(Vector(at)) @ (rot.to_4x4() if rot else Matrix())
        for n, u, v in ((Vector((1, 0, 0)), Vector((0, 1, 0)), UP), (Vector((-1, 0, 0)), Vector((0, -1, 0)), UP),
                        (Vector((0, 1, 0)), Vector((-1, 0, 0)), UP), (Vector((0, -1, 0)), Vector((1, 0, 0)), UP),
                        (UP, Vector((1, 0, 0)), Vector((0, 1, 0))), (-UP, Vector((1, 0, 0)), Vector((0, -1, 0)))):
            h = Vector((x, y, z)); hu = abs(u.dot(h)); hv = abs(v.dot(h)); hn = abs(n.dot(h))
            o = self.r.random()
            long_u = hu > hv
            pts, uvs = [], []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                pts.append(m @ (n * hn + u * hu * a + v * hv * b))
                t = (hu * a * scale + o, hv * b * scale)
                uvs.append((t[1] + o, t[0]) if long_u else t)
            self.quad(pts, uvs, name)

    def save(self, name, smooth=40):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        for n in self.names:
            me.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
        layer = me.uv_layers.new(name="UVMap").data
        i = 0
        for p, uvs, m in zip(me.polygons, self.uv, self.m):
            p.material_index = m
            p.use_smooth = smooth > 0
            for t in uvs:
                layer[i].uv = t; i += 1
        me.validate()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        if smooth:
            me.set_sharp_from_angle(angle=math.radians(smooth))
        for o in bpy.context.scene.objects:
            o.select_set(o is ob)
        bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_apply=True,
                                  export_animations=False, export_yup=True)
        print("модель", name, "треугольников", sum(len(f) - 2 for f in self.f))


def needle_branch(b, base, az, length, droop, width):
    d = Vector((math.cos(az), math.sin(az), 0.0))
    side = Vector((-d.y, d.x, 0))
    pts = [base, base + d * length * 0.5 - UP * droop * length * 0.12, base + d * length - UP * droop * length * 0.45]
    for tilt in (0.35, -0.75):
        w = (side * math.cos(tilt) + UP * math.sin(tilt)) * width * length / 2
        for k in range(2):
            v0, v1 = k / 2, (k + 1) / 2
            b.quad([pts[k] - w, pts[k] + w, pts[k + 1] + w, pts[k + 1] - w], [(0, v0), (1, v0), (1, v1), (0, v1)], "needles")


def dead_twig(b, p, az, length, r):
    q, pts = p.copy(), [p.copy()]
    d = Vector((math.cos(az), math.sin(az), b.r.uniform(-0.25, 0.25)))
    for _ in range(3):
        d = (d + Vector([b.r.uniform(-0.3, 0.3) for _ in range(3)])).normalized()
        q = q + d * length / 3; pts.append(q.copy())
    b.tube(pts, [r, r * 0.75, r * 0.45, r * 0.12], 4, "bark", (1, 0.5))
    if length > 0.8:
        e = (d.cross(UP) * b.r.choice((-1, 1)) + d * 0.7).normalized()
        b.tube([pts[1], pts[1] + e * length * 0.22, pts[1] + e * length * 0.42 - UP * 0.05], [r * 0.5, r * 0.32, r * 0.06], 3, "bark", (1, 0.5))


def tree(name, seed, tall, radius, crown, dead=False):
    b = Build(seed)
    pts, radii, p = [], [], Vector((0, 0, -0.35))
    lean = Vector((b.r.uniform(-0.025, 0.025), b.r.uniform(-0.025, 0.025), 0))
    n = 15
    for k in range(n + 1):
        t = k / n
        z = -0.35 + (tall + 0.35) * t ** 1.35
        wob = Vector((noise.noise(Vector((seed, z * 0.22, 0))), noise.noise(Vector((0, z * 0.22, seed))), 0)) * 0.28 * min(1, z / 3 + 0.05)
        pts.append(Vector((0, 0, z)) + lean * z + wob)
        flare = 1 + 0.85 * math.exp(-max(z, 0) * 4.2)
        radii.append(max(0.02, radius * (1 - t * 0.0 - (z / tall) * 0.9) * flare))
    b.tube(pts, radii, 11, "bark", (2, 0.42), rough=0.16)
    def at(z):
        for a, c in zip(pts, pts[1:]):
            if a.z <= z <= c.z:
                return a.lerp(c, (z - a.z) / (c.z - a.z))
        return pts[-1]
    for k in range(5):                                       # корни
        a = math.tau * k / 5 + b.r.uniform(-0.4, 0.4)
        o = Vector((math.cos(a), math.sin(a), 0)); l = b.r.uniform(0.5, 0.95)
        b.tube([o * radius * 0.7 + UP * 0.28, o * (radius + l * 0.45) + UP * 0.05, o * (radius + l) - UP * 0.12],
               [radius * 0.42, radius * 0.27, 0.03], 5, "bark", (1, 0.6))
    for k in range(18 if dead else 11):
        z = b.r.uniform(1.6, tall * 0.9 if dead else crown + 1)
        dead_twig(b, at(z), b.r.random() * math.tau, b.r.uniform(0.35, 2.2 if dead else 1.3), radius * b.r.uniform(0.09, 0.17))
    if not dead:
        z = crown
        while z < tall - 0.2:
            k = (z - crown) / (tall - crown)
            for _ in range(4):
                needle_branch(b, at(z), b.r.random() * math.tau, (2.7 * (1 - k) ** 0.8 + 0.4) * b.r.uniform(0.75, 1.15),
                              b.r.uniform(0.3, 1.1), 0.62)
            z += 0.52 + 0.15 * k
    b.save(name, 60)


def sapling(name, seed, tall):
    b = Build(seed)
    b.tube([Vector((0, 0, -0.1)), Vector((0.03, 0, tall * 0.5)), Vector((0, 0.02, tall))], [0.045, 0.03, 0.006], 5, "bark", (1, 0.6))
    z = 0.15
    while z < tall:
        k = z / tall
        for i in range(5):
            needle_branch(b, Vector((0, 0, z)), math.tau * i / 5 + b.r.random(), (tall * 0.42 * (1 - k) + 0.16) * b.r.uniform(0.8, 1.15), b.r.uniform(0.1, 0.8), 0.6)
        z += 0.2 + 0.04 * tall
    b.save(name, 60)


def cards(name, seed, mat, count, h, w, spread, lean):
    b = Build(seed)
    for i in range(count):
        a = math.tau * i / count + b.r.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0)); s = Vector((-d.y, d.x, 0)) * w / 2
        k = b.r.uniform(0.8, 1.15)
        p = [d * spread, d * (spread + lean * 0.4 * k) + UP * h * 0.6 * k, d * (spread + lean * k) + UP * h * (0.95 if mat == "grass" else 0.72) * k]
        for j in range(2):
            b.quad([p[j] - s, p[j] + s, p[j + 1] + s, p[j + 1] - s], [(0, j / 2), (1, j / 2), (1, (j + 1) / 2), (0, (j + 1) / 2)], mat)
    b.save(name, 80)


def rock(name, seed, size, cuts=3):
    import bmesh
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=cuts, radius=0.5)
    b = Build(seed)
    o = Vector((seed * 3.1, seed * 1.7, 0))
    for v in bm.verts:
        d = v.co.normalized()
        k = 1 + 0.42 * noise.noise(d * 1.3 + o) + 0.16 * noise.noise(d * 3.4 + o)
        k -= 0.12 * abs(noise.noise(d * 6 + o))
        v.co = Vector([max(-0.42, min(0.42, x)) for x in d * 0.55 * k])
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) * 1.2
    bm.normal_update()
    b.v = [v.co.copy() for v in bm.verts]
    for f in bm.faces:
        n = f.normal; ax = max(range(3), key=lambda i: abs(n[i]))
        i, j = [(1, 2), (0, 2), (0, 1)][ax]
        b.face([v.index for v in f.verts], [(v.co[i] * 0.7, v.co[j] * 0.7) for v in f.verts], "rock")
    b.save(name, 38)


def cabin():
    b = Build(3); R, H = 0.17, 8
    def log(p, q):
        j = lambda: Vector((b.r.uniform(-0.015, 0.015), b.r.uniform(-0.015, 0.015), b.r.uniform(-0.015, 0.015)))
        r = R * b.r.uniform(0.92, 1.08)
        b.tube([p + j(), p.lerp(q, 0.5) + j(), q + j()], [r, r * 0.98, r * 0.95], 9, "bark", (1, 0.5), cap="wood", rough=0.12)
    for k in range(H):
        z = 0.16 + k * 0.32; e = 2.85
        log(Vector((-e, 2.5, z)), Vector((e, 2.5, z)))                                  # задняя стена
        for x in (-2.5, 2.5):
            if x > 0 and 3 <= k <= 5:                                                  # окно
                log(Vector((x, -e, z + 0.16)), Vector((x, -0.7, z + 0.16))); log(Vector((x, 0.7, z + 0.16)), Vector((x, e, z + 0.16)))
            else:
                log(Vector((x, -e, z + 0.16)), Vector((x, e, z + 0.16)))
        if k < 7:                                                                      # перед с проёмом
            log(Vector((-e, -2.5, z)), Vector((-0.85, -2.5, z))); log(Vector((0.85, -2.5, z)), Vector((e, -2.5, z)))
        else:
            log(Vector((-e, -2.5, z)), Vector((e, -2.5, z)))
    for x in (-0.92, 0.92):
        b.box((0.14, 0.42, 2.3), (x, -2.5, 1.15))
    top, eave, slope = 4.3, 2.72, math.atan2(4.3 - 2.55, 3.1)
    for s in (-1, 1):                                                                  # крыша из досок
        for i in range(21):
            x = -3.05 + i * 0.305
            if b.r.random() < 0.06:
                continue
            rot = Matrix.Rotation(-s * slope, 3, "X")
            b.box((0.29, 3.62 + b.r.uniform(-0.12, 0.12), 0.05), (x, s * 1.6, (top + eave) / 2 - 0.08 + b.r.uniform(-0.015, 0.02)), rot)
        for x in (-2.5, 2.5):                                                          # фронтоны
            for i in range(9):
                y = s * (0.15 + i * 0.29)
                h = (1 - abs(y) / 2.75) * 1.62
                if h > 0.1:
                    b.box((0.06, 0.28, h), (x, y, 2.68 + h / 2))
    for i in range(17):                                                                # пол
        b.box((0.29, 4.9, 0.05), (-2.35 + i * 0.295, 0, 0.03))
    b.box((1.3, 0.6, 0.06), (-1.5, 1.7, 0.78)); 
    for x in (-2.05, -0.95):
        b.box((0.07, 0.5, 0.75), (x, 1.7, 0.4))
    b.save("cabin", 50)


def car():
    b = Build(5)
    # Сечения кузова: (вдоль, полширины, низ, верх)
    st = [(-2.18, 0.62, 0.42, 0.66), (-2.1, 0.78, 0.32, 0.78), (-1.5, 0.86, 0.26, 0.86), (-0.75, 0.88, 0.24, 0.93),
          (0.0, 0.89, 0.24, 0.95), (1.0, 0.88, 0.24, 0.96), (1.6, 0.85, 0.28, 0.95), (2.1, 0.77, 0.36, 0.88), (2.18, 0.64, 0.45, 0.74)]
    def ring(y, w, lo, hi):
        c = 0.09
        return [Vector((x, y, z)) for x, z in ((-w + c, lo), (-w, lo + c), (-w * 1.02, (lo + hi) / 2), (-w + 0.03, hi - c), (-w + c + 0.03, hi),
                (0, hi + 0.035), (w - c - 0.03, hi), (w - 0.03, hi - c), (w * 1.02, (lo + hi) / 2), (w, lo + c), (w - c, lo), (0, lo))]
    rings = [ring(*s) for s in st]
    base = len(b.v)
    for r in rings: b.v += r
    n = 12
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n; q = [base + k * n + i, base + k * n + j, base + (k + 1) * n + j, base + (k + 1) * n + i]
            b.face(q[::-1], [((b.v[t].y) * 0.4, (b.v[t].z + b.v[t].x * 0.6) * 0.4) for t in q[::-1]], "metal")
    for k, flip in ((0, False), (len(rings) - 1, True)):
        q = [base + k * n + i for i in range(n)]; q = q[::-1] if flip else q
        b.face(q, [(b.v[t].x * 0.4, b.v[t].z * 0.4) for t in q], "metal")
    # Салон: крыша, стойки, грязные стёкла
    lo = [(-0.78, 0.76), (0.0, 0.8), (0.75, 0.8), (1.62, 0.74)]; hi = [(-0.12, 0.6), (0.1, 0.62), (0.75, 0.62), (1.12, 0.58)]
    zl, zh = 0.95, 1.4
    for s in (-1, 1):
        for i in range(3):
            a, d = Vector((s * lo[i][1], lo[i][0], zl)), Vector((s * lo[i + 1][1], lo[i + 1][0], zl))
            e, f = Vector((s * hi[i][1], hi[i][0], zh)), Vector((s * hi[i + 1][1], hi[i + 1][0], zh))
            q = [a, d, f, e] if s > 0 else [d, a, e, f]
            b.quad(q, [(0, 0), (0.4, 0), (0.4, 0.3), (0, 0.3)], "glass")
        for i in range(4):
            a, e = Vector((s * lo[i][1], lo[i][0], zl - 0.03)), Vector((s * hi[i][1], hi[i][0], zh + 0.01))
            b.tube([a, e], [0.045, 0.035], 5, "metal", (0.3, 0.5))
        b.tube([Vector((s * h[1], h[0], zh)) for h in hi], [0.04] * 4, 5, "metal", (0.3, 0.5))
    for i, k in ((0, 1), (3, -1)):
        q = [Vector((-lo[i][1], lo[i][0], zl)), Vector((lo[i][1], lo[i][0], zl)), Vector((hi[i][1], hi[i][0], zh)), Vector((-hi[i][1], hi[i][0], zh))]
        b.quad(q if k > 0 else q[::-1], [(0, 0), (0.6, 0), (0.6, 0.3), (0, 0.3)], "glass")
    for i in range(3):
        q = [Vector((-hi[i][1], hi[i][0], zh + 0.02)), Vector((hi[i][1], hi[i][0], zh + 0.02)), Vector((hi[i + 1][1], hi[i + 1][0], zh + 0.02)), Vector((-hi[i + 1][1], hi[i + 1][0], zh + 0.02))]
        b.quad(q, [(p.x * 0.4, p.y * 0.4) for p in q], "metal")
    for x, y, flat in ((-0.8, -1.38, 0), (0.8, -1.38, 0.07), (-0.8, 1.35, 0.09), (0.8, 1.35, 0)):  # колёса, два спущены
        z = 0.31 - flat; o = 0.1 if x > 0 else -0.1
        pts = [Vector((x - o * t, y, z)) for t in (1, 0.8, -0.8, -1)]
        b.tube(pts, [0.24, 0.31, 0.31, 0.24], 16, "rubber", (3, 1), cap="metal")
    for x in (-0.58, 0.58):
        b.tube([Vector((x, -2.1, 0.62)), Vector((x, -2.2, 0.62))], [0.11, 0.1], 12, "glass", cap="glass")
    b.box((1.62, 0.1, 0.14), (0, -2.2, 0.42), None, "metal"); b.box((1.6, 0.1, 0.14), (0, 2.2, 0.48), None, "metal")
    b.save("car", 35)


def tent():
    b = Build(9); L, W, H = 3.0, 1.35, 1.9; nx, ny = 8, 10
    def p(s, i, j):
        t, y = i / nx, -L / 2 + L * j / ny
        sag = 0.1 * math.sin(math.pi * t) + 0.09 * math.sin(math.pi * j / ny) * (1 - t)
        crease = 0.035 * noise.noise(Vector((t * 4, y * 2.2, s)))
        return Vector((s * (W * t ** 0.95 - sag * 0.8 + crease), y, H * (1 - t) - sag * 0.5))
    for s in (-1, 1):
        for i in range(nx):
            for j in range(ny):
                q = [p(s, i, j), p(s, i + 1, j), p(s, i + 1, j + 1), p(s, i, j + 1)]
                q = q if s < 0 else q[::-1]
                b.quad(q, [(v.y * 0.5, v.z * 0.5 + v.x * 0.3) for v in q], "cloth")
    back = [p(-1, nx, ny), p(1, nx, ny), p(1, 0, ny)]
    b.quad(back, [(v.x * 0.5, v.z * 0.5) for v in back], "cloth")
    for s in (-1, 1):                                                                  # откинутые полы входа
        f = [p(s, nx, 0), p(s, nx, 0) + Vector((s * 0.45, -0.55, 0.02)), p(s, 2, 0) + Vector((s * 0.06, -0.05, 0))]
        b.quad(f, [(v.x * 0.5, v.z * 0.5) for v in f], "cloth")
    for y in (-L / 2, L / 2):
        b.tube([Vector((0, y, -0.1)), Vector((0, y, H + 0.12))], [0.03, 0.025], 6, "wood", (0.3, 0.5))
        k = -1 if y < 0 else 1
        b.tube([Vector((0, y, H + 0.05)), Vector((0, y + k * 1.5, 0))], [0.008, 0.008], 3, "cloth")
    b.save("tent", 80)


def fuse():
    b = Build(2)
    b.tube([Vector((0, 0, -0.17)), Vector((0, 0, 0.17))], [0.06, 0.06], 14, "ceramic", (2, 1))
    for s in (-1, 1):
        b.tube([Vector((0, 0, s * 0.15)), Vector((0, 0, s * 0.235)), Vector((0, 0, s * 0.25))], [0.07, 0.07, 0.055], 14, "brass", cap="brass")
        b.box((0.025, 0.1, 0.12), (0, 0, s * 0.3), None, "brass")
    b.save("fuse", 40)


def make_all():
    tree("pine_a", 11, 15.5, 0.30, 6.0); tree("pine_b", 23, 17.0, 0.34, 7.0); tree("pine_c", 35, 13.5, 0.25, 5.0)
    tree("dead", 47, 10.0, 0.27, 0, True)
    sapling("sapling_a", 5, 1.9); sapling("sapling_b", 8, 3.1)
    cards("fern", 4, "fern", 9, 0.72, 0.36, 0.02, 0.62); cards("grass", 6, "grass", 5, 0.46, 0.6, 0.05, 0.16)
    rock("rock_a", 1, (1.1, 0.8, 0.6)); rock("rock_b", 2, (0.8, 1.0, 0.75)); rock("stone", 6, (0.95, 0.6, 2.9))
    cabin(); car(); tent(); fuse()


bpy.ops.wm.read_factory_settings(use_empty=True)
make_all()
