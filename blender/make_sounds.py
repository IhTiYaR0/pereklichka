"""Собирает звуки игры. Запуск: blender -b -P blender/make_sounds.py -- assets/sound"""
import sys, wave
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
R = 22050
rng = np.random.default_rng(3)


def save(name, x, peak=0.8):
    x = np.asarray(x, float)
    x = x / max(1e-6, np.abs(x).max()) * peak
    with wave.open(f"{OUT}/{name}.wav", "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(R)
        f.writeframes((x * 32767).astype("<i2").tobytes())
    print("звук", name, round(len(x) / R, 2), "с")


def band(n, lo, hi, slope=0.0):
    """Шум в полосе частот. Бесшовный: конец сходится с началом."""
    f = np.fft.rfftfreq(n, 1 / R)
    a = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4) * np.maximum(f, 20) ** slope
    x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * a, n)
    return x / x.std()


def slow(n, hz, lo=0.0):
    """Плавная кривая 0..1 для громкости, тоже бесшовная."""
    f = np.fft.rfftfreq(n, 1 / R)
    x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * (f < hz) * (f > 0), n)
    x = x / x.std()
    return lo + (1 - lo) / (1 + np.exp(-1.6 * x))


def t(sec):
    return np.arange(int(R * sec)) / R


def ring(x, freqs, decay, sec):
    """Отзвук предмета: набор затухающих тонов."""
    k = t(sec)
    y = sum(a * np.sin(2 * np.pi * f * k + rng.random() * 6) * np.exp(-k * d) for f, a, d in zip(freqs, x, decay))
    return y


def steps():
    for i in range(4):
        k = t(0.34)
        thud = np.sin(2 * np.pi * rng.uniform(62, 78) * k) * np.exp(-k * 34)
        x = thud * 0.9 + band(len(k), 90, 420) * np.exp(-k * 30) * 0.35
        for _ in range(rng.integers(7, 12)):                       # листья и хвоя хрустят порознь
            at = int(rng.uniform(0.01, 0.19) * R); n = int(rng.uniform(0.008, 0.03) * R)
            x[at:at + n] += band(n, 900, 5200)[:len(x) - at] * np.hanning(n)[:len(x) - at] * rng.uniform(0.08, 0.3)
        save(f"step_leaf_{i}", x * np.minimum(1, k * 400), 0.75)
        k = t(0.3)
        x = np.sin(2 * np.pi * rng.uniform(95, 120) * k) * np.exp(-k * 26) + 0.5 * np.sin(2 * np.pi * rng.uniform(190, 240) * k) * np.exp(-k * 38)
        x += band(len(k), 300, 1600) * np.exp(-k * 55) * 0.3
        if i % 2:                                                  # доска скрипнула
            f = np.linspace(rng.uniform(330, 380), rng.uniform(420, 520), len(k))
            x += 0.14 * np.sign(np.sin(2 * np.pi * np.cumsum(f) / R)) * slow(len(k), 40) * np.hanning(len(k))
        save(f"step_wood_{i}", x * np.minimum(1, k * 500), 0.75)


def growl():
    k = t(1.5)
    f = 46 + 9 * slow(len(k), 3) + 3 * np.sin(2 * np.pi * 5.5 * k)
    ph = 2 * np.pi * np.cumsum(f) / R
    voice = sum(np.sin(ph * h + h) / h ** 0.8 for h in range(1, 12))
    rattle = 0.45 + 0.55 * (np.sin(2 * np.pi * np.cumsum(21 + 6 * slow(len(k), 4)) / R) > 0)
    breath = band(len(k), 250, 1500) * (0.4 + 0.6 * slow(len(k), 6))
    env = np.minimum(1, k * 7) * np.clip((1.5 - k) * 2.2, 0, 1)
    save("growl", np.tanh((voice * 0.4 * rattle + breath * 0.45) * 0.9) * env, 0.8)


