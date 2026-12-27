"""Поверхности станции: 2048 точек, цвет + рельеф + (шероховатость, металл, впадины).
blender -b -P blender/make_surfaces.py -- <папка png> [имена]"""
import sys, zlib, struct
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
N = 2048
rng = np.random.default_rng(5)
Y, X = np.mgrid[0:N, 0:N] / N


def png(name, img):
    a = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8); h, w, c = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, w * c)], 1).tobytes()
    ch = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(f"{OUT}/{name}.png", "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 1)) + ch(b"IEND", b""))


def rgb(r, g, b): return np.array([r, g, b], float) / 255
def mix(a, b, t): return a + (b - a) * (t[..., None] if np.ndim(t) == 2 else t)
def st(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


FX, FY = np.fft.rfftfreq(N)[None, :] * N, np.fft.fftfreq(N)[:, None] * N


def noise(beta=2.0, sx=1.0, sy=1.0, low=1.0, high=1e9):
    f = np.sqrt((FX * sx) ** 2 + (FY * sy) ** 2)
    a = np.where((f < low) | (f > high), 0, 1 / np.maximum(f, 1e-6) ** (beta / 2))
    x = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((N, N))) * a, s=(N, N)); x = (x - x.mean()) / x.std()
    return 1 / (1 + np.exp(-1.5 * x))


def blur(h, r):
    f2 = FX ** 2 + FY ** 2
    return np.fft.irfft2(np.fft.rfft2(h) * np.exp(-f2 * (np.pi * r / N) ** 2 * 2), s=(N, N))


def cells(nx, ny, wx=0, wy=0):
    px, py, ident = rng.random((ny, nx)), rng.random((ny, nx)), rng.random((ny, nx))
    x, y = X * nx + wx, Y * ny + wy; ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    f1 = np.full((N, N), 9.0); f2 = f1.copy(); who = np.zeros((N, N))
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            jx, jy = (ix + ox) % nx, (iy + oy) % ny; d = np.hypot(ix + ox + px[jy, jx] - x, iy + oy + py[jy, jx] - y); n = d < f1
            f2 = np.where(n, f1, np.minimum(f2, d)); who = np.where(n, ident[jy, jx], who); f1 = np.where(n, d, f1)
    return f1, f2, who


def drips(src, reach=0.35, sharp=1.0):
    """Потёки вниз от мест src: ржавая вода, сажа."""
    k = np.exp(-np.arange(N) / (N * reach)); out = np.fft.irfft(np.fft.rfft(src, axis=0) * np.fft.rfft(k / k.sum())[:, None], N, axis=0)
    lane = noise(1.2, 0.02, 1.0) ** 2
    return np.clip(out * reach * 26 * (0.25 + 1.5 * lane) * sharp, 0, 1)


def save(name, col, h, rough, metal=0.0, bump=6.0):
    ao = np.clip(1 + (h - blur(h, 14)) * 1.6, 0.35, 1)
    dx, dy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * bump, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * bump
    v = np.dstack([-dx, dy, np.ones((N, N))]); v /= np.linalg.norm(v, axis=2, keepdims=True)
    png(name, col * (0.55 + 0.45 * ao)[..., None]); png(name + "_n", v * .5 + .5)
    png(name + "_r", np.dstack([np.broadcast_to(rough, (N, N)), np.broadcast_to(metal, (N, N)), ao])); print("поверхность", name)


def rust_color(a, b): return mix(mix(rgb(46, 24, 16), rgb(104, 56, 32), a), rgb(146, 90, 52), st(.62, .9, b) * .7)


