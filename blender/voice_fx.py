"""Обработка голосов главы: рация, плёнка, дверь, шёпот, чудовище. python voice_fx.py папка_нарезки assets/story"""
import sys, os, wave
import numpy as np
src, out = sys.argv[1:3]; R = 22050; rng = np.random.default_rng(11)


def load(p):
    w = wave.open(p); x = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(float) / 32768; n = len(x); f = np.fft.rfft(x); q = np.fft.rfftfreq(n, 1 / w.getframerate())
    f[q > 10500] = 0; x = np.fft.irfft(f, n); m = int(n * R / w.getframerate()); return np.interp(np.arange(m) * w.getframerate() / R, np.arange(n), x)


def eq(x, lo, hi, soft=1.4):
    f = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / R) + 1e-9; return np.fft.irfft(f / (1 + (lo / q) ** (2 * soft)) / (1 + (q / hi) ** (2 * soft)), len(x))


def noise(n, lo, hi): x = eq(rng.standard_normal(n), lo, hi); return x / x.std()


def env(x, ms=25): k = int(R * ms / 1000); return np.sqrt(np.convolve(x * x, np.ones(k) / k, "same") + 1e-9)


def squash(x, thr=.10, ratio=3.5): e = env(x); return x * np.where(e > thr, (e / thr) ** (1 / ratio - 1), 1)


def pad(x, a, b): return np.r_[np.zeros(int(R * a)), x, np.zeros(int(R * b))]


def room(x, sec, wet, dark):
    n = int(R * sec); ir = eq(rng.standard_normal(n), 90, dark) * np.exp(-np.arange(n) / R * 6.5 / sec); m = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m); return np.r_[x, np.zeros(n)] + y / (np.abs(y).max() + 1e-9) * np.abs(x).max() * wet


def warp(x, wow, fl):
    t = np.arange(len(x)) / R; d = wow * np.sin(2 * np.pi * .55 * t + 1) + wow * .5 * np.sin(2 * np.pi * 1.3 * t) + fl * np.sin(2 * np.pi * 8.3 * t); return np.interp(np.arange(len(x)) + d * R, np.arange(len(x)), x)


def level(x, rms=.115, peak=.92):
    e = env(x); v = x[e > e.max() * .15]; x = x * rms / (v.std() + 1e-9); return np.tanh(x / peak) * peak


def crackle(n, rate, power):
    y = np.zeros(n)
    for i in rng.integers(0, n - 300, int(n / R * rate)): k = rng.integers(20, 200); y[i:i + k] += rng.standard_normal(k) * np.exp(-np.arange(k) / k * 5) * rng.uniform(.2, 1) * power
    return y


def radio(x):
    x = pad(x, .16, .22); n = len(x); x = squash(level(eq(x, 380, 3000), .16), .09, 5); x = np.tanh(x * 2.1) / 1.9; t = np.arange(n) / R
    hiss = noise(n, 500, 4200) * .0105 * (1 + .5 * np.interp(t, np.arange(0, n / R + 1, .3), rng.uniform(-1, 1, len(np.arange(0, n / R + 1, .3))))); drop = np.interp(t, np.arange(0, n / R + 1, .11), 1 - .45 * (rng.random(len(np.arange(0, n / R + 1, .11))) > .93))
    y = x * drop + hiss + eq(crackle(n, 5, .06), 700, 5000) + .004 * np.sin(2 * np.pi * 100 * t); k = int(R * .05)
    for a in (0, n - k - int(R * .02)): y[a:a + k] += noise(k, 700, 5000) * .075 * np.exp(-np.arange(k) / k * 3)                  # щелчок тангенты
    return y


def tape(x):
    x = pad(x, .3, .5); n = len(x); t = np.arange(n) / R; x = warp(squash(level(eq(x, 170, 3900), .13), .10, 3), .0022, .00022); x = np.tanh(x * 1.6) / 1.5
    return x + noise(n, 900, 7000) * .0085 + noise(n, 60, 300) * .006 + .006 * np.sin(2 * np.pi * 50 * t) + .003 * np.sin(2 * np.pi * 150 * t) + eq(crackle(n, 3, .05), 300, 6000)


def near(x): x = squash(level(eq(x, 95, 8500), .125), .12, 2.5); y = room(pad(x, .02, .05), .45, .16, 3200); return y + noise(len(y), 200, 5000) * .0022


def door(x): x = room(pad(level(eq(x, 130, 1050, 2.0), .15), .05, .1), .7, .30, 1100); return x + noise(len(x), 80, 900) * .003


def ghost(x): x = level(eq(x, 260, 9000), .10); y = room(pad(x, .15, .1), 1.5, .55, 5200); return y + noise(len(y), 900, 6000) * .0025 * np.minimum(1, env(y, 120) * 9)


def beast(x):
    x = np.interp(np.arange(0, len(x), .80), np.arange(len(x)), x); t = np.arange(len(x)) / R; low = np.interp(np.arange(0, len(x), .5), np.arange(len(x)), x)[:len(x)]; low = np.r_[low, np.zeros(len(x) - len(low))]
    y = np.tanh((level(x, .16) + .5 * level(low, .14) * (.6 + .4 * np.sin(2 * np.pi * 31 * t))) * 2.4) / 2; return room(pad(eq(y, 60, 3600), .05, .1), 1.6, .45, 2200)


WHAT = {"vera": radio, "t": tape, "w": ghost}
for folder in ("vera", "grisha", "t", "w"):
    for f in sorted(os.listdir(os.path.join(src, folder))):
        n = f[:-4]; fx = beast if n.startswith("e_") else door if n in ("g_knock", "g_ask", "g_left") else near if folder == "grisha" else WHAT[folder]
        y = fx(load(os.path.join(src, folder, f))); y = y / max(1, np.abs(y).max() / .95); w = wave.open(os.path.join(out, f), "w"); w.setparams((1, 2, R, 0, "NONE", "")); w.writeframes((y * 32767).astype(np.int16).tobytes()); w.close()
        print(f"{n:9}{fx.__name__:6} {len(y) / R:5.2f} с  громкость {20 * np.log10(y.std()):5.1f} дБ")