def beep():
    # Вещь: будто кто-то тронул музыкальную шкатулку
    x = np.zeros(int(R * 1.6))
    for i, f in enumerate((1046.5, 1244.5, 987.8)):
        y = ring((1, 0.35, 0.18), (f, f * 2.76, f * 5.4), (4.5, 9, 16), 1.6 - i * 0.24)
        at = int(i * 0.24 * R); x[at:at + len(y)] += y[:len(x) - at] * (1 - 0.2 * i)
    save("beep", x, 0.45)


def gate():
    k = t(2.4)
    f = 118 + 30 * slow(len(k), 2.5) + 10 * np.sin(2 * np.pi * 1.3 * k)
    ph = 2 * np.pi * np.cumsum(f) / R
    groan = sum(np.sin(ph * h * (1 + 0.004 * h)) / h for h in (1, 2.1, 3.3, 4.7, 6.2))
    x = groan * slow(len(k), 9, 0.2) + band(len(k), 500, 2600) * 0.12 * slow(len(k), 9)
    save("gate", np.tanh(x) * np.minimum(1, k * 5) * np.clip((2.4 - k) * 1.5, 0, 1), 0.6)


def crack():
    for i in range(3):
        x = np.zeros(int(R * 0.6))
        for _ in range(rng.integers(2, 5)):
            at = int(rng.uniform(0, 0.16) * R); n = int(0.09 * R); k = np.arange(n) / R
            x[at:at + n] += (band(n, 500, 4200) * np.exp(-k * 90) + np.sin(2 * np.pi * rng.uniform(260, 480) * k) * np.exp(-k * 60)) * rng.uniform(0.4, 1)
        save(f"crack_{i}", x, 0.6)


def creak():
    for i in range(2):                                             # качели и старое дерево
        k = t(1.8)
        f = rng.uniform(300, 380) + 160 * np.sin(np.pi * k / 1.8) + 14 * slow(len(k), 12)
        x = np.sin(2 * np.pi * np.cumsum(f) / R + 2.2 * np.sin(2 * np.pi * np.cumsum(f * 0.5) / R))
        grit = np.clip(np.sin(2 * np.pi * np.cumsum(34 + 20 * slow(len(k), 3)) / R) * 2, 0, 1)
        save(f"creak_{i}", x * grit * np.sin(np.pi * k / 1.8) ** 1.5, 0.5)


def loops():
    n = R * 24
    wind = band(n, 60, 480, -0.4) * slow(n, 0.22, 0.25) + band(n, 500, 1800, -0.6) * 0.35 * slow(n, 0.35) ** 2
    save("wind", wind, 0.6)
    k = np.arange(n) / R                                           # ночь: гул почти на грани слуха, целое число периодов
    hum = sum(np.sin(2 * np.pi * (round(f * 24) / 24) * k + p) * a for f, a, p in ((41, 1, 0), (43.2, 0.8, 1), (61.6, 0.45, 2), (87.1, 0.2, 3)))
    save("night", hum * slow(n, 0.15, 0.35) + band(n, 120, 300) * 0.25 * slow(n, 0.2), 0.6)
    n = R * 6
    k = np.arange(n) / R
    save("generator", sum(np.sin(2 * np.pi * 25 * h * k + h) / h ** 0.7 for h in range(1, 14)) * (0.75 + 0.25 * np.sin(2 * np.pi * 12.5 * k)) + band(n, 200, 2400) * 0.5, 0.5)
    n = R * 12
    save("water", band(n, 250, 1500, -0.3) * slow(n, 0.9) ** 3 + band(n, 100, 420) * 0.3 * slow(n, 0.5), 0.5)
    n = R * 5
    k = np.arange(n) / R
    save("hum", sum(np.sin(2 * np.pi * 50 * h * k) * a for h, a in ((1, 0.5), (2, 1), (4, 0.4), (6, 0.25))) + band(n, 1200, 4500) * 0.22 * slow(n, 5) ** 2, 0.35)


