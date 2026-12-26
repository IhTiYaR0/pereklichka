"""Рисует все текстуры леса. Запуск: blender -b -P blender/make_textures.py -- assets/textures"""
import sys, zlib, struct
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
rng = np.random.default_rng(7)


def save(name, img):
    a = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w, c = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, w * c)], 1).tobytes()
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(f"{OUT}/{name}.png", "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, {3: 2, 4: 6}[c], 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))
    print("текстура", name, a.shape)


def c(r, g, b):
    return np.array([r, g, b], float) / 255


def mix(a, b, t):
    return a + (b - a) * (t[..., None] if np.ndim(t) == 2 else t)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(n, beta=2.0, sx=1.0, sy=1.0, low=1.0):
    """Бесшовный шум 0..1: beta больше, пятна крупнее."""
    fx = np.fft.fftfreq(n)[None, :] * n * sx
    fy = np.fft.fftfreq(n)[:, None] * n * sy
    f = np.sqrt(fx ** 2 + fy ** 2)
    amp = np.where(f < low, 0, 1 / np.maximum(f, 1e-6) ** (beta / 2))
    x = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * amp).real
    x = (x - x.mean()) / x.std()
    return 1 / (1 + np.exp(-1.5 * x))


def cells(n, nx, ny, wx=0, wy=0):
    """Бесшовные ячейки: расстояния до двух ближайших центров и номер ячейки."""
    px, py = rng.random((ny, nx)), rng.random((ny, nx))
    ident = rng.random((ny, nx))
    y, x = np.mgrid[0:n, 0:n]
    x, y = x / n * nx + wx, y / n * ny + wy
    ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    f1 = np.full((n, n), 9.0); f2 = f1.copy(); who = np.zeros((n, n))
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            jx, jy = (ix + ox) % nx, (iy + oy) % ny
            d = np.hypot(ix + ox + px[jy, jx] - x, iy + oy + py[jy, jx] - y)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d))
            who = np.where(near, ident[jy, jx], who)
            f1 = np.where(near, d, f1)
    return f1, f2, who


def normal(h, k):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    v = np.dstack([-dx, dy, np.ones_like(h)])
    return v / np.linalg.norm(v, axis=2, keepdims=True) * 0.5 + 0.5


def bark():
    n = 1024
    wx, wy = (noise(n, 2.6) - 0.5) * 1.6, (noise(n, 2.6) - 0.5) * 0.7
    f1, f2, who = cells(n, 13, 4, wx, wy)
    g1, g2, _ = cells(n, 34, 11, wx * 2, wy * 2)
    crack = step(0.0, 0.34, f2 - f1)
    fine = noise(n, 1.5, 1.0, 0.25)
    h = crack * (0.62 + 0.25 * who) + 0.16 * step(0, 0.3, g2 - g1) * crack + 0.3 * (fine - 0.5)
    col = mix(c(30, 24, 20), mix(c(88, 72, 60), c(128, 110, 95), who), crack * (0.55 + 0.45 * fine))
    lichen = step(0.66, 0.84, noise(n, 2.2)) * crack * (0.4 + 0.6 * fine)
    col = mix(col, c(122, 128, 106), lichen * 0.65)
    save("bark", col); save("bark_n", normal(h, 5.5))


def stamp(img, hgt, cx, cy, ang, half_l, half_w, color, z, vein=False):
    n = img.shape[0]
    r = int(max(half_l, half_w)) + 2
    ys, xs = np.arange(int(cy) - r, int(cy) + r + 1), np.arange(int(cx) - r, int(cx) + r + 1)
    dx, dy = np.meshgrid(xs - cx, ys - cy)
    u = (dx * np.cos(ang) + dy * np.sin(ang)) / half_l
    v = (-dx * np.sin(ang) + dy * np.cos(ang)) / half_w
    edge = np.clip(1 - u * u, 0, 1) ** 0.8
    a = np.clip((edge - np.abs(v)) * half_w * 1.2, 0, 1) * (np.abs(u) < 1)
    ix = np.ix_(ys % n, xs % n)
    shade = 0.86 + 0.24 * v * np.sign(np.sin(ang * 3 + 1)) + 0.1 * u
    if vein:
        shade = shade - 0.22 * np.exp(-(v * half_w) ** 2 / 1.2)
    img[ix] = img[ix] * (1 - a[..., None]) + np.clip(color * shade[..., None], 0, 1) * a[..., None]
    hgt[ix] = hgt[ix] * (1 - a) + (z + 0.35 * (1 - v * v) + 0.25 * u) * a


