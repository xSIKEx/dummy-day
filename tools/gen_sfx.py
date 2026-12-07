#!/usr/bin/env python3
"""Synthesizes every Dummy Day sound effect into assets/sfx/*.wav (22.05 kHz, mono, 16-bit).
Pure standard library. Run from the project root:  python3 tools/gen_sfx.py
Same recipes as the web build (filtered noise plus oscillators), rendered once to files."""
import math, os, random, struct, wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sfx")
os.makedirs(OUT, exist_ok=True)
J = lambda: 0.9 + random.random() * 0.2


def coeffs(kind, f, q):
    w0 = 2 * math.pi * min(max(f, 20), SR * 0.45) / SR
    a = math.sin(w0) / (2 * q); c = math.cos(w0)
    if kind == "lowpass": b0, b1, b2 = (1 - c) / 2, 1 - c, (1 - c) / 2
    elif kind == "highpass": b0, b1, b2 = (1 + c) / 2, -(1 + c), (1 + c) / 2
    else: b0, b1, b2 = a, 0.0, -a
    a0 = 1 + a
    return b0 / a0, b1 / a0, b2 / a0, (-2 * c) / a0, (1 - a) / a0


def env(i, n, vol):
    att = min(1.0, i / 44.0)                       # 2 ms attack, no click
    return att * vol * (0.0001 / vol) ** (i / n)


def noise(d, kind, f0, f1, vol, q=0.8, delay=0.0):
    n = int(d * SR); out = [0.0] * n; x1 = x2 = y1 = y2 = 0.0
    b0 = b1 = b2 = a1 = a2 = 0.0
    for i in range(n):
        if i % 32 == 0:
            f = f0 * (f1 / f0) ** (i / n) if f1 != f0 else f0
            b0, b1, b2, a1, a2 = coeffs(kind, f, q)
        x = random.uniform(-1, 1)
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        out[i] = y * env(i, n, vol)
    return delay, out


def osc(kind, f0, f1, d, vol, delay=0.0):
    n = int(d * SR); out = [0.0] * n; ph = 0.0
    for i in range(n):
        f = f0 * (f1 / f0) ** (i / n) if f1 != f0 else f0
        ph = (ph + f / SR) % 1.0
        if kind == "sine": s = math.sin(2 * math.pi * ph)
        elif kind == "triangle": s = 4 * abs(ph - 0.5) - 1
        elif kind == "square": s = 1.0 if ph < 0.5 else -1.0
        else: s = 2 * ph - 1
        out[i] = s * env(i, n, vol)
    return delay, out


def save(name, parts):
    total = max(int(dl * SR) + len(o) for dl, o in parts)
    mix = [0.0] * total
    for dl, o in parts:
        st = int(dl * SR)
        for i, v in enumerate(o): mix[st + i] += v
    pcm = bytearray()
    for v in mix: pcm += struct.pack("<h", int(math.tanh(v * 0.9) * 32000))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(bytes(pcm))