def room(x, sec=1.6, wet=0.35, dark=2500):
    """Гулкое эхо: будто в пустом корпусе."""
    n = int(R * sec); k = np.arange(n) / R
    ir = band(n, 80, dark) * np.exp(-k * 4.2 / sec * 1.6)
    m = len(x) + n
    y = np.fft.irfft(np.fft.rfft(np.r_[x, np.zeros(n)], m) * np.fft.rfft(ir, m), m)
    return np.r_[x, np.zeros(n)] + y / np.abs(y).max() * np.abs(x).max() * wet


def scream(sec, base, name, seed):
    """Крик, в котором нет ничего человеческого: рваные голоса поверх друг друга."""
    global rng
    rng = np.random.default_rng(seed)
    k = t(sec); x = np.zeros(len(k))
    for v in range(5):
        f = base * (1 + .5 * v * rng.uniform(.8, 1.2)) * (1 + .22 * np.exp(-k * 7) - .18 * (k / sec) ** 2) * (1 + .05 * (slow(len(k), 28) - .5) + .03 * np.sin(2 * np.pi * rng.uniform(26, 41) * k))
        ph = 2 * np.pi * np.cumsum(f) / R
        x += np.tanh(3.2 * np.sin(ph + 1.6 * np.sin(ph * .5))) * (.45 + .55 * slow(len(k), 34)) / (1 + v * .5)
    x += band(len(k), 900, 5200) * 1.1 * (.4 + .6 * slow(len(k), 22))
    x = np.tanh(x * .8) * np.minimum(1, k * 90) * np.clip((sec - k) * 5, 0, 1) ** .8
    save(name, room(x, 1.1, .3, 3500), .95)


def scares():
    scream(1.15, 520, "scream_0", 11); scream(1.35, 390, "scream_1", 12); scream(.95, 640, "scream_2", 13)
    k = t(2.6)                                                     # удар оркестра: низ и визг струн
    hit = sum(np.sin(2 * np.pi * f * k * (1 + .002 * np.sin(2 * np.pi * 5 * k))) * np.exp(-k * d) for f, d in ((41, 1.6), (55, 1.8), (58.3, 1.8), (82, 2.4)))
    strings = sum(np.tanh(2 * np.sin(2 * np.pi * np.cumsum(f * (1 + .012 * slow(len(k), 7) + .05 * np.minimum(1, k * 3))) / R)) for f in (622, 659, 698, 740, 932, 987)) * np.exp(-k * 1.9)
    save("sting", room((hit * 1.1 + strings * .33 + band(len(k), 60, 400) * np.exp(-k * 9)) * np.minimum(1, k * 200), 1.8, .3), .9)
    for i in range(2):                                             # стук кулаком в стену снаружи
        x = np.zeros(int(R * 1.5))
        for j, at in enumerate((0, .34, .68) if i == 0 else (0, .19, .38, .57, .76)):
            k = t(.3); y = (np.sin(2 * np.pi * rng.uniform(70, 88) * k) * np.exp(-k * 21) + band(len(k), 110, 900) * np.exp(-k * 46) * .7) * (1 + .15 * j)
            n = int(at * R); x[n:n + len(y)] += y
        save(f"knock_{i}", room(x, .9, .3), .9)
    k = t(.7)
    save("slam", room(np.sin(2 * np.pi * 63 * k) * np.exp(-k * 13) + band(len(k), 90, 2600) * np.exp(-k * 38) * 1.2 + band(len(k), 1800, 5200) * np.exp(-k * 17) * .12, 1.2, .35), .95)
    n = R * 4 // 4; x = np.zeros(int(R * .86))                     # сердце: два толчка, петля
    for at, a in ((.02, 1), (.24, .72)):
        k = t(.28); y = np.sin(2 * np.pi * (54 - 40 * k) * k) * np.exp(-k * 15) * a; i = int(at * R); x[i:i + len(y)] += y
    save("heart", x, .9)
    k = t(2.4)                                                     # дыхание у самого уха
    breath = band(len(k), 350, 2600, -.3) * (np.clip(np.sin(2 * np.pi * k / 1.2), 0, 1) ** 1.4 + .75 * np.clip(-np.sin(2 * np.pi * k / 1.2), 0, 1) ** 2) * (.7 + .3 * np.sin(2 * np.pi * 27 * k))
    save("breath", breath * np.clip((2.4 - k) * 3, 0, 1), .6)
    for i in range(2):                                             # детский смех, сделанный неправильно
        x = np.zeros(int(R * 1.7)); at = 0.02
        for j in range(7):
            k = t(.17); f = (rng.uniform(560, 640) if i else rng.uniform(480, 540)) * (1.25 - j * .035) * (1 - .9 * k)
            ph = 2 * np.pi * np.cumsum(f * (1 + .02 * np.sin(2 * np.pi * 9 * k))) / R
            y = (np.sin(ph) + .5 * np.sin(2 * ph) + .28 * np.sin(3 * ph) + .3 * band(len(k), 900, 3800)) * np.sin(np.pi * k / .17) ** 1.3 * (1 - j * .09)
            n = int(at * R); x[n:n + len(y)] += y[:len(x) - n]; at += rng.uniform(.15, .2)
        save(f"laugh_{i}", room(x, 1.8, .6, 2200), .6)
    k = t(1.7)                                                     # визг громкоговорителя
    f = 2350 + 260 * slow(len(k), 3) + 60 * np.sin(2 * np.pi * 6 * k)
    save("shriek", np.tanh(2.4 * np.sin(2 * np.pi * np.cumsum(f) / R)) * np.minimum(1, k * 3) * np.clip((1.7 - k) * 8, 0, 1) * .8 + band(len(k), 700, 3000) * .15, .5)
    k = t(.45)                                                     # лампа треснула
    save("spark", band(len(k), 1500, 7000) * (slow(len(k), 60) > .62) * np.exp(-k * 6) + np.sin(2 * np.pi * 100 * k) * np.exp(-k * 9) * .5, .5)
    n = R * 16                                                     # погоня: низкий рваный гул
    k = np.arange(n) / R; beat = np.exp(-((k * 2.5) % 1) * 5)
    save("chase", (sum(np.tanh(2 * np.sin(2 * np.pi * round(f * 16) / 16 * k + p)) for f, p in ((41, 0), (43.5, 1), (61, 2))) * (.3 + .7 * beat) + band(n, 45, 160) * beat * 1.3 + band(n, 500, 1900) * .16 * slow(n, 2)), .7)


