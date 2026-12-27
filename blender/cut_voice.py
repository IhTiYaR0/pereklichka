"""Режет запись из ElevenLabs на реплики по паузам. python cut_voice.py запись.wav имя1,имя2,... папка
Если пауз больше, чем нужно, берёт самые длинные, но так, чтобы длины совпали с текстом (Озвучка.md)."""
import sys, os, re, wave
import numpy as np
src, names, out = sys.argv[1], sys.argv[2].split(","), sys.argv[3]
w = wave.open(src); R = w.getframerate(); x = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(float) / 32768
if w.getnchannels() > 1: x = x.reshape(-1, w.getnchannels()).mean(1)
text = dict(l.split(" | ", 1) for l in open(os.path.join(os.path.dirname(__file__), "..", "Озвучка.md"), encoding="utf-8").read().split("\n") if " | " in l)
size = np.array([len(re.sub(r"\[[^\]]*\]", "", text[n]).strip()) + 9 for n in names], float)          # +9: разгон и точка
H = int(R * .01); e = np.sqrt(np.convolve(x[:len(x) // H * H].reshape(-1, H).__pow__(2).mean(1), np.ones(3) / 3, "same")); loud = e > max(.004, np.percentile(e, 95) * .035)
gaps = []; i = 0
while i < len(loud):
    if not loud[i]:
        j = i
        while j < len(loud) and not loud[j]: j += 1
        if i > 0 and j < len(loud) and j - i > 28: gaps.append((i, j))
        i = j
    else: i += 1
a, b = int(np.argmax(loud)), len(loud) - int(np.argmax(loud[::-1])); n = len(names)
print("пауз", len(gaps), "нужно", n - 1, "самые длинные", sorted((round((q - p) * .01, 2) for p, q in gaps), reverse=True)[:n + 4])
# Лучшее разбиение: длина реплики похожа на длину текста, а паузы между репликами длинные
rate = (b - a - sum(sorted((q - p for p, q in gaps), reverse=True)[:n - 1])) / size.sum(); INF = 1e18; G = [(a, a)] + gaps + [(b, b)]; m = len(G)
best = np.full((n + 1, m), INF); prev = np.zeros((n + 1, m), int); best[0, 0] = 0
for k in range(1, n + 1):
    for j in range(1, m):
        if (k == n) != (j == m - 1): continue
        for i in range(j):
            if best[k - 1, i] >= INF: continue
            d = G[j][0] - G[i][1]; want = size[k - 1] * rate; c = best[k - 1, i] + (np.log(max(d, 1) / want)) ** 2 * 3 - (0 if j == m - 1 else min(G[j][1] - G[j][0], 160) * .012)
            if c < best[k, j]: best[k, j] = c; prev[k, j] = i
j = m - 1; cuts = []
for k in range(n, 0, -1): i = prev[k, j]; cuts.append((G[i][1], G[j][0])); j = i
os.makedirs(out, exist_ok=True)
for name, (p, q), s in zip(names, cuts[::-1], size):
    y = x[max(0, p - 4) * H:(q + 14) * H].copy(); f = int(R * .02); y[:f] *= np.linspace(0, 1, f); y[-f:] *= np.linspace(1, 0, f)
    o = wave.open(os.path.join(out, name + ".wav"), "w"); o.setparams((1, 2, R, 0, "NONE", "")); o.writeframes((np.clip(y, -1, 1) * 32767).astype(np.int16).tobytes()); print(f"{name:9} {len(y) / R:5.2f} с   {len(y) / R / s * 100:4.1f} на 100 знаков")