def ground():
    n = 1024
    soil = noise(n, 1.7)
    img = mix(c(34, 27, 21), c(74, 60, 46), soil)
    h = soil * 0.8
    tones = [c(104, 78, 52), c(86, 62, 42), c(122, 97, 66), c(72, 54, 40), c(112, 72, 44), c(94, 84, 62), c(60, 47, 37)]
    for i in range(7600):
        k = i / 7600
        col = tones[rng.integers(len(tones))] * rng.uniform(0.55, 1.05) * (0.62 + 0.42 * k)
        l = rng.uniform(9, 20)
        stamp(img, h, rng.random() * n, rng.random() * n, rng.random() * 6.283, l, l * rng.uniform(0.34, 0.58), col, 0.5 + k, True)
        if i % 2:
            stamp(img, h, rng.random() * n, rng.random() * n, rng.random() * 6.283, rng.uniform(12, 24), 1.3,
                  c(96, 74, 48) * rng.uniform(0.6, 1.15), 0.7 + k)
        if i % 60 == 0:
            stamp(img, h, rng.random() * n, rng.random() * n, rng.random() * 6.283, rng.uniform(40, 90), rng.uniform(2.5, 4.5),
                  c(78, 66, 54) * rng.uniform(0.7, 1.1), 1.6 + k)
    img *= (0.78 + 0.4 * noise(n, 2.4))[..., None]
    save("ground", img); save("ground_n", normal(h, 1.5))


def moss():
    n = 1024
    f1, f2, who = cells(n, 90, 90, noise(n, 2) * 3, noise(n, 2) * 3)
    big = noise(n, 2.3)
    h = (1 - f1) * 0.7 + big * 2.2 + noise(n, 0.7) * 0.4
    col = mix(c(34, 40, 20), mix(c(74, 84, 40), c(104, 104, 54), who), np.clip((1 - f1) * 0.8 + 0.2 * big, 0, 1))
    save("moss", mix(col, c(70, 58, 42), step(0.62, 0.8, noise(n, 1.8)) * 0.6)); save("moss_n", normal(h, 2.0))


def rock():
    n = 512
    f1, f2, _ = cells(n, 5, 5, noise(n, 2.4) * 1.5, noise(n, 2.4) * 1.5)
    a, b = noise(n, 2.0), noise(n, 1.0)
    h = a * 1.6 + b * 0.35 + step(0, 0.08, f2 - f1) * 0.5
    col = mix(c(66, 66, 64), c(132, 130, 122), a * 0.7 + b * 0.3) * (0.75 + 0.25 * step(0, 0.06, f2 - f1))[..., None]
    col = mix(col, c(92, 100, 66), step(0.62, 0.8, noise(n, 2.0)) * 0.7)
    save("rock", col); save("rock_n", normal(h, 3.0))


def wood():
    n = 1024
    y, x = np.mgrid[0:n, 0:n] / n
    board = np.floor(x * 6).astype(int)
    inside = np.abs(x * 6 % 1 - 0.5) * 2
    tone = np.array([0.86, 1.05, 0.93, 1.1, 0.8, 0.98])[board]
    grain = noise(n, 1.6, 1.0, 0.045)
    grain = np.take_along_axis(grain, (np.mgrid[0:n, 0:n][0] + board * 171) % n, 0)
    split = step(0.70, 0.86, noise(n, 1.4, 1.0, 0.03))
    gap = step(0.99, 0.955, inside)
    col = mix(c(66, 56, 47), c(138, 124, 107), grain) * tone[..., None]
    col = mix(col, c(30, 25, 21), np.clip(split * 0.75, 0, 1)) * (0.12 + 0.88 * gap)[..., None]
    col = mix(col, c(72, 82, 58), step(0.66, 0.86, noise(n, 2.2)) * 0.35)
    save("wood", col); save("wood_n", normal(grain * 0.5 + gap * 1.2 - split * 0.5, 3.2))


def metal():
    n = 1024
    a, b = noise(n, 2.2), noise(n, 1.2)
    rust = step(0.5, 0.66, a * 0.75 + b * 0.3)
    drip = step(0.6, 0.85, noise(n, 1.8, 1.0, 0.12)) * 0.5
    paint = mix(c(84, 98, 98), c(112, 122, 116), b)
    col = mix(paint, mix(c(74, 42, 26), c(134, 80, 46), b), np.clip(rust + drip * 0.6, 0, 1))
    save("metal", col); save("metal_n", normal(rust * 0.35 + b * 0.25 * rust, 2.5))


def cloth():
    n = 512
    y, x = np.mgrid[0:n, 0:n]
    weave = 0.5 + 0.5 * np.sin(x * np.pi / 2) * np.sin(y * np.pi / 2)
    dirt = noise(n, 2.3)
    col = mix(c(122, 104, 62), c(86, 84, 58), dirt) * (0.9 + 0.1 * weave)[..., None]
    col = mix(col, c(52, 48, 38), step(0.6, 0.85, noise(n, 2.0)) * 0.6)
    save("cloth", col); save("cloth_n", normal(noise(n, 2.8) * 3 + weave * 0.05, 2.5))