def story():
    n = R * 8; k = np.arange(n) / R                                # машина внутри
    e = sum(np.sin(2 * np.pi * 27 * h * k + h * h) / h ** 1.1 for h in range(1, 9)) * .5 + band(n, 60, 260) * .7 + band(n, 300, 1400) * .12
    save("engine", e, .5)
    save("rain", band(n, 700, 6500, -.2) * .5 + band(n, 2500, 9000) * (slow(n, 45) ** 5) * 1.6, .35)
    n = R * 10; k = np.arange(n) / R                               # лифт едет
    save("lift", band(n, 40, 220) * (.6 + .4 * np.sin(2 * np.pi * 3 * k)) + sum(np.sin(2 * np.pi * 47 * h * k) / h for h in (1, 2, 3, 5)) * .5 + np.tanh(3 * np.sin(2 * np.pi * np.cumsum(380 + 90 * slow(n, .8)) / R)) * slow(n, 3) ** 6 * .5, .6)
    k = t(1.6)
    save("latch", room(np.sin(2 * np.pi * 91 * k) * np.exp(-k * 12) + band(len(k), 400, 3000) * np.exp(-k * 30) + ring((.5, .35, .2), (417, 731, 1290), (6, 8, 11), 1.6), 1.2, .3), .8)
    n = R * 6                                                      # шипение плёнки
    save("tape", band(n, 900, 7000) * .5 + (slow(n, 30) > .93) * band(n, 300, 3000) * 1.2, .25)
    k = t(7)                                                       # скважина: оттуда поднимается гул
    deep = sum(np.sin(2 * np.pi * np.cumsum(f * (1 + .5 * (k / 7) ** 2)) / R + f) for f in (31, 36.7, 46.2, 61.7)) + band(len(k), 40, 300) * 1.4
    save("deep", np.tanh(deep * .5) * (k / 7) ** 1.6 * np.clip((7 - k) * 20, 0, 1), .9)
    # Музыка из старого приёмника: вальс, который немного врёт
    notes = (69, 72, 76, 74, 72, 71, 69, 0, 72, 76, 81, 79, 76, 74, 76, 0, 77, 76, 74, 72, 71, 72, 74, 0, 71, 69, 68, 71, 69, 0, 69, 0)
    x = np.zeros(int(R * .42 * len(notes) + R))
    for i, m in enumerate(notes):
        for m2, a, d in ((m, 1, 3.2), (m - 12 if m else 0, .35, 2.5), ((57, 64, 60)[i % 3], .42, 5)):
            if m2:
                kk = t(1.0); f = 440 * 2 ** ((m2 - 69) / 12) * (1 + .006 * np.sin(2 * np.pi * .7 * (kk + i * .42)))
                y = (np.sin(2 * np.pi * f * kk) + .4 * np.sin(4 * np.pi * f * kk) + .15 * np.sin(6 * np.pi * f * kk)) * np.exp(-kk * d) * a * np.minimum(1, kk * 120)
                at = int(i * .42 * R); x[at:at + len(y)] += y
    x = x[:int(R * .42 * len(notes))]; X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / R); X *= 1 / (1 + (420 / np.maximum(f, 1)) ** 4) / (1 + (f / 2500) ** 4)
    save("waltz", np.fft.irfft(X, len(x)) + band(len(x), 800, 4500) * .012 * np.abs(x).max(), .4)
    k = t(1.1)
    save("radio", band(len(k), 600, 4000) * np.exp(-k * 9) + (np.sin(2 * np.pi * 1180 * k) * (k < .07)) * .8, .35)


