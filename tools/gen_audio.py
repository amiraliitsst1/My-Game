#!/usr/bin/env python3
"""Synthesize the engine / tyre / crash / overtake sounds as 16-bit mono WAV files.

No recorded samples are used, so every sound is original and license free.
Outputs: assets/audio/*.wav
"""
import math
import os
import random
import struct
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
os.makedirs(OUT, exist_ok=True)
SR = 22050


def write_wav(name, samples):
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32000)) for s in samples)
        w.writeframes(data)
    print(f"{name}: {len(samples) / SR:.2f}s")


def loop_crossfade(samples, fade_s=0.08):
    """Make a seamless loop by cross-fading the tail into the head."""
    n = len(samples)
    f = int(fade_s * SR)
    out = list(samples)
    for i in range(f):
        a = i / f
        out[i] = samples[i] * a + samples[n - f + i] * (1.0 - a)
    return out[: n - f]


def gen_engine():
    # Base 40 Hz 4-cylinder-like throb. 2.0 s loop -> all partials on a 0.5 Hz grid.
    dur = 2.0
    n = int(SR * dur)
    rnd = random.Random(3)
    samples = []
    partials = [
        (40, 0.50), (80, 0.42), (120, 0.26), (160, 0.20), (200, 0.14),
        (240, 0.10), (320, 0.09), (400, 0.06), (480, 0.05), (600, 0.045),
        (800, 0.035), (1000, 0.025), (1250, 0.02), (1600, 0.012),
    ]
    lp = 0.0
    for i in range(n):
        t = i / SR
        # Fire pulse: sharp pulse once per cycle + softer secondary pulse.
        cycle = (t * 40.0) % 1.0
        fire = 0.62 + 0.38 * (1.0 if cycle < 0.5 else 0.72)
        fire *= 1.0 + 0.03 * math.sin(2 * math.pi * 3.0 * t)
        v = 0.0
        for f, a in partials:
            ph = 2 * math.pi * f * t * (1.0 + 0.004 * math.sin(2 * math.pi * 2.0 * t))
            v += a * math.sin(ph)
        v *= fire
        # Intake / mechanical noise, low-passed.
        nz = rnd.uniform(-1, 1)
        lp = lp * 0.86 + nz * 0.14
        v += lp * 0.42 * (0.7 + 0.3 * math.sin(2 * math.pi * 40.0 * t))
        samples.append(v * 0.42)
    samples = loop_crossfade(samples)
    write_wav("engine_loop.wav", samples)


def gen_tyre():
    dur = 2.0
    n = int(SR * dur)
    rnd = random.Random(5)
    samples = []
    lp1 = lp2 = 0.0
    for i in range(n):
        t = i / SR
        nz = rnd.uniform(-1, 1)
        lp1 = lp1 * 0.80 + nz * 0.20
        lp2 = lp2 * 0.55 + nz * 0.45
        rumble = math.sin(2 * math.pi * 22.0 * t) * 0.06 + math.sin(2 * math.pi * 33.0 * t) * 0.04
        swell = 0.85 + 0.15 * math.sin(2 * math.pi * 5.0 * t)
        v = (lp2 * 0.55 + lp1 * 0.5 + rumble) * swell
        samples.append(v * 0.5)
    samples = loop_crossfade(samples)
    write_wav("tire_loop.wav", samples)


def gen_overtake():
    dur = 0.9
    n = int(SR * dur)
    rnd = random.Random(9)
    samples = []
    bp = 0.0
    for i in range(n):
        t = i / SR
        # Whoosh envelope peaking around 0.22 s.
        env = math.exp(-((t - 0.22) / 0.16) ** 2)
        nz = rnd.uniform(-1, 1)
        bp = bp * 0.72 + nz * 0.28
        sweep = math.sin(2 * math.pi * (900 * t - 330 * t * t))
        v = bp * env * 0.9 + sweep * env * 0.10
        samples.append(v * 0.55)
    write_wav("overtake.wav", samples)


def gen_crash():
    dur = 1.6
    n = int(SR * dur)
    rnd = random.Random(13)
    samples = []
    bangs = [(0.0, 1.0, 55.0), (0.06, 0.72, 70.0), (0.14, 0.55, 90.0)]
    metal = [(173.0, 0.35, 6.0), (263.0, 0.28, 7.5), (419.0, 0.22, 9.0), (631.0, 0.18, 11.0),
             (887.0, 0.13, 13.0), (1231.0, 0.09, 16.0), (1687.0, 0.06, 20.0)]
    lp = 0.0
    for i in range(n):
        t = i / SR
        nz = rnd.uniform(-1, 1)
        lp = lp * 0.55 + nz * 0.45
        v = 0.0
        for start, amp, dec in bangs:
            if t >= start:
                dt = t - start
                v += amp * math.exp(-dec * dt) * (lp * 1.2 + math.sin(2 * math.pi * 48.0 * dt) * 0.9)
        for f, amp, dec in metal:
            v += amp * math.sin(2 * math.pi * f * t + 0.8 * math.sin(2 * math.pi * 13 * t)) * math.exp(-dec * t) * 0.55
        if t > 0.25:
            # Glass / debris hiss tail.
            v += rnd.uniform(-1, 1) * 0.20 * math.exp(-(t - 0.25) * 5.0)
        samples.append(v * 0.5)
    write_wav("crash.wav", samples)


def gen_click():
    dur = 0.12
    n = int(SR * dur)
    samples = []
    for i in range(n):
        t = i / SR
        v = math.sin(2 * math.pi * 880 * t) * math.exp(-t * 45) * 0.5
        v += math.sin(2 * math.pi * 1320 * t) * math.exp(-t * 60) * 0.25
        samples.append(v)
    write_wav("ui_click.wav", samples)


if __name__ == "__main__":
    gen_engine()
    gen_tyre()
    gen_overtake()
    gen_crash()
    gen_click()
