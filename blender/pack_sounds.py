"""Собирает звуки игры из настоящих записей (CC0, список и ссылки в «Звуки.md»).
python pack_sounds.py папка_с_наборами папка_старых_звуков assets/sound [step_ door_ ...]
Старые звуки нужны только как мерка громкости. Музыку, помехи рации и плёнку делает make_sounds.py."""
import sys, os, glob, wave, subprocess
import numpy as np
SRC, OLD, OUT = sys.argv[1:4]; ONLY = sys.argv[4:]; R = 44100; rng = np.random.default_rng(5); _c = {}
A = dict(door="door-open-door-close-set/x/qubodup-DoorSet/flac/qubodup-Door%s.flac", ken="50-rpg-sound-effects/x/OGG/%s.ogg", mw="100-cc0-metal-and-wood-sfx/x/%s.ogg", c1="100-cc0-sfx/x/%s.ogg", c2="100-cc0-sfx-2/x/sfx100v2_%s.ogg", bf="75-cc0-breaking-falling-hit-sfx/x/bfh1_%s.ogg",
         cr="80-cc0-creature-sfx/x/%s.ogg", mon="monster-or-beast-sounds/x/*/%s.wav", fan="fantozzis-footsteps-grasssand-stone/x/Fantozzi-footsteps/flac/Fantozzi-%s.flac", st="metal-footsteps-on-concrete/x/metal_steps_%s.wav", ds="different-steps-on-wood-stone-leaves-gravel-and-mud/x/%s.ogg", nh="nhfea-sound/x/sound/as_%s.wav",
         mech="mechanical-sounds/%s.wav", imp="metal-impact-sounds/%s.wav", qi="impact/x/qubodupImpact/qubodupImpact%s.*", lock="door-lock-sounds/x/DoorLockSounds/%s.wav", mi="metal-interactions/x/metal_interactions/%s.*", lp="30-cc0-sfx-loops/x/%s.ogg", f="%s")


def load(k):
    if k in _c: return _c[k]
    a, n = k.split(":", 1); g = sorted(glob.glob(os.path.join(SRC, A[a] % glob.escape(n) if a != "f" else n), recursive=True)) or sorted(glob.glob(os.path.join(SRC, (A[a] % n).rsplit(".", 1)[0] + ".*")))
    if not g: raise SystemExit("нет записи " + k)
    x = np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", g[0], "-ac", "1", "-ar", str(R), "-f", "f32le", "-"], capture_output=True).stdout, np.float32).astype(float); _c[k] = x; return x


def eq(x, lo=0, hi=0, o=2):
    f = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / R) + 1e-9
    if lo: f /= np.sqrt(1 + (lo / q) ** (2 * o))
    if hi: f /= np.sqrt(1 + (q / hi) ** (2 * o))
    return np.fft.irfft(f, len(x))


def speed(x, k): return x if k == 1 else np.interp(np.arange(0, len(x) - 1, k), np.arange(len(x)), eq(x, 0, 19000 / k, 6) if k > 1 else x)


def cut(k, a=0.0, d=None, pitch=1.0, lo=0, hi=0, fin=.002, fout=.03):
    """Кусок записи: с секунды a, длиной d, выше или ниже, с фильтром. Приведён к громкости 1."""
    x = load(k)[int(a * R):]; x = x[:int(d * R)] if d else x; x = clean(x) if k.startswith(("fan:", "ds:", "c2:footstep", "st:", "lock:")) else x; x = speed(x.copy(), pitch); x = eq(x, lo or 25, hi); n, m = max(1, int(fin * R)), max(1, int(min(fout, len(x) / R / 2) * R)); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m) ** 1.5; return x / loud(x)