def panel():
    """Крашеные стальные листы: швы, заклёпки, сколы, ржавчина течёт из-под заклёпок."""
    cx, cy = X * 4 % 1, Y * 2 % 1; ex, ey = np.minimum(cx, 1 - cx) * N / 4, np.minimum(cy, 1 - cy) * N / 2
    seam = np.minimum(ex, ey); gap = st(1.5, 5, seam); lip = st(26, 20, seam) * st(4, 9, seam)
    riv = np.zeros((N, N)); step = 64
    for off in (15,):
        gx, gy = (X * N) % 512, (Y * N) % 1024
        for a, b in ((np.minimum(np.abs(gx - off), np.abs(gx - 512 + off)), (Y * N + 32) % step - 32), (np.minimum(np.abs(gy - off), np.abs(gy - 1024 + off)), (X * N + 32) % step - 32)):
            riv = np.maximum(riv, np.clip(1 - (a ** 2 + b ** 2) / 34, 0, 1) ** .5)
    n1, n2, n3 = noise(2.0), noise(1.1), noise(2.8); edge = st(40, 0, seam)
    chip = st(.60, .66, n1 * .52 + n2 * .22 + edge * .22 + st(.6, .9, n3) * .16)
    core = st(.70, .8, n1 * .5 + n2 * .3 + edge * .26 + st(.6, .9, n3) * .1)
    bleed = np.clip(drips(st(.2, 1, riv) * (noise(1.6) > .5) + core * .10 + (1 - gap) * .25, .22), 0, 1)
    sheet = rng.random((2, 4))[(Y * 2).astype(int) % 2, (X * 4).astype(int) % 4]
    paint = mix(rgb(104, 118, 112), rgb(134, 144, 132), sheet * .6 + n3 * .4) * (.86 + .2 * n2)[..., None]
    scr = st(.80, .9, noise(1.0, .07, 1)) * .25; paint = mix(paint, rgb(150, 156, 148), scr)
    prim = rgb(116, 60, 46); halo = st(.52, .62, n1 * .52 + n2 * .22 + edge * .22 + st(.6, .9, n3) * .16)
    col = mix(paint, rgb(110, 78, 56) * 1.0, np.clip(bleed * .85, 0, 1)); col = mix(col, prim, (halo - chip).clip(0, 1) * .55)
    col = mix(col, rust_color(n2, noise(1.3)), chip); col = mix(col, rgb(26, 17, 13), core * .55)
    grime = drips(noise(2.4) ** 3 * .3, .5) * .5; col = mix(col, rgb(38, 36, 30), grime)
    col = col * (.18 + .82 * gap)[..., None]
    h = gap * .9 + lip * .16 + riv * .9 - chip * .22 - core * .2 + n2 * .06 * chip + (n3 - .5) * .22
    save("panel", col, h, .52 + .4 * np.maximum(chip, bleed * .7) + .06 * n2, chip * .15, 5)


def corrugated():
    """Профлист с ржавыми подтёками."""
    w = np.sin(X * 2 * np.pi * 26); n1, n2, n3 = noise(2.2), noise(1.2), noise(2.6, .35, 1)
    lap = st(0, .004, np.abs(Y - .5)) ; r = st(.50, .66, n1 * .45 + n2 * .22 + n3 * .3 + (1 - lap) * .3 - w * .03); deep = st(.66, .8, n1 * .5 + n2 * .3 + n3 * .22)
    zinc = mix(rgb(96, 102, 102), rgb(136, 142, 140), noise(1.7) * .7 + .15 * w) ; run = drips(deep * .25, .3)
    col = mix(zinc, rust_color(n2, n1), np.clip(r + run * .6, 0, 1)); col = mix(col, rgb(34, 20, 14), deep * .6) * (.80 + .2 * (w * .5 + .5))[..., None]
    save("corrugated", col, w * 3.4 + lap * .7 - r * .15 * n2 - deep * .2, .5 + .42 * np.clip(r + run * .5, 0, 1), .55 * (1 - np.clip(r, 0, 1)), 3)