# --- карточки листвы с прозрачностью -------------------------------------

class Card:
    def __init__(self, n, fill):
        self.rgb = np.ones((n, n, 3)) * fill
        self.a = np.zeros((n, n))
        self.n = n

    def line(self, p, q, w0, w1, color):
        n = self.n
        p, q = np.array(p, float) * n, np.array(q, float) * n
        lo = np.floor(np.minimum(p, q) - w0 - 2).astype(int).clip(0, n - 1)
        hi = np.ceil(np.maximum(p, q) + w0 + 2).astype(int).clip(1, n)
        if (hi <= lo).any():
            return
        y, x = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
        d = q - p
        t = (((x - p[0]) * d[0] + (y - p[1]) * d[1]) / max(d @ d, 1e-6)).clip(0, 1)
        dist = np.hypot(x - p[0] - t * d[0], y - p[1] - t * d[1])
        k = (w0 + (w1 - w0) * t - dist + 0.5).clip(0, 1)
        s = np.s_[lo[1]:hi[1], lo[0]:hi[0]]
        self.rgb[s] = self.rgb[s] * (1 - k[..., None]) + color * (0.8 + 0.35 * t)[..., None] * k[..., None]
        self.a[s] = np.maximum(self.a[s], k)

    def save(self, name):
        save(name, np.dstack([self.rgb, self.a])[::-1])      # снизу вверх, как UV


def needles():
    g = Card(512, c(48, 58, 38))
    def twig(p, ang, length, dens):
        d = np.array([np.sin(ang), np.cos(ang)])
        q = p + d * length
        for i in range(int(length * dens)):
            t = i / (length * dens)
            s = p + d * length * t
            for side in (-1, 1):
                a = ang + side * rng.uniform(0.45, 1.0)
                l = rng.uniform(0.028, 0.05) * (1.05 - 0.5 * t)
                col = mix(c(40, 54, 34), c(84, 98, 58), rng.random()) if rng.random() > 0.07 else c(112, 84, 52)
                g.line(s, s + np.array([np.sin(a), np.cos(a)]) * l, 1.25, 0.6, col)
        g.line(p, q, 1.8, 1.0, c(74, 58, 44))
    stem = np.array([0.5, 0.0])
    for i in range(17):
        t = 0.05 + i / 17 * 0.88
        for side in (-1, 1):
            l = (0.44 * (1 - t) ** 0.65 + 0.05) * rng.uniform(0.75, 1.0)
            twig(stem + [0, t + rng.uniform(-0.015, 0.015)], side * rng.uniform(0.8, 1.15), l, 105)
    twig(stem, 0.0, 0.96, 90)
    g.line((0.5, 0), (0.5, 0.95), 4.0, 1.0, c(78, 62, 48))
    g.save("needles")


def fern():
    g = Card(512, c(66, 78, 40))
    for i in range(21):
        t = 0.08 + i / 21 * 0.9
        l = 0.40 * np.sin(np.pi * min(1, t * 0.92 + 0.12)) ** 0.8 * (1.02 - t * 0.7) + 0.02
        for side in (-1, 1):
            ang = side * (1.25 - 0.45 * t)
            d = np.array([np.sin(ang), np.cos(ang)])
            tone = mix(c(64, 80, 36), c(108, 118, 58), rng.random())
            if rng.random() < 0.12:
                tone = c(128, 98, 56)
            for k in range(int(l * 46) + 2):
                u = k / (l * 46 + 2)
                s = np.array([0.5, t]) + d * l * u
                for sd in (-1, 1):
                    b = ang + sd * 1.05
                    g.line(s, s + np.array([np.sin(b), np.cos(b)]) * 0.021 * (1.05 - u), 2.2, 0.6, tone)
            g.line((0.5, t), np.array([0.5, t]) + d * l, 1.4, 0.7, tone * 0.8)
    g.line((0.5, 0), (0.5, 0.97), 3.0, 1.0, c(92, 80, 44))
    g.save("fern")


def grass():
    g = Card(512, c(92, 86, 54))
    for i in range(46):
        x = rng.normal(0.5, 0.06); lean = (x - 0.5) * 2.6 + rng.normal(0, 0.2)
        top = rng.uniform(0.4, 0.97)
        tone = [c(112, 104, 64), c(86, 90, 48), c(132, 118, 78), c(72, 78, 40)][rng.integers(4)] * rng.uniform(0.7, 1.05)
        p = np.array([x, 0.0])
        for k in range(1, 9):
            t = k / 8
            q = np.array([x + lean * t * t, top * (t - 0.12 * abs(lean) * t * t)])
            g.line(p, q, 2.7 * (1.08 - t) + 0.5, 2.7 * (1.0 - t) + 0.4, tone * (0.55 + 0.5 * t))
            p = q
    g.save("grass")