N, O = noise, osc
# name: (variants, builder)
SFX = {
 "whoosh": (2, lambda: [N(.16, "bandpass", 700, 250, .22, 1.2)]),
 "slap": (3, lambda: [N(.07, "bandpass", 2300 * J(), 900, .55, 1.2), O("sine", 170, 60, .12, .5)]),
 "pan": (2, lambda: [O("triangle", 640 * J(), 580, .4, .26), O("square", 1280, 1120, .18, .05), N(.05, "highpass", 3200, 3200, .3), O("sine", 140, 55, .11, .45)]),
 "bat": (2, lambda: [N(.06, "bandpass", 1200 * J(), 500, .6, 1.2), O("triangle", 320, 200, .12, .25), O("sine", 120, 50, .12, .55)]),
 "pistol": (3, lambda: [N(.1, "highpass", 1800, 800, .75, .7), O("sine", 230 * J(), 60, .13, .75), N(.38, "lowpass", 1600, 180, .2)]),
 "ak": (3, lambda: [N(.13, "highpass", 1300 * J(), 500, .85, .7), O("sine", 150 * J(), 42, .15, .85), N(.32, "lowpass", 2600, 180, .22, .7)]),
 "smg": (3, lambda: [N(.08, "highpass", 1600 * J(), 700, .6, .7), O("sine", 180 * J(), 60, .09, .5)]),
 "shotgun": (2, lambda: [N(.18, "lowpass", 3000, 300, .95), O("sine", 110 * J(), 35, .25, .9), N(.5, "lowpass", 1200, 120, .3, .7)]),
 "pump": (1, lambda: [N(.05, "bandpass", 1400, 1400, .45, 3), N(.06, "bandpass", 900, 900, .45, 3, .1)]),
 "sniper": (1, lambda: [N(.09, "highpass", 2200, 900, 1, .6), O("sine", 160, 30, .35, 1), N(1.4, "lowpass", 900, 80, .45, .7, .08), N(.05, "bandpass", 2400, 2400, .3, 1, .7), N(.05, "bandpass", 1600, 1600, .3, 1, .85)]),
 "minigun": (3, lambda: [N(.05, "highpass", 1500 * J(), 900, .45, .7), O("sine", 140, 70, .05, .35)]),
 "spin_0": (1, lambda: [O("sawtooth", 90, 92, .09, .08)]),
 "spin_1": (1, lambda: [O("sawtooth", 170, 174, .09, .12)]),
 "spin_2": (1, lambda: [O("sawtooth", 240, 246, .09, .16)]),
 "taser": (1, lambda: [N(.03, "highpass", 4000, 4000, .4), O("square", 900, 600, .05, .05)]),
 "zap": (3, lambda: [O("square", 60 + random.random() * 40, 50, .1, .08), N(.08, "bandpass", 5000, 3000, .2, 4)]),
 "bullethit": (3, lambda: [N(.05, "bandpass", 1400 * J(), 700, .22, 1), O("sine", 120, 70, .07, .2)]),
 "fuse": (1, lambda: [N(.05, "highpass", 4000, 4000, .2), N(.05, "highpass", 4500, 4500, .18, 1, .09)]),
 "cracker": (1, lambda: [N(.22, "bandpass", 3600, 800, .8)] + [N(.03, "highpass", 2600, 2600, .55, 1, i * .045) for i in range(5)]),
 "explosion_s": (1, lambda: expl(.4)),
 "explosion_m": (1, lambda: expl(.8)),
 "explosion_l": (1, lambda: expl(1.4)),
 "nuke": (1, lambda: [N(.35, "highpass", 1200, 400, .9), N(3.6, "lowpass", 1000, 40, 1), O("sine", 58, 15, 4, 1), N(1.2, "lowpass", 3200, 200, .8), N(4.2, "lowpass", 260, 30, .6, .8, .5), O("sine", 38, 14, 3, .7, .7)]),
 "launch": (1, lambda: [N(.95, "bandpass", 450, 2400, .5, 1.4), O("sawtooth", 85, 170, .95, .1)]),
 "whistle": (1, lambda: [O("sine", 2000, 320, 1.0, .1), O("sine", 2060, 330, 1.0, .05)]),
 "thud_s": (3, lambda: [N(.09, "lowpass", 900, 200, .5), O("sine", 150 * J(), 45, .16, .5)]),
 "thud_b": (3, lambda: [N(.09, "lowpass", 900, 200, .85), O("sine", 110 * J(), 45, .16, .7)]),
 "anvil": (1, lambda: [O("triangle", 190, 125, .55, .35), O("square", 380, 340, .22, .08), N(.06, "highpass", 2600, 2600, .4), O("sine", 72, 34, .22, .7)]),
 "coin": (1, lambda: [O("triangle", 1568, 1568, .09, .16), O("sine", 2349, 2349, .16, .12, .045), N(.02, "highpass", 6000, 6000, .05)]),
 "cash": (1, lambda: cash()),
 "ko": (1, lambda: [O("sawtooth", 300, 70, .5, .15), N(.2, "lowpass", 700, 150, .6)]),
 "revive": (1, lambda: [O("triangle", 380, 900, .25, .1)]),
 "clunk_s": (2, lambda: [N(.07, "lowpass", 650, 180, .3), O("sine", 160, 50, .1, .25)]),
 "clunk_b": (2, lambda: [N(.07, "lowpass", 900, 180, .5), O("sine", 120, 50, .1, .4)]),
 "pin": (1, lambda: [N(.03, "highpass", 5000, 5000, .3), O("triangle", 2400, 2400, .06, .08, .05)]),
 "bounce": (2, lambda: [O("triangle", 700 * J(), 500, .05, .1)]),
 "reload_start": (1, lambda: [N(.04, "bandpass", 2200, 2200, .35, 3)]),
 "reload_end": (1, lambda: [N(.04, "bandpass", 1500, 1500, .4, 3), N(.05, "bandpass", 2600, 2600, .35, 3, .08)]),
 "headshot": (1, lambda: [O("triangle", 1400, 1400, .08, .12)]),
}


def expl(s):
    return [N(.5 + s * 1.1, "lowpass", 2800, 110, .95), O("sine", 95, 26, .5 + s * .8, .95), N(.2, "highpass", 1500, 600, .5), N(.9 + s, "lowpass", 600, 60, .35, .8, .15)]


def cash():
    p = []
    for i in range(7):
        f = 1400 + random.random() * 1400
        p += [O("triangle", f, f, .08, .12, i * .055), O("sine", f * 1.5, f * 1.5, .12, .06, i * .055 + .02)]
    return p + [N(.06, "bandpass", 3000, 3000, .35, 2, .38), O("sine", 2093, 2093, .5, .18, .42), O("sine", 2637, 2637, .5, .12, .42), O("sine", 3136, 3136, .6, .1, .46)]


if __name__ == "__main__":
    random.seed(7)
    for name, (n, build) in SFX.items():
        for k in range(n):
            save("%s_%d" % (name, k), build())
        print("ok", name, n)