def things():
    for i in range(2):                                             # железо об пол
        k = t(1.1); f = np.array((310, 742, 1180, 1935, 2710)) * rng.uniform(.8, 1.25)
        x = sum(np.sin(2 * np.pi * q * k + rng.random() * 6) * np.exp(-k * d) * a for q, a, d in zip(f, (1, .8, .55, .4, .25), (7, 9, 12, 16, 22))) + band(len(k), 500, 6000) * np.exp(-k * 60) * 1.2
        y = np.zeros(int(R * 1.4)); y[:len(x)] += x; n = int(.17 * R); y[n:n + len(x)] += x[:len(y) - n] * .35; save(f"clank_{i}", y, .7)
    y = np.zeros(int(R * 1.2))                                     # стекло
    for _ in range(26):
        at = int(abs(rng.normal(0, .13)) * R); k = t(.35); f = rng.uniform(2100, 7600); x = np.sin(2 * np.pi * f * k) * np.exp(-k * rng.uniform(16, 50)) * rng.uniform(.1, .5); e = min(len(y), at + len(x)); y[at:e] += x[:e - at]
    k = t(1.2); y += band(len(k), 2500, 9500) * np.exp(-k * 26) * .8; save("glass", y, .7)
    k = t(.35); save("thud", np.sin(2 * np.pi * 95 * k) * np.exp(-k * 24) + band(len(k), 120, 900) * np.exp(-k * 42) * .7, .8)
    k = t(1.5)                                                     # дверь: скрип петель
    f = 190 + 120 * np.sin(np.pi * k / 1.5) + 50 * slow(len(k), 9); grit = np.clip(np.sin(2 * np.pi * np.cumsum(28 + 24 * slow(len(k), 4)) / R) * 2.4, 0, 1)
    save("door", np.tanh(2 * np.sin(2 * np.pi * np.cumsum(f) / R + 1.8 * np.sin(2 * np.pi * np.cumsum(f * 1.51) / R))) * grit * np.sin(np.pi * k / 1.5) ** .8 * .8 + band(len(k), 60, 260) * .1, .5)
    k = t(.5); save("rustle", band(len(k), 1800, 8500) * slow(len(k), 24) ** 2 * np.sin(np.pi * k / .5), .4)
    k = t(.28); save("click", band(len(k), 900, 5200) * (np.exp(-k * 160) + np.exp(-np.abs(k - .09) * 220) * .7), .5)
    for i in range(2):                                             # гром
        k = t(6.5); roll = band(len(k), 22, 170 if i else 320) * (np.exp(-k * .62) * (.35 + .65 * slow(len(k), 2.4))) + band(len(k), 200, 2600) * np.exp(-k * (3.5 if i else 9)) * (.12 if i else .7)
        save(f"thunder_{i}", roll * np.minimum(1, k * (6 if i else 60)) * np.clip((6.5 - k) * .8, 0, 1), .9)
    n = R * 10; drops = (slow(n, 70) > .965) * band(n, 900, 7000)
    save("downpour", band(n, 400, 3600, -.35) * .7 + band(n, 3000, 9500) * .25 + drops * .9, .45)
    n = R * 6; k = np.arange(n) / R
    x = np.zeros(n)                                                # капает внутри
    for at in (.3, 1.7, 2.9, 4.6, 5.2):
        q = t(.4); f = rng.uniform(900, 1500); y = np.sin(2 * np.pi * (f + 500 * q) * q) * np.exp(-q * 22); i = int(at * R); x[i:i + len(y)] += y
    save("drip", x + np.roll(x, int(.11 * R)) * .3 + np.roll(x, int(.23 * R)) * .15, .4)
    n = R * 5; save("steam", band(n, 1200, 8000) * (.7 + .3 * slow(n, 6)), .3)



