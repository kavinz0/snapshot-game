#!/usr/bin/env python3
"""Synthesises every sound in the game (standard library only). Run: python3 tools/make_audio.py"""
import array, math, os, random, wave

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
SR = 32000
R = random.Random(7)


def buf(seconds): return [0.0] * int(SR * seconds)


def add(b, at, seconds, fn, gain=1.0):
    i0 = int(at * SR)
    for i in range(int(seconds * SR)):
        if i0 + i >= len(b): break
        b[i0 + i] += fn(i / SR) * gain


def env(t, attack, decay): return min(t / attack, 1.0) * math.exp(-max(t - attack, 0) / decay)


def click(tone, decay, bright=0.6):
    """A small mechanical tick: filtered noise over a short pitched body."""
    state = [0.0]
    def f(t):
        state[0] += (R.uniform(-1, 1) - state[0]) * bright
        return (state[0] * 0.8 + math.sin(math.tau * tone * t) * 0.5) * env(t, 0.0006, decay)
    return f


def bell(freq, decay, partials=((1, 1), (2.01, 0.35), (3.02, 0.12))):
    return lambda t: sum(a * math.sin(math.tau * freq * p * t) * math.exp(-t * p / decay) for p, a in partials) * min(t / 0.004, 1)


def save(name, b, peak=0.8, loop=False):
    m = max(abs(x) for x in b) or 1
    if not loop:  # no click at the tail
        n = min(400, len(b))
        for i in range(n): b[-1 - i] *= i / n
    data = array.array("h", (int(max(-1, min(1, x / m * peak)) * 32767) for x in b))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data.tobytes())
    print(f"{name:12s} {len(b)/SR:5.2f}s")


b = buf(0.34)  # shutter: mirror up, curtain, mirror down
add(b, 0.000, 0.05, click(190, 0.010, 0.75)); add(b, 0.012, 0.05, click(1250, 0.005, 0.95), 0.55)
add(b, 0.075, 0.06, click(260, 0.012, 0.60), 0.85); add(b, 0.088, 0.09, click(120, 0.024, 0.30), 0.9)
add(b, 0.13, 0.16, lambda t: R.uniform(-1, 1) * 0.05 * math.exp(-t / 0.05))
save("shutter", b, 0.9)
b = buf(0.12); add(b, 0, 0.1, click(320, 0.008, 0.5)); save("empty", b, 0.45)
b = buf(0.26); add(b, 0, 0.07, bell(2350, 0.05)); add(b, 0.095, 0.10, bell(2350, 0.06)); save("focus_lock", b, 0.32)
b = buf(0.10); add(b, 0, 0.09, bell(420, 0.03)); save("focus_miss", b, 0.4)
def cloth(t):
    s = cloth.s = cloth.s + (R.uniform(-1, 1) - cloth.s) * 0.16
    return s * math.sin(math.pi * min(t / 0.2, 1)) ** 1.5
cloth.s = 0.0
b = buf(0.24); add(b, 0, 0.2, cloth); add(b, 0.15, 0.05, click(480, 0.006, 0.6), 0.25); save("raise", b, 0.4)
b = buf(0.20); add(b, 0, 0.18, cloth); save("lower", b, 0.3)
b = buf(0.03); add(b, 0, 0.028, click(1800, 0.003, 0.9)); save("zoom_tick", b, 0.22)
b = buf(0.05); add(b, 0, 0.045, click(900, 0.006, 0.7)); save("toggle", b, 0.35)
b = buf(0.9)  # objective done: rising fifth
add(b, 0, 0.8, bell(659.3, 0.30), 0.8); add(b, 0.085, 0.8, bell(987.8, 0.38)); save("objective", b, 0.55)
b = buf(0.35); add(b, 0, 0.3, bell(587.3, 0.10)); save("count", b, 0.42)
b = buf(1.2)
for f, g in ((587.3, .7), (880, .8), (1174.7, .6)): add(b, 0, 1.1, bell(f, 0.42), g)
save("go", b, 0.6)
b = buf(0.14); add(b, 0, 0.12, bell(1046.5, 0.035)); save("tick", b, 0.4)
b = buf(1.7)
for i, f in enumerate((880, 698.5, 587.3)): add(b, i * 0.13, 1.4, bell(f, 0.55), 0.8)
save("time_up", b, 0.6)

# Ambience: wind, lapping water and sparse birds, 16 s, cross-faded into a seamless loop.
L, X = 16.0, 2.0
b = buf(L + X)
lo = lo2 = hi = 0.0
for i in range(len(b)):
    t = i / SR; n = R.uniform(-1, 1)
    lo += (n - lo) * 0.012; lo2 += (lo - lo2) * 0.05; hi += (n - hi) * 0.25
    gust = 0.55 + 0.45 * math.sin(math.tau * t / 8.0) * math.sin(math.tau * t / 16.0 + 1)
    lap = max(0, math.sin(math.tau * t / 3.2)) ** 3
    b[i] = lo2 * 5.0 * gust + (hi - lo) * 0.016 * gust + (hi - lo) * 0.02 * lap