def concrete():
    """Монолит: швы опалубки, отверстия стяжек, трещины, мокрые потёки."""
    n1, n2, n3, n4 = noise(2.0), noise(1.0), noise(2.9), noise(.6)
    cx, cy = X * 2 % 1, Y * 2 % 1; d = np.minimum(np.minimum(cx, 1 - cx), np.minimum(cy, 1 - cy)) * N / 2; seam = st(1, 7, d)
    hole = np.ones((N, N))
    for a in (.2, .8):
        for b in (.22, .78): hole = np.minimum(hole, st(11, 17, np.hypot(cx - a, cy - b) * N / 2))
    f1, f2, _ = cells(5, 5, (n3 - .5) * 1.8 + (n1 - .5) * .5, (noise(2.7) - .5) * 1.8 + (noise(1.9) - .5) * .5)
    crack = st(.012, .0, f2 - f1) * st(.45, .6, noise(2.5)); fine = cells(17, 17, (n1 - .5) * 2.2, (noise(2.0) - .5) * 2.2); web = st(.02, 0, fine[1] - fine[0]) * st(.66, .76, n3)
    pits = st(.80, .9, noise(.9, low=60)); spall = st(.70, .75, n1 * .55 + n3 * .45)
    wet = drips((1 - hole) * .7 + (1 - seam) * .12 + crack * .5 + st(.7, .9, n3) * .06, .45)
    col = mix(rgb(98, 97, 92), rgb(146, 143, 134), n1 * .55 + n4 * .22 + n3 * .23); f = cells(130, 130); agg = mix(rgb(84, 78, 70), rgb(150, 140, 126), f[2])
    col = mix(col, agg * (.6 + .5 * st(.7, .2, f[0]))[..., None], spall); col = mix(col, rgb(44, 43, 38), np.clip(wet * .75, 0, .8)); col = mix(col, rgb(108, 74, 48), drips((1 - hole) * .6, .2) * .55)
    col = mix(col, rgb(58, 66, 42), st(.62, .85, noise(2.2)) * .35); col = mix(col, rgb(20, 19, 17), np.clip(crack + web * .7 + (1 - hole) * .85 + (1 - seam) * .5, 0, 1) * .85) * (1 - pits * .28)[..., None]
    save("concrete", col, seam * .5 + hole * 2.0 - crack * 1.0 - web * .4 - pits * .3 - spall * (.55 - .5 * st(.7, .2, f[0])) + n4 * .1 + n3 * .3, .92 - wet * .4, 0, 5)


def masonry():
    """Старый кирпич: каждый свой, выбитый раствор, остатки штукатурки, копоть."""
    n1, n2, n3 = noise(2.0), noise(1.0), noise(2.7); wx, wy = (n1 - .5) * .035, (noise(2.0) - .5) * .05
    rows, cols = 26, 8; y = Y * rows + wy * 3; r = np.floor(y).astype(int); x = (X * cols + .5 * (r % 2) + wx * 2) % cols; c = np.floor(x).astype(int)
    rnd = [rng.random((rows + 1, cols + 1))[r % rows, c % cols] for _ in range(4)]
    dx, dy = np.minimum(x % 1, 1 - x % 1) * N / cols, np.minimum(y % 1, 1 - y % 1) * N / rows
    d = np.minimum(dx, dy) - 5 - (n2 - .5) * 7; face = st(0, 7, d); chip = st(.72, .8, n1 * .4 + n2 * .35 + rnd[3] * .25)
    tone = mix(mix(rgb(96, 46, 34), rgb(150, 78, 54), rnd[0]), rgb(74, 50, 44), st(.75, .95, rnd[1])); tone = mix(tone, rgb(168, 112, 80), st(.85, 1, rnd[2]) * .6) * (.66 + .55 * n2 + .12 * n1)[..., None]
    mort = mix(rgb(88, 82, 74), rgb(138, 131, 119), n2); col = mix(mort, tone, face); col = mix(col, rgb(166, 96, 68) * 1.0, chip * face * .6)
    edge = n3 * .6 + n1 * .4; pl = st(.585, .60, edge); plc = mix(rgb(128, 126, 114), rgb(168, 163, 148), n1 * .6 + n2 * .4); rim = st(.55, .585, edge) - pl
    col = mix(col * (1 - rim * .35)[..., None], plc, pl); soot = drips(noise(2.3) ** 3 * .35, .5); col = mix(col, rgb(34, 31, 28), soot * .7); col = mix(col, rgb(196, 192, 180), st(.74, .9, noise(1.8)) * face * (1 - pl) * .35)
    save("masonry", col, (face * (.75 + rnd[1] * .3) - chip * face * .35 + n2 * .14) * (1 - pl) + pl * (1.75 + n1 * .12) , .93, 0, 5)