def dread():
    # Мужской напев без слов
    notes = [(0, 1.1), (3, .7), (5, 1.4), (3, .7), (0, 1.6), (-2, .7), (0, 2.2), (None, 1.2), (0, 1.1), (3, .7), (7, 1.5), (5, .7), (3, 1.0), (0, 2.6), (None, 1.6)]
    parts = []; f0 = 98.0
    for st, d in notes:
        k = t(d)
        if st is None: parts.append(np.zeros(len(k))); continue
        f = f0 * 2 ** (st / 12) * (1 + .010 * np.sin(2 * np.pi * 4.8 * k) * np.minimum(1, k * 2) + .006 * slow(len(k), 3)); ph = 2 * np.pi * np.cumsum(f) / R
        x = sum(np.sin(ph * h) * a for h, a in ((1, 1), (2, .55), (3, .32), (4, .12), (5, .05))) + band(len(k), 200, 900) * .10
        parts.append(x * np.minimum(1, k * 7) * np.minimum(1, (d - k) * 7))
    save("song", room(np.concatenate(parts), 1.8, .35, 1600), .5)
    k = t(2.0); on = (np.sin(2 * np.pi * 21 * k) > -.25) * 1.0; ring_ = (np.sin(2 * np.pi * 1240 * k) + .7 * np.sin(2 * np.pi * 1610 * k) + .4 * np.sin(2 * np.pi * 3270 * k)) * on
    save("phone", np.concatenate([ring_[:int(R * 1.1)] * np.minimum(1, (1.1 - k[:int(R * 1.1)]) * 9), np.zeros(int(R * 1.8))]), .45)
    k = t(.55); save("squeak", sum(np.sin(2 * np.pi * np.cumsum(2900 + 900 * np.sin(2 * np.pi * 9 * k + i)) / R) * np.exp(-((k - .08 - i * .13) / .035) ** 2) for i in range(3)), .4)
    k = t(1.1); save("shock", np.tanh(4 * np.sin(2 * np.pi * 100 * k) * (slow(len(k), 40) > .45)) * np.exp(-k * 2.6) * .7 + band(len(k), 1500, 9000) * (slow(len(k), 60) > .6) * np.exp(-k * 3.5), .7)
    k = t(.9); save("breaker", band(len(k), 90, 1400) * np.exp(-k * 26) + np.sin(2 * np.pi * 62 * k) * np.exp(-k * 9) * .8, .8)
    k = t(3.2); save("rise", (band(len(k), 300, 5000) * .5 + sum(np.sin(2 * np.pi * np.cumsum(f * (1 + .7 * (k / 3.2) ** 2)) / R) for f in (311, 330, 466, 494)) * .22) * (k / 3.2) ** 2.2, .6)
    k = t(4.0); save("under", np.sin(2 * np.pi * np.cumsum(46 + 7 * slow(len(k), .8)) / R) * .7 + band(len(k), 30, 130) * .6, .5)
    n = R * 8; k = np.arange(n) / R; save("other", band(n, 60, 420, -.6) * (.6 + .4 * slow(n, .6)) + np.sin(2 * np.pi * 57 * k) * .10 + band(n, 1800, 3600) * .05 * slow(n, .9), .35)
    k = t(.32); save("scurry", band(len(k), 1200, 6000) * (np.sin(2 * np.pi * 27 * k) > .55) * .9, .35)
    k = t(2.6); save("sob", room(sum(np.sin(2 * np.pi * np.cumsum(370 - 60 * ((k - at) / .5) + 9 * np.sin(2 * np.pi * 7 * k)) / R) * np.exp(-((k - at - .2) / .16) ** 2) for at in (.1, .7, 1.2, 1.8)) + band(len(k), 700, 2600) * .10, 1.8, .5, 2200), .4)
    for i in range(3): k = t(.42); save(f"glassknock_{i}", sum(np.sin(2 * np.pi * f * k) * np.exp(-k * d) for f, d in ((420 + i * 25, 34), (1130, 42), (2370, 60))) + band(len(k), 300, 2500) * np.exp(-k * 70), .6)