def chirp(f0, f1, dur, wob):
    return lambda t: math.sin(math.tau * (f0 * t + (f1 - f0) * t * t / (2 * dur)) + wob * math.sin(math.tau * 38 * t)) * math.sin(math.pi * min(t / dur, 1)) ** 2
for k in range(15):
    at = R.uniform(0.3, L - 1.6); f = R.choice((2700, 3200, 3900, 4400)); g = R.uniform(0.012, 0.045)
    for j in range(R.randint(2, 5)):
        d = R.uniform(0.06, 0.13); add(b, at + j * R.uniform(0.13, 0.19), d, chirp(f, f * R.uniform(0.8, 1.3), d, R.uniform(0, 1.6)), g)
n = int(X * SR); body = b[: int(L * SR)]
for i in range(n):
    k = i / n; body[i] = body[i] * math.sqrt(k) + b[int(L * SR) + i] * math.sqrt(1 - k)
save("ambience", body, 0.5, loop=True)


# Editing: feedback clicks, then three music layers that start together. The screen fades the
# second and third in as time runs out, so the tension follows the clock on every device.
b = buf(0.07); add(b, 0, 0.06, click(620, 0.009, 0.45)); save("select", b, 0.3)
b = buf(0.5)
for i, f in enumerate((880, 1174.7, 1396.9)): add(b, i * 0.035, 0.4, bell(f, 0.12), 0.8 - i * 0.15)
save("preset", b, 0.32)
b = buf(1.6)
for i, f in enumerate((587.3, 880, 1174.7, 1760)): add(b, i * 0.055, 1.4, bell(f, 0.5), 0.8)
add(b, 0, 0.05, click(190, 0.010, 0.75), 1.2)
save("submit", b, 0.6)

L = 8.0
def whole(f): return round(f * L) / L  # whole cycles per loop, so the seam is silent
b = buf(L)
notes = [(whole(f), g, k) for f, g, k in ((73.4, .55, 1), (146.8, .8, 2), (220, .55, 3), (261.6, .32, 1), (349.2, .30, 2), (440, .16, 3))]
for i in range(len(b)):
    t = i / SR
    b[i] = sum(g * (0.62 + 0.38 * math.sin(math.tau * k * t / L + k)) * (math.sin(math.tau * f * t) + 0.3 * math.sin(math.tau * 2 * f * t) + 0.35 * math.sin(math.tau * (f + 1 / L * k) * t)) for f, g, k in notes)
save("edit_calm", b, 0.5, loop=True)
b = buf(2.0)  # 120 beats a minute
for k in range(4):
    add(b, k * 0.5, 0.3, lambda t: math.sin(math.tau * (62 * t + 1.6 * (1 - math.exp(-t * 30)))) * env(t, 0.004, 0.085), 1.0)
    add(b, k * 0.5 + 0.25, 0.05, click(2400, 0.006, 0.9), 0.16)
save("edit_pulse", b, 0.55, loop=True)
b = buf(2.0)
for k in range(16):
    add(b, k * 0.125, 0.1, bell((587.3, 880, 698.5, 880)[k % 4], 0.045), 0.7 if k % 4 == 0 else 0.42)
save("edit_rush", b, 0.32, loop=True)
b = buf(0.55); add(b, 0, 0.5, bell(523.25, 0.16)); add(b, 0.0, 0.05, click(900, 0.004, 0.9), 0.25); save("score", b, 0.5)
b = buf(2.6)  # result: a warm chord that opens up
for i, f in enumerate((261.63, 392.0, 523.25, 659.25, 783.99)): add(b, i * 0.07, 2.2, bell(f, 0.75), 0.5 - i * 0.04)
save("result", b, 0.6)
b = buf(0.7)  # notice: "one minute left", two soft falling notes
for i, f in enumerate((783.99, 587.33)): add(b, i * 0.13, 0.5, bell(f, 0.2), 0.45)
save("notice", b, 0.45)
# Subjects that everybody is after, and the disruption.
b = buf(0.5)  # closed: a soft falling pair with a shutter's tick
add(b, 0, 0.05, click(700, 0.006, 0.6), 0.5); add(b, 0.02, 0.4, bell(493.88, 0.12), 0.6); add(b, 0.11, 0.35, bell(369.99, 0.14), 0.6); save("closed", b, 0.4)
b = buf(0.6)  # open: the same pair rising
add(b, 0, 0.4, bell(739.99, 0.14), 0.5); add(b, 0.10, 0.45, bell(1108.73, 0.18), 0.5); save("open", b, 0.34)
b = buf(1.1)  # shared: the objective sound with a third voice, so it is told apart from one's own
for i, f in enumerate((659.3, 830.6, 987.8, 1318.5)): add(b, i * 0.075, 0.9, bell(f, 0.32), 0.7 - i * 0.06)
save("shared", b, 0.55)
b = buf(0.9)  # jammed: a camera that loses its signal
hold = [0.0, 0.0]
def static(t):
    if int(t * 900) != hold[0]: hold[0] = int(t * 900); hold[1] = R.uniform(-1, 1)
    return (hold[1] * 0.5 + math.sin(math.tau * (190 - 90 * t) * t) * 0.6) * min(t / 0.004, 1) * math.exp(-t / 0.22)