def tiles():
    """Кафель столовой и душевой: битый, с грязными швами."""
    k = 14; n1, n2, n3 = noise(2.0), noise(1.0), noise(2.6); gx, gy = X * k, Y * k; c = (np.floor(gx).astype(int), np.floor(gy).astype(int)); rnd = [rng.random((k, k))[c[1] % k, c[0] % k] for _ in range(4)]
    d = np.minimum(np.minimum(gx % 1, 1 - gx % 1), np.minimum(gy % 1, 1 - gy % 1)) * N / k; face = st(3, 8, d); gone = (rnd[0] > .93) * 1.0
    f1, f2, _ = cells(23, 23); crack = st(.035, .0, f2 - f1) * (rnd[1] > .80); chip = st(16, 4, d + (n2 - .5) * 22) * (rnd[2] > .72)
    col = mix(rgb(150, 160, 150), rgb(188, 194, 182), rnd[3] * .5 + n1 * .5); col = mix(col, rgb(120, 108, 82), st(.55, .85, n3) * .5); grout = mix(rgb(48, 44, 38), rgb(86, 80, 70), n2)
    bare = mix(rgb(92, 86, 78), rgb(126, 119, 108), n2); col = mix(grout, col, face * (1 - chip * .8)); col = mix(col, bare, gone); col = mix(col, rgb(26, 24, 21), crack * .85); col = mix(col, rgb(52, 47, 38), drips(noise(2.4) ** 3 * .3, .5) * .7)
    save("tiles", col, face * (1 - gone) * 1.1 - crack * .5 - chip * .7 + (rnd[0] - .5) * .12 * face + gone * n2 * .3, .22 + .6 * np.clip(st(.5, .8, n3) * .6 + gone + (1 - face), 0, 1), 0, 4)


def rubber():
    """Рифлёный железный пол, стёртый посередине."""
    k = 36; a = (X + Y) * k, (X - Y) * k; u, v = a[0] % 1 - .5, a[1] % 1 - .5; alt = (np.floor(a[0]) + np.floor(a[1])).astype(int) % 2
    p, q = np.where(alt, u, v), np.where(alt, v, u); bar = st(1, .72, np.hypot(p / .42, q / .11)); n1, n2, n3 = noise(2.1), noise(1.1), noise(2.7)
    rust = st(.52, .68, n1 * .5 + n2 * .3 + n3 * .2); worn = st(.5, .8, n3); base = mix(rgb(52, 52, 50), rgb(86, 86, 82), n2 * .5 + worn * .5)
    col = mix(base, rust_color(n2, n1), rust * .85); col = mix(col, rgb(150, 150, 144), bar * worn * .55 * (1 - rust)); col = mix(col, rgb(24, 21, 18), st(.6, .85, noise(2.0)) * .6)
    cx, cy = X * 2 % 1, Y * 2 % 1; s = np.minimum(np.minimum(cx, 1 - cx), np.minimum(cy, 1 - cy)) * N / 2; seam = st(1, 6, s); col *= (.3 + .7 * seam)[..., None]
    save("treadplate", col, bar * .9 + seam * .8 - rust * .12 * n2, .42 + .45 * rust, .6 * (1 - rust), 4)


