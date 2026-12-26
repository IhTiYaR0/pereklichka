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


steps(); growl(); beep(); gate(); crack(); creak(); loops()