add(b, 0, 0.85, static); save("jammed", b, 0.42)
b = buf(0.4)  # ready: two quick ticks and a clear note
add(b, 0, 0.05, click(900, 0.006, 0.7), 0.5); add(b, 0.07, 0.05, click(1300, 0.006, 0.7), 0.5); add(b, 0.13, 0.26, bell(1174.7, 0.08), 0.6); save("ready", b, 0.36)


# Steps, two takes for each surface. A step is a heel, then the sole; what lies on the ground answers.
def body(freq, decay):  # the dull weight of a boot
    return lambda t: math.sin(math.tau * freq * (1 - 0.35 * min(t / 0.04, 1)) * t) * env(t, 0.003, decay)
def hiss(low, high, attack, decay):  # noise between two shades of dark
    s = [0.0, 0.0]
    def f(t):
        n = R.uniform(-1, 1)
        s[0] += (n - s[0]) * high; s[1] += (s[0] - s[1]) * low
        return (s[0] - s[1]) * env(t, attack, decay)
    return f
def grit(b, at, over, many, tone, gain):  # small stones that move
    for _ in range(many):
        add(b, at + R.uniform(0, over), 0.02, click(tone * R.uniform(0.7, 1.5), 0.0025, 0.9), gain * R.uniform(0.3, 1))
for take in (1, 2):
    v = 1 + (take - 1.5) * 0.14  # the second one a little higher and later
    roll = 0.055 * v
    b = buf(0.24); add(b, 0, 0.12, body(70 * v, 0.030), 0.55); add(b, 0, 0.16, hiss(0.05, 0.35, 0.012, 0.045), 0.9); add(b, roll, 0.15, hiss(0.06, 0.45, 0.02, 0.04), 0.6); save(f"step_grass_{take}", b, 0.42)
    b = buf(0.20); add(b, 0, 0.12, body(82 * v, 0.032), 0.9); add(b, 0, 0.12, hiss(0.04, 0.22, 0.004, 0.028), 0.9); add(b, roll, 0.1, hiss(0.05, 0.25, 0.008, 0.02), 0.45); save(f"step_dirt_{take}", b, 0.46)
    b = buf(0.26); add(b, 0, 0.1, body(90 * v, 0.022), 0.45); add(b, 0, 0.2, hiss(0.12, 0.7, 0.006, 0.05), 0.35); grit(b, 0, 0.15, 26, 2100 * v, 0.5); save(f"step_gravel_{take}", b, 0.44)
    b = buf(0.24); add(b, 0, 0.2, body(128 * v, 0.055), 1.0); add(b, 0, 0.08, click(410 * v, 0.012, 0.35), 0.5); add(b, roll, 0.12, body(171 * v, 0.030), 0.4); save(f"step_wood_{take}", b, 0.5)
    b = buf(0.16); add(b, 0, 0.08, body(105 * v, 0.016), 0.6); add(b, 0, 0.06, click(760 * v, 0.006, 0.6), 0.6); add(b, roll, 0.07, hiss(0.1, 0.5, 0.004, 0.014), 0.4); save(f"step_concrete_{take}", b, 0.42)
    b = buf(0.17); add(b, 0, 0.08, body(118 * v, 0.014), 0.5); add(b, 0, 0.06, click(1180 * v, 0.007, 0.7), 0.6); add(b, roll, 0.05, click(900 * v, 0.005, 0.7), 0.3); save(f"step_stone_{take}", b, 0.42)
    b = buf(0.28); add(b, 0, 0.1, body(62 * v, 0.030), 0.5); add(b, 0, 0.24, hiss(0.10, 0.55, 0.03, 0.055), 0.7); save(f"step_sand_{take}", b, 0.36)
    b = buf(0.42); add(b, 0, 0.12, body(75 * v, 0.030), 0.4); add(b, 0, 0.36, hiss(0.03, 0.30, 0.02, 0.085), 1.0)
    for _ in range(7): add(b, R.uniform(0.03, 0.22), 0.07, chirp(R.uniform(500, 900) * v, R.uniform(1000, 1600) * v, 0.05, 0), 0.10)
    save(f"step_wet_{take}", b, 0.46)