def score():
    """Музыка главы: четыре дорожки по 32 секунды, бесшовные, играют вместе. И голос ползуна."""
    n = R * 32; k = np.arange(n) / R

    def hall(x, sec, wet, dark):                                    # эхо по кругу, чтобы конец сходился с началом
        ir = np.zeros(n); m = int(R * sec); ir[:m] = band(m, 90, dark) * np.exp(-np.arange(m) / R * 6 / sec)
        y = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir), n); return x / (np.abs(x).max() + 1e-9) * (1 - wet) + y / np.abs(y).max() * wet

    def tone(f, det=0.0): return np.sin(2 * np.pi * (round((f + det) * 32) / 32) * k + rng.random() * 6)

    def swell(a, b, soft=2.5): return np.clip((np.minimum((k - a) % 32, (b - k) % 32) / soft), 0, 1) * (((k - a) % 32) < (b - a) % 32.001)
    chords = ((36.71, 73.42, 87.31, 110.0), (34.65, 69.30, 87.31, 103.83), (36.71, 73.42, 92.50, 110.0), (32.70, 65.41, 77.78, 98.0))
    x = np.zeros(n)
    for i, c in enumerate(chords):
        w = swell(i * 8 - 1.5, i * 8 + 9.0, 3.0)
        for j, f in enumerate(c):
            for d in (-.17, .0, .21): x += w * (tone(f, d) + .35 * tone(f * 2, d * 2) + .12 * tone(f * 3, d)) * (1, .7, .42, .4)[j]
    save("mus_low", hall(x + band(n, 40, 200) * .5 * slow(n, .3), 4.0, .45, 900), .8)
    x = np.zeros(n)                                                 # редкие колокольчики, будто сломанная шкатулка
    for at, f, v in ((0, 587.3, 1), (1.5, 698.5, .6), (3.0, 880, .7), (5.5, 830.6, .8), (9.0, 554.4, .8), (10.5, 698.5, .5), (14.0, 1108.7, .5), (16.0, 587.3, .9), (17.5, 740, .6), (19.0, 880, .5), (22.5, 1174.7, .5), (24.0, 523.3, .8), (25.5, 622.3, .7), (27.0, 784, .5), (29.8, 1046.5, .35)):
        q = t(3.5); f *= 2 ** (rng.normal(0, 9) / 1200); y = sum(a * np.sin(2 * np.pi * f * m_ * q + a) * np.exp(-q * d) for m_, a, d in ((1, 1, 1.5), (2.01, .35, 2.8), (3.9, .22, 5.5), (6.8, .10, 9))) * np.minimum(1, q * 400) * v
        i = np.arange(int(at * R), int(at * R) + len(y)) % n; x[i] += y
    save("mus_bells", hall(x, 5.0, .6, 3800), .7)
    x = np.zeros(n)                                                 # пульс: глухие удары и тиканье, 90 в минуту
    for b in range(48):
        q = t(.5); y = np.sin(2 * np.pi * (46 * q + 9 * (1 - np.exp(-q * 22)) / 22 * 6)) * np.exp(-q * 9) * (1 if b % 4 == 0 else .55 if b % 4 == 3 else 0)
        i = np.arange(int(b * 32 / 48 * R), int(b * 32 / 48 * R) + len(y)) % n; x[i] += y
    for b in range(96):
        q = t(.06); y = band(len(q), 1800, 6000) * np.exp(-q * 90) * (.10 if b % 2 else .05) * (1 + .5 * (b % 8 == 7)); i = np.arange(int(b / 3 * R), int(b / 3 * R) + len(y)) % n; x[i] += y
    x = hall(x, 1.6, .22, 1800); f = 110.0
    saw = sum(np.sin(2 * np.pi * (round(f * h * 32) / 32) * k + h) / h for h in range(1, 9)) * (.5 + .5 * np.sin(2 * np.pi * 6 * k)) ** 2
    save("mus_pulse", x + saw * .10 * slow(n, .2, .3), .85)
    x = np.zeros(n)                                                 # высокие струны, соседние ноты трутся
    for f in (587.3, 622.3, 659.3, 880.0, 932.3, 987.8):
        vib = .004 * np.sin(2 * np.pi * (round(rng.uniform(4.5, 6) * 32) / 32) * k); x += sum(np.sin(2 * np.pi * (round(f * h * 32) / 32) * (k + vib / 4.0) + h * f) / h ** 1.3 for h in range(1, 6)) * slow(n, .35, .15) * (.6 + .4 * slow(n, 7))
    save("mus_high", hall(x + band(n, 2500, 7000) * .12 * slow(n, .5), 3.0, .4, 4500), .7)
    x = np.zeros(int(R * .9))                                       # ползун: треск суставов
    for i in range(15):
        at = int((.03 + .052 * i * rng.uniform(.8, 1.15)) * R); q = t(.05); y = (np.sin(2 * np.pi * rng.uniform(900, 1900) * q) + band(len(q), 1200, 5000) * .7) * np.exp(-q * 130) * (.4 + .6 * np.sin(np.pi * i / 14)); e = min(len(x), at + len(y)); x[at:e] += y[:e - at]
    save("chitter", room(x, .9, .3, 3200), .6)
    q = t(1.3); save("hiss", room(band(len(q), 1700, 8500) * np.minimum(1, q * 14) * np.exp(-q * 2.2) * (.7 + .3 * np.sin(2 * np.pi * 33 * q)) + np.tanh(3 * np.sin(2 * np.pi * np.cumsum(74 + 18 * slow(len(q), 5)) / R)) * np.exp(-q * 3) * .4, .9, .3, 3500), .6)
    q = t(1.7); f = 620 + 780 * np.exp(-((q - .28) / .22) ** 2) - 260 * np.clip(q - .6, 0, 1) + 60 * slow(len(q), 14); ph = 2 * np.pi * np.cumsum(f) / R
    save("wail", room((np.tanh(2.2 * np.sin(ph + 2.6 * np.sin(ph * .497))) * .7 + band(len(q), 1200, 6500) * .35) * np.minimum(1, q * 18) * np.clip((1.7 - q) * 1.6, 0, 1) * (.75 + .25 * np.sin(2 * np.pi * 47 * q)), 1.6, .4, 3600), .85)


jobs = {f.__name__: f for f in (steps, growl, beep, gate, crack, creak, loops, scares, story, things, dread, score)}
SAFE = ("score",)                                                  # остальное теперь из настоящих записей, см. pack_sounds.py
for name in sys.argv[sys.argv.index("--") + 2:] or SAFE:
    jobs[name]()