def brick():
    n = 1024
    y, x = np.mgrid[0:n, 0:n] / n
    wob = (noise(n, 2.4) - 0.5) * 0.06
    rows, cols = 14, 5
    r = np.floor(y * rows + wob).astype(int)
    u = (x * cols + 0.5 * (r % 2) + wob) % cols
    fx, fy = np.abs(u % 1 - 0.5) * 2, np.abs((y * rows + wob) % 1 - 0.5) * 2
    tone = rng.random((rows + 2, cols + 1))[r % rows, np.floor(u).astype(int)]
    b = noise(n, 1.4)
    gap = step(0.985, 0.93, fx) * step(0.95, 0.80, fy)
    chip = step(0.72, 0.86, noise(n, 1.7))
    col = mix(c(92, 58, 48), c(138, 86, 66), tone) * (0.72 + 0.5 * b)[..., None]
    col = mix(c(96, 92, 84) * (0.7 + 0.5 * b)[..., None], col, gap)
    col = mix(col, c(58, 50, 46), chip * 0.6 + step(0.6, 0.9, noise(n, 2.4, 1.0, 0.3)) * 0.35)
    col = mix(col, c(82, 92, 62), step(0.7, 0.88, noise(n, 2.1)) * 0.45)
    save("brick", col); save("brick_n", normal(gap * 1.1 + b * 0.5 - chip * 0.5, 3.0))


def plaster():
    """Доски под облезлой светлой краской."""
    n = 1024
    y, x = np.mgrid[0:n, 0:n] / n
    inside = np.abs(y * 9 % 1 - 0.5) * 2
    gap = step(0.99, 0.93, inside)
    grain = noise(n, 1.6, 0.05, 1.0)
    peel = step(0.50, 0.56, noise(n, 1.9) * 0.75 + noise(n, 1.1, 0.4, 1.0) * 0.3)
    bare = mix(c(62, 54, 46), c(118, 104, 88), grain)
    paint = mix(c(112, 124, 114), c(150, 158, 144), noise(n, 1.8)) * (0.9 + 0.15 * grain)[..., None]
    col = mix(paint, bare, peel)
    col = mix(col, c(58, 54, 44), step(0.6, 0.9, noise(n, 2.2, 1.0, 0.18)) * 0.55)
    col = col * (0.2 + 0.8 * gap)[..., None]
    save("plaster", col); save("plaster_n", normal((1 - peel) * 0.5 + grain * 0.35 + gap * 1.2, 3.0))


def felt():
    """Рубероид на крыше: полосы, мох, хвоя."""
    n = 1024
    y, x = np.mgrid[0:n, 0:n] / n
    seam = step(0.0, 0.02, np.abs(x * 4 % 1 - 0.5))
    a, b = noise(n, 2.1), noise(n, 0.8)
    col = mix(c(42, 42, 43), c(78, 77, 74), a * 0.6 + b * 0.4)
    m = step(0.58, 0.74, noise(n, 2.1) * 0.8 + b * 0.25)
    col = mix(col, mix(c(48, 58, 32), c(88, 94, 52), b), m * 0.85) * (0.45 + 0.55 * seam)[..., None]
    save("felt", col); save("felt_n", normal(a * 0.8 + b * 0.5 + m * 0.7 + seam * 0.6, 2.6))


def dirt():
    """Утоптанная тропа: глина, мелкие камни, редкие листья."""
    n = 1024
    a, b = noise(n, 2.2), noise(n, 1.2)
    f1, f2, who = cells(n, 46, 46, noise(n, 2) * 2, noise(n, 2) * 2)
    peb = step(0.34, 0.2, f1) * step(0.62, 0.7, who)
    col = mix(c(58, 49, 40), c(104, 90, 74), a * 0.6 + b * 0.4)
    col = mix(col, mix(c(84, 82, 78), c(128, 124, 116), b), peb)
    h = a * 1.6 + b * 0.5 + peb * 0.8
    for i in range(260):
        l = rng.uniform(9, 17)
        stamp(col, h, rng.random() * n, rng.random() * n, rng.random() * 6.283, l, l * 0.45, c(92, 70, 46) * rng.uniform(0.5, 1.0), 1.4, True)
    save("dirt", col); save("dirt_n", normal(h, 2.2))


jobs = {f.__name__: f for f in (bark, ground, moss, rock, wood, metal, cloth, needles, fern, grass, brick, plaster, felt, dirt)}
for name in sys.argv[sys.argv.index("--") + 2:] or jobs:
    jobs[name]()