def boards():
    """Старые доски: волокно, сучки, гвозди, щели."""
    k = 9; b = np.floor(X * k).astype(int); u = X * k % 1; n2 = noise(1.0); wob = noise(2.4, .12, 1); shift = rng.integers(0, N, k)[b]
    g = noise(1.5, .03, 1.0); g = np.take_along_axis(g, ((Y * N).astype(int) + shift) % N, 0); ring_ = .5 + .5 * np.sin((u * 5 + wob * 5 + rng.random(k)[b] * 7) * 6.28)
    joint = rng.random(k)[b]; dy = np.abs(((Y - joint + .5) % 1) - .5) * N; gap = st(1, 7, np.minimum(u, 1 - u) * N / k) * st(1, 5, dy)
    nail = np.zeros((N, N))
    for off in (16, -16):
        for s in (.25, .75): nail = np.maximum(nail, st(6, 4, np.hypot((u - s) * N / k, ((Y - joint + .5) % 1 - .5) * N - off)))
    f1, _, kn = cells(9, 5); knot = st(.13, .05, f1) * (kn > .6); split = st(.80, .9, noise(1.2, .02, 1)); tone = rng.uniform(.72, 1.12, k)[b]
    col = mix(rgb(70, 54, 40), rgb(134, 110, 84), g * .6 + ring_ * .3 + n2 * .1) * tone[..., None]; col = mix(col, rgb(120, 116, 106), st(.45, .8, noise(2.3)) * .5); col = mix(col, rgb(34, 23, 16), np.clip(knot + split * .7, 0, 1) * .8)
    col = mix(col, rgb(70, 46, 32), drips(nail * .7, .06) * .8); col = mix(col, rgb(44, 42, 40), nail) * (.10 + .9 * gap)[..., None]; col = mix(col, rgb(36, 32, 26), st(.62, .85, noise(2.1)) * .5)
    save("boards", col, gap * 1.4 + g * .35 + ring_ * .06 - split * .5 - knot * .15 + nail * .2, .88 - .1 * n2, 0, 4)


def metal():
    """Толстая рыжая ржавчина с остатками краски: трубы, баки, балки."""
    n1, n2, n3, n4 = noise(2.0), noise(1.1), noise(2.7), noise(.7); fl = st(.52, .60, n1 * .6 + n2 * .4); f1, f2, w = cells(38, 38, n1 * 3, n2 * 3)
    col = mix(rust_color(n2 * .7 + n1 * .3, n1), rgb(58, 34, 24), st(.6, .85, n3)); col = mix(col, rgb(150, 86, 44), st(.72, .86, n4) * .4); left = st(.62, .66, n3 * .7 + n2 * .3); col = mix(col, mix(rgb(92, 100, 96), rgb(118, 124, 116), n1), left)
    col = mix(col, rgb(28, 18, 13), st(.05, 0, f2 - f1) * fl * .5); save("rustmetal", col, fl * .45 + w * fl * .2 + n4 * .14 + left * .5, .86 - left * .3, .1, 5)


def sticks(count, length, width, bend=.25):
    """Веточки и хвоя, каждая отдельно: (насколько выпуклая, оттенок)."""
    top, tone = np.zeros((N, N)), np.zeros((N, N))
    for _ in range(count):
        L, w, a, k = rng.uniform(.5, 1) * length, rng.uniform(.6, 1.2) * width, rng.uniform(0, 6.28), rng.uniform(-bend, bend); r = int(L / 2 + w + 3); cx, cy = rng.integers(0, N, 2)
        v, u = np.mgrid[-r:r + 1, -r:r + 1]; p, q = u * np.cos(a) + v * np.sin(a), -u * np.sin(a) + v * np.cos(a); q = q - k * (p / L) ** 2 * L
        shape = np.sqrt(np.clip(1 - (q / w) ** 2, 0, 1)) * (np.abs(p) < L / 2); iy, ix = (v + cy) % N, (u + cx) % N; new = shape > top[iy, ix]
        top[iy, ix] = np.where(new, shape, top[iy, ix]); tone[iy, ix] = np.where(new, rng.random(), tone[iy, ix])
    return top, tone


def stones(n, chance, size, warp):
    """Камешки с выпуклым верхом: (высота, свой оттенок)."""
    f1, f2, w = cells(n, n, *warp); r = size * (.55 + .45 * (w * 7.3 % 1)); on = w > 1 - chance
    return np.sqrt(np.clip(1 - (f1 / r) ** 2, 0, 1)) * on, w * 31.7 % 1