def clean(x, k=2.2):
    """Убрать шипение записи: в каждой полосе вычитаем её тихий уровень, хвост плавно гасим."""
    n, h = 512, 128; w = np.hanning(n + 1)[:n]; pad = np.r_[np.zeros(n), x, np.zeros(n)]; F = np.array([np.fft.rfft(pad[i:i + n] * w) for i in range(0, len(pad) - n, h)]); M = np.abs(F); busy = M.sum(1) > M.sum(1).max() * .002
    quiet = np.percentile(M[busy], 22, axis=0); quiet = np.convolve(np.pad(quiet, 4, mode="edge"), np.ones(9) / 9, "valid"); g = np.clip(1 - (k * quiet / (M + 1e-9)) ** 1.5, .02, 1); g = np.apply_along_axis(lambda c: np.convolve(c, (.25, .5, .25), "same"), 0, g); F *= g; y = np.zeros(len(pad))
    for j, i in enumerate(range(0, len(pad) - n, h)): y[i:i + n] += np.fft.irfft(F[j], n) * w
    y = y[n:n + len(x)] / 1.5; e = np.sqrt(np.convolve(y * y, np.ones(441) / 441, "same")); top = int(np.argmax(e)); t = np.maximum(0, np.arange(len(y)) - top) / R; return y * np.exp(-np.maximum(0, t - .09) * 13)


def loud(x): n = int(.04 * R); return np.sqrt(np.convolve(x * x, np.ones(n) / n, "same").max() + 1e-12)


def mix(sec, *parts):
    """parts: (звук, когда, децибелы)"""
    y = np.zeros(int(sec * R))
    for x, at, db in parts: i = int(at * R); e = min(len(y), i + len(x)); y[i:e] += x[:e - i] * 10 ** (db / 20)
    return y


def conv(a, b): m = len(a) + len(b) - 1; return np.fft.irfft(np.fft.rfft(a, m) * np.fft.rfft(b, m), m)


def room(x, sec=.7, wet=.16, dark=3000):
    """Отзвук бетонного коридора: ранние отражения и хвост, верх гаснет раньше низа."""
    n = int(R * sec); k = np.arange(n) / R; ir = np.zeros(n)
    for hi, t60 in ((500, 1.0), (1600, .8), (dark, .5)): ir += eq(rng.standard_normal(n), 90, hi) * np.exp(-6.9 * k / (sec * t60)) / 3
    ir *= np.minimum(1, k / .012); ir /= np.sqrt((ir ** 2).sum())
    for d, g in ((.0083, .30), (.0137, .24), (.0211, .19), (.0297, .14)): ir[int(d * R)] += g
    y = conv(x, ir) * wet; y[:len(x)] += x; return y