def mud():
    """Раскисшая земля двора: комья, камни трёх размеров, щебень пятнами, хвоя и веточки. Высота лежит в зелёном канале _r."""
    n1, n2, n3, n4, n5 = noise(2.4), noise(1.7), noise(2.9), noise(1.2), noise(2.6, low=9)
    soft = lambda r: blur(noise(2.4, low=16), r) - .5; g1 = blur(n1, 9)
    f1, f2, w = cells(46, 46, soft(7) * 1.8, soft(7) * 1.8); clod = blur(st(.0, .42, f2 - f1) * (.35 + .65 * w), 3)
    patch = st(.45, .68, n3 * .7 + n5 * .3); wob = (soft(6) * .6, soft(6) * .6)
    s1, t1 = stones(22, .20, .44, (soft(9) * .4, soft(9) * .4)); s2, t2 = stones(64, .26, .47, wob); s3, t3 = stones(170, .5, .5, (soft(4) * .8, soft(4) * .8)); s3 = s3 * st(.15, .6, patch); s2 = s2 * st(-.2, .5, patch)
    twig, tt = sticks(26, 300, 5.5, .3); pine, tp = sticks(1500, 74, 1.7, .12)
    low = st(.55, .25, n1 * .65 + n5 * .35)
    h = g1 * .50 + n5 * .20 + clod * .13 * (1 - low * .7) + blur(noise(1.3, low=40), 2.5) * .02; base = h
    grey = lambda t: mix(mix(rgb(78, 74, 68), rgb(136, 130, 120), t), rgb(118, 92, 70), st(.7, .9, t * 5.3 % 1) * .7)
    col = mix(rgb(44, 35, 26), rgb(92, 75, 56), n2 * .45 + clod * .35 + n5 * .2) * (.82 + .36 * n4)[..., None]; col = mix(col, rgb(26, 21, 17), low * .65)
    for s_, t_, up in ((s3, t3, .030), (s2, t2, .075), (s1, t1, .15)):
        m = st(.12, .42, s_); col = mix(col, grey(t_) * (.70 + .5 * n4)[..., None], m * .93); col = mix(col, rgb(44, 36, 28), m * st(.62, .80, n2) * .6); col = col * (1 - .5 * st(.0, .12, s_) * (1 - m))[..., None]; h = np.maximum(h, base + s_ * up)
    m = st(.1, .5, pine) * (1 - low * .6); col = mix(col, mix(rgb(84, 56, 32), rgb(138, 104, 62), tp), m * .85); h = h + m * .010
    m = st(.1, .4, twig); col = mix(col, mix(rgb(52, 42, 33), rgb(104, 90, 74), tt) * (.6 + .6 * n4)[..., None], m); h = np.maximum(h, h * (1 - m) + m * (base + .035 + twig * .045))
    lo, hi = np.percentile(h, .5), np.percentile(h, 99.7); flat = np.clip((h - lo) / (hi - lo), 0, 1)
    save("mud", col, h * 6.0, .93 - low * .45 - st(.2, .5, np.maximum(s1, s2)) * .22, flat, 5)


def cliff():
    """Скала на склонах."""
    n1, n2, n3 = noise(2.0), noise(1.2), noise(2.6, .5, 1); f = cells(7, 11, (n1 - .5) * 2, (n3 - .5) * 2.4); g = cells(26, 34, (n1 - .5) * 3, (n2 - .5) * 2)
    lay = .5 + .5 * np.sin((Y * 22 + n3 * 5) * 6.28); crack = st(.05, 0, f[1] - f[0]); small = st(.05, 0, g[1] - g[0])
    col = mix(rgb(66, 66, 64), rgb(126, 123, 115), n1 * .4 + f[2] * .35 + n2 * .25) * (.8 + .25 * lay)[..., None]; col = mix(col, rgb(62, 72, 40), st(.56, .78, noise(2.2)) * .7); col = mix(col, rgb(20, 20, 19), np.clip(crack + small * .4, 0, 1) * .8)
    save("cliff", col, f[2] * 1.2 + lay * .4 + n2 * .5 - crack * 1.0 - small * .4, .92, 0, 5)


jobs = {f.__name__: f for f in (panel, corrugated, concrete, masonry, tiles, rubber, boards, metal, mud, cliff)}
for name in sys.argv[sys.argv.index("--") + 2:] or jobs:
    jobs[name]()