def loop(x, sec, fade=1.0):
    n, m = int(sec * R), int(fade * R)
    while len(x) < n + m: k = min(m, len(x) // 3); w = np.linspace(0, 1, k); x = np.r_[x[:-k], x[-k:] * np.sqrt(1 - w) + x[:k] * np.sqrt(w), x[k:]]
    y = x[:n].copy(); w = np.linspace(0, 1, m); y[:m] = y[:m] * np.sqrt(w) + x[n:n + m] * np.sqrt(1 - w); return y


def save(name, x, level=None, like=None, db=0.0, looped=False):
    if ONLY and not name.startswith(tuple(ONLY)): return
    if level is None:
        w = wave.open(f"{OLD}/{like or name}.wav"); o = np.frombuffer(w.readframes(w.getnframes()), np.int16) / 32768; n = int(.04 * w.getframerate()); level = np.sqrt(np.convolve(o * o, np.ones(n) / n, "same").max())
    x = x * level * 10 ** (db / 20) / loud(x); x = np.where(np.abs(x) > .7, np.sign(x) * (.7 + .22 * np.tanh((np.abs(x) - .7) / .22)), x)
    if not looped:
        e = np.sqrt(np.convolve(x * x, np.ones(441) / 441, "same")); last = np.nonzero(e > e.max() * .0012)[0][-1]; x = x[:min(len(x), last + 900)]; m = min(len(x) // 3, int(.05 * R)); x[-m:] *= np.linspace(1, 0, m)
    w = wave.open(f"{OUT}/{name}.wav", "wb"); w.setparams((1, 2, R, 0, "NONE", "")); w.writeframes((np.clip(x, -1, 1) * 32767 + rng.uniform(-.5, .5, len(x))).astype("<i2").tobytes()); w.close(); done.append((name, len(x) / R, np.abs(x).max(), loud(x)))


done = []
# --- Двери -----------------------------------------------------------------
save("door_latch_0", room(mix(.6, (cut("door:Open08", 0, .44), 0, 0), (cut("mw:metal_open_01", .05, .4, .9), .005, -9)), .5, .10), .15)
save("door_latch_1", room(mix(.6, (cut("door:Open07", .335, .5), 0, 0), (cut("ken:metalClick", .08, .35), .0, -12)), .5, .10), .15)
save("door_latch_2", room(mix(.6, (cut("door:Open01", .10, .38), 0, 0), (cut("mi:metal_interaction1", .04, .5), .01, -11)), .5, .10), .15)
heavy = lambda k, p: cut(k, 0, .9, p, 45)
for i, (a, m, b, p) in enumerate((("Close10", "c1:metal_09", "c1:slam_02", .86), ("Close06", "c1:metal_08", "c1:metal_07", .82), ("Close09", "c1:metal_07", "c1:metal_09", .90))):      # створка, железо, рама
    save(f"door_shut_{i}", room(mix(1.2, (cut("door:" + a, 0, .9, .94), 0, 0), (heavy(m, p), .012, -5), (cut(b, 0, .7, p * .8, 45, 900), .015, -8), (cut("ken:metalLatch", .03, .22, .8), .10, -19)), .8, .17), .20)
for i, (a, m) in enumerate((("c1:slam_03", "c1:metal_07"), ("c1:slam_02", "mw:metal_slam_01"))):                                                    # с размаху
    save(f"door_slam_{i}", room(mix(1.6, (cut(a, 0, .7, .80), 0, 0), (cut("door:Close04", 0, .6, .85), .0, -2), (heavy(m, .78), .006, -3), (cut("mech:clank1", .17, .45, .8), .05, -15), (cut("mech:rattle1", .1, .5), .10, -20)), 1.5, .30, 2600), .32)
for i, (a, m) in enumerate((("ken:doorClose_4", "c1:slam_02"), ("ken:doorOpen_1", "c1:metal_08"))):
    save(f"door_bash_{i}", room(mix(1.0, (cut(a, .08, .5, .85), 0, 0), (cut(m, 0, .6, .85), .0, -3), (cut("mw:metal_open_01", .05, .4, .85), .01, -13)), .9, .2), .26)
save("door_stop", room(mix(.7, (cut("door:Open05", .02, .5, .72), 0, 0), (cut("c1:metal_08", 0, .4, .7, 45, 1400), 0, -6)), .6, .14), .15)
save("door_whoosh", cut("mi:metal_swing1", 0, .32, .9, 0, 0, .05, .12), .06)
save("door_locked_0", room(mix(1.0, (cut("lock:LockedDoorHandleJiggle", .03, .9), 0, 0), (cut("mech:rattle1", .02, .45), .10, -7), (cut("c1:metal_08", 0, .3, .9, 60, 1500), .26, -13)), .6, .13), .17)
save("door_locked_1", room(mix(.9, (cut("lock:LockedDoorHandleJiggle", .18, .7, .93), 0, 0), (cut("mech:clank1", .10, .5, .9), .05, -10), (cut("c1:metal_08", 0, .3, .85, 60, 1500), .30, -12)), .6, .13), .17)
k = np.linspace(0, 1, int(1.12 * R)); move = np.sin(np.pi * np.clip(k * 1.03, 0, 1)) ** .55                                                          # громкость идёт за скоростью створки
drag = cut("f:old-elevator-door/old_elevator_door.mp3", .7, 1.3, .9, 60, 1100, .1, .2)[:len(k)]; drag = np.r_[drag, np.zeros(len(k) - len(drag))]
for i, (a, t, p, g) in enumerate((("c1:door_01", .55, .80, 0), ("c1:door_02", .15, .74, 0), ("c1:door_01", 1.05, .68, -1), ("f:creaky-door-hinge-spooky/creaky_door_hinge.wav", .40, .72, -3))):
    y = cut(a, t, 1.12 * p + .05, p, 90, 6500, .05, .12)[:len(k)]; y = np.r_[y, np.zeros(len(k) - len(y))]; save(f"door_creak_{i}", room((y * 10 ** (g / 20) + drag * .30) * move, .7, .15), .085)
# --- Шаги по полам -----------------------------------------------------------
stone = ["StoneL1", "StoneR1", "StoneL2", "StoneR2", "StoneL3", "StoneR3"]; sand = ["SandL1", "SandR1", "SandL2", "SandR2", "SandL3", "SandR3"]
for i in range(8):
    s, p = stone[i % 6], (1, 1, 1, 1, 1, 1, .92, .94)[i]
    save(f"step_stone_{i}", room(mix(.42, (cut("fan:" + s, 0, .36, p, 70), 0, 0)), .55, .11), .17)
    save(f"step_metal_{i}", room(mix(.55, (cut("st:%02d" % (9, 10, 11, 16, 24, 25, 1, 12)[i], 0, None, .92, 60), 0, 0), (cut("fan:" + s, 0, .3, p, 200), .0, -8), (cut("imp:bong1" if i % 2 else "c1:metal_08", 0, .45, .75 + .04 * i, 90, 1600), .0, -17)), .9, .16), .16)
    d, q = sand[i % 6], (1, 1, 1, 1, 1, 1, .9, .93)[i]
    save(f"step_mud_{i}", mix(.45, (cut("fan:" + d, 0, .4, q * .92, 70, 7000), 0, 0), (cut("c2:footstep_wet_0%d" % (i % 3 + 1), 0, .3, .85, 120), .01, -5)), .15)
    w = "ken:footstep0%d" % (0, 1, 2, 3, 7, 8, 4, 9)[i]; save(f"step_wood_{i}", room(mix(.4, (cut(w, 0, None, .95, 50), 0, 0), (cut("fan:" + s, 0, .3, 1, 500), .0, -14)), .4, .08), .16)
    save(f"step_leaf_{i}", mix(.45, (cut("fan:" + d, 0, .4, q, 70), 0, 0), (cut("ds:leaves0%d" % (i % 2 + 1), 0, .4, .95 + .02 * i), .0, -4)), .15)
# --- Предметы: у каждого свой удар ----------------------------------------------
hit = {"mug": (("c1:pot_02", 1.35), ("c1:dishes_02", .9)), "bottle": (("bf:glass_hit_01", .8), ("bf:glass_hit_02", .75)), "bucket": (("ken:metalPot1", .85), ("c1:metal_12", 1.0)), "helmet": (("bf:hit_08", 1.0), ("c1:wooden_02", 1.2)), "brick": (("bf:rock_falling_08", .9), ("qi:Stone", 1.0)), "stool": (("c2:wood_01", .95), ("c2:wood_hit_03", .9)),
       "book": (("ken:bookPlace1", .9), ("ken:bookPlace3", .85)), "wrench": (("bf:metal_falling_02", 1.0), ("mech:clank1", 1.05)), "box": (("qi:Wood", .85), ("c1:wooden_03", .8)), "pot": (("ken:metalPot2", .95), ("ken:metalPot3", 1.0)), "fuel": (("c1:metal_05", .85), ("c1:metal_04", .8))}
for n, v in hit.items():
    for i, (a, p) in enumerate(v): save(f"drop_{n}_{i}", room(cut(a, 0, 1.2, p, 50), .7, .13), .19)
save("glass", room(mix(1.5, (cut("f:glass-break/glass_breaking.wav"), 0, 0), (cut("bf:glass_falling_02"), .16, -8)), .6, .10), like="glass")
save("clank_0", room(cut("c1:metal_12"), .8, .14)); save("clank_1", room(cut("ken:metalPot1", 0, None, .8), .8, .14)); save("thud", room(cut("qi:Stone", 0, .4, .85), .4, .1))
save("rustle", cut("ken:cloth2", 0, .42)); save("click", cut("c2:switch_01")); save("torch", cut("c2:switch_02"), .10); save("paper", cut("c1:paper_02", 0, .5), .08)
# --- Дела руками ----------------------------------------------------------------
save("work_turn", room(mix(.7, (cut("mech:squeakyclick2", .02, .5, .85), 0, 0), (cut("ken:creak2", .30, .45, .7), .02, -7)), .5, .12), .08)
save("work_pull", room(mix(1.0, (cut("mech:mechanical1"), 0, 0), (cut("c1:metal_08", 0, .5, .75), .28, -6)), .8, .16), .17); save("work_pump", room(mix(.7, (cut("lp:pump_01", .2, .45, .8, 60, 0, .03, .15), 0, 0), (cut("mech:clank1", .15, .4, .8), .02, -9)), .5, .12), .12)
save("work_crank", room(mix(.6, (cut("mech:rattle1", .05, .45, .8), 0, 0), (cut("lp:machine_08", .3, .4, .7, 40, 900, .05, .2), 0, -4)), .5, .12), .13); save("work_pour", mix(1.1, (cut("c2:loop_water_01", .5, 1.0, .72, 120, 0, .08, .3), 0, 0), (cut("c1:toilet_02", .4, .9, .8, 200, 0, .1, .3), 0, -8)), .09)
save("work_done", room(mix(.6, (cut("ken:metalLatch", 0, None, .8), 0, 0), (cut("c1:metal_08", 0, .3, .9, 60, 1500), 0, -7)), .5, .12), .12); save("work_thread", cut("c1:paper_03", 0, .5, .8), .05)
# --- Железо, ток, механизмы ----------------------------------------------------
save("latch", room(mix(1.2, (cut("mech:mechanical1"), 0, 0), (cut("c1:metal_07", 0, .7, .75), .32, -4)), 1.2, .22), like="latch")
save("slam", room(mix(1.4, (cut("c1:slam_03", 0, .56, .75), 0, 0), (cut("mw:metal_slam_01", 0, .5, .75), .0, -3), (cut("c1:metal_07", 0, .7, .65), .01, -3)), 1.6, .30, 2600))
save("breaker", room(mix(1.0, (cut("f:sfx-circuit-breaker/x/**/*on*"), 0, 0), (cut("c1:metal_08", 0, .5, .7), .02, -7)), .8, .14)); buzz = cut("f:electric-buzz/buzz_0.ogg")
save("shock", mix(1.1, (buzz, 0, 0), (cut("c2:hit_02", 0, .4), 0, -2), (cut("bf:glass_hit_02", 0, .3), .02, -14))); save("spark", mix(.5, (cut("f:electric-buzz/buzz_0.ogg", .25, .22, 1.15), 0, 0), (cut("f:electric-buzz/buzz_0.ogg", .6, .10, 1.3), .30, -5)))
save("gate", room(cut("f:old-elevator-door/old_elevator_door.mp3", .2, 2.6, .8), 1.2, .2)); save("door", room(mix(1.4, (cut("c1:door_01", .4, 1.2, .85), 0, 0)), .6, .15))
save("creak_0", room(cut("c1:door_02", .1, 1.6, .7), 1.0, .2)); save("creak_1", room(cut("f:tree-creaking/tree_creak.flac", .1, 2.2, .85), 1.0, .2)); 
for i, a in enumerate(("bf:breaking_02", "bf:breaking_03", "c2:wood_03")): save(f"crack_{i}", cut(a, 0, .6))
bell = cut("f:doorbell-ring/doorbell-old-tring.ogg", 0, 1.25, .92, 200, 6500, .004, .28); save("phone", np.r_[room(bell, .6, .16)[:int(1.6 * R)], np.zeros(int(1.3 * R))][:int(2.9 * R)], db=-1, looped=True)
kn = lambda p, db: mix(.5, (cut("c2:wood_hit_02", 0, .35, p), 0, db), (cut("c1:metal_08", 0, .35, p * .7, 50, 900), 0, db - 5))
save("knock_0", room(mix(1.5, (kn(.95, 0), 0, 0), (kn(.99, 0), .36, -1), (kn(.93, 0), .70, 1)), 1.0, .22)); save("knock_1", room(mix(2.0, (kn(.88, 0), 0, 0), (kn(.92, 0), .22, -1), (kn(.86, 0), .43, 0), (kn(.84, 0), .95, 3)), 1.0, .24))
for i, p in enumerate((.62, .66, .60)): save(f"glassknock_{i}", mix(.45, (cut("bf:glass_hit_01", 0, .28, p), 0, 0), (cut("c2:wood_04", 0, .2, .8, 0, 1200), 0, -3)))
# --- Погода и гул ---------------------------------------------------------------
storm = "f:storm-arwen-2022/storm_arwen_2022.flac"; rain = "f:rain-loopable/x/**/3.ogg"
save("wind", loop(cut(storm, 48, 27, 1, 45, 0, .01, .01), 24, 2.5), looped=True); save("night", loop(cut(storm, 100, 27, .7, 30, 160, .01, .01) + .35 * np.resize(cut("lp:ambient_01", 0, 8, .8, 30, 300), int(27 / .7 * R) + 2)[:len(cut(storm, 100, 27, .7, 30, 160, .01, .01))], 24, 3), looped=True)
save("downpour", loop(cut(rain, 1, 18, 1, 60, 0, .01, .01), 14, 2), looped=True); save("rain", loop(cut("f:amb-rain-loop-1/amb_rain_loop_1.wav", 1, 15, 1, 250, 0, .01, .01), 11, 2), looped=True)
th = "f:rain-long-thunder/rain-thunder.ogg"; save("thunder_0", cut(th, 21.35, 10.5, .95, 28, 0, .004, 3.0)); save("thunder_1", mix(9, (cut(th, 23.2, 7.5, .78, 28, 420, .7, 3.0), 0, 0), (cut("c2:thunder_01", 0, 5, .8, 28, 300, .3, 1.5), .8, -5)))
save("drip", loop(cut("f:dripping-water-loop/atmosbasement.mp3_.flac", .5, 18, 1, 120, 0, .01, .01), 15, 1.5), looped=True); save("water", loop(cut("c2:loop_water_03", 0, None, 1, 60, 0, .01, .01), 8, 1), looped=True)
save("generator", loop(cut("f:steamboat-engine-sound/steamboat_engine.wav", .1, 7, 1, 45, 0, .01, .01) , 5.6, .7), looped=True)
eng = cut("f:engine-sounds2/engine_sound_1.mp3", 2, 14, 1, 35, 0, .01, .01); hw = cut("c2:loop_highway", 1, 14, .8, 60, 900, .01, .01); n = min(len(eng), len(hw)); save("engine", loop(eng[:n] + .28 * hw[:n], 11, 1.5), looped=True)
lift = cut("c2:loop_machine_02", 0, None, .62, 50, 3500, .01, .01); save("lift", loop(lift + .5 * np.resize(cut("lp:rolling", 0, None, .6, 40, 700, .1, .1), len(lift)), 12, 2), looped=True); save("steam", loop(cut("lp:water_flowing", 0, None, .9, 900, 0, .01, .01), 5, .5), looped=True)
# --- Живое ------------------------------------------------------------------------
hb = load("f:heartbeat-single-sound/heartbeat.mp3_.flac"); save("heart", np.r_[cut("f:heartbeat-single-sound/heartbeat.mp3_.flac", .06, .82, 1, 30, 400, .01, .2), np.zeros(R)][:int(.86 * R)], looped=True)
save("breath", mix(2.6, (cut("nh:h_breath", 0, None, .9, 200, 7000, .05, .3), 0, 0), (cut("f:ghost-breath/ghostbreath.flac", .2, 2.4, .95, 100, 0, .1, .4), 0, -5))); rat = "f:squeaky-rat/x/**/*%s*.flac"
save("squeak", mix(.75, (cut(rat % "Pain", 0, None, 1.1), 0, 0), (cut(rat % "Death", 0, None, 1.15), .2, -3))); save("scurry", cut("c1:other_01", .05, .5, 1.1, 400))
sh = "f:female-high-pitched-scream-sfx/screams_0.ogg"; hs = "f:horror-scream1/scream_horror1_0.mp3"
for i, (a, b, c, p) in enumerate((("cr:scream_01", "mon:Demon Growl", .05, .80), ("cr:scream_02", "nh:d_roar", 1.80, .74), ("cr:monster_01", "mon:Beast Growl 5", 3.45, .70))): save(f"scream_{i}", room(np.tanh(mix(2.0, (cut(a, 0, None, .82), 0, 0), (cut(b, 0, 1.9, .9, 60, 0, .01, .4), 0, -1), (cut(sh, c, .75, p, 300, 0, .01, .2), .02, -3), (cut(hs, .95, 1.2, 1, 100, 0, .02, .6), 0, -8)) * .8), 1.6, .24, 3500))
save("shriek", room(cut(hs, .55, 1.6, 1.05, 200, 0, .15, .5), 1.2, .2)); save("growl", room(mix(2.4, (cut("mon:Beast Growl 2", 0, None, .82), 0, 0), (cut("nh:d_near", 0, 2.2, .8), .05, -6)), .9, .16))
save("deep", room(mix(8, (cut("f:cc0-deep-monster-roar/monster_roar.wav", 0, None, .85, 25, 0, .05, 1.0), 0, 0), (cut("mon:Demon Growl", 0, None, .6, 30, 700, .3, 1.5), .4, -7)), 2.5, .35, 1500))
save("laugh_0", room(cut("nh:d_laugh", 0, None, .85), 1.6, .3)); save("laugh_1", room(cut("nh:d_laugh", .2, None, .72), 1.6, .3)); bug = [cut("cr:bug_0%d" % i, 0, None, p) for i, p in ((1, .7), (2, .6), (4, .75))]
save("chitter", room(mix(1.3, (bug[0], 0, 0), (cut("c1:other_01", .1, .5, .8, 300), .15, -4), (bug[2], .55, -3)), .8, .16)); save("hiss", room(mix(1.5, (cut("mon:Yucky Beast 3", 0, None, .8, 300), 0, 0), (cut("cr:monster_02", 0, None, .7), .05, -4), (cut("lp:water_flowing", 0, 1.0, .8, 1500, 0, .05, .8), 0, -9)), .9, .18))
save("wail", room(mix(2.6, (cut("mon:Dieing pixie", 0, None, .55, 200, 0, .02, .5), 0, 0), (cut("cr:scream_02", 0, None, .62), .03, -2), (cut("nh:d_roar", 0, 2.2, 1.1), 0, -5)), 1.6, .3, 3500))
hum = "f:ghostly-humming/ghostly_humming.ogg"; save("song", room(cut(hum, 0, 26, .84, 70, 0, .05, .8), 1.8, .28, 1500)); save("sob", room(cut(hum, 18.6, 4.4, 1.12, 120, 0, .1, .8), 1.8, .4, 2200)); save("under", mix(4, (cut("mon:Beast Growl 4", 0, None, .6, 28, 260, .5, 1.2), 0, 0)))
save("sting", room(mix(4.5, (cut("c1:slam_03", 0, None, .42, 28), 0, 0), (cut("imp:bong1", 0, None, .38), 0, -5), (cut("c1:gong_02", 0, None, .5), .01, -5), (cut(hs, .8, 2.4, .6, 60, 1800, .02, 1.6), 0, -11)), 2.6, .35, 1800))
print("собрано", len(done)); print("; ".join("%s %.1fс %.2f/%.2f" % d for d in done))
