"""Synthesises every sound in the game from scratch.

Usage: python art/build_audio.py OUT_DIR [names...]
Needs numpy, scipy, ffmpeg and espeak-ng. No samples or recordings are used.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, resample, sosfilt

SR = 44100
rng = np.random.default_rng(8)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec):
    return rng.standard_normal(int(sec * SR))


def band(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "bandpass", fs=SR, output="sos"), x)


def low(x, hz, order=2):
    return sosfilt(butter(order, hz, "lowpass", fs=SR, output="sos"), x)


def sweep(x, lo0, hi0, lo1, hi1, blocks=24):
    """Time-varying band filter by crossfading fixed bands."""
    out, n = np.zeros_like(x), len(x)
    centre = np.linspace(0, 1, blocks)
    pos = np.arange(n) / n * (blocks - 1)
    for i, k in enumerate(centre):
        w = np.clip(1 - np.abs(pos - i), 0, 1)
        out += band(x, lo0 + (lo1 - lo0) * k, hi0 + (hi1 - hi0) * k) * w
    return out


def env(n, attack, decay):
    x = np.arange(n) / SR
    return np.minimum(1, x / max(attack, 1e-4)) * np.exp(-np.maximum(0, x - attack) / decay)


def room(x, sec=0.9, wet=0.25, tone=4200):
    ir = low(noise(sec) * np.exp(-t(sec) / (sec * 0.28)), tone)
    ir /= np.sqrt(np.sum(ir ** 2))
    tail = fftconvolve(np.concatenate([x, np.zeros(int(sec * SR))]), ir)[: len(x) + int(sec * SR)]
    dry = np.concatenate([x, np.zeros(int(sec * SR))])
    return dry * (1 - wet) + tail * wet


def air():
    x = sweep(noise(0.50), 300, 1100, 1500, 4200)
    return x * np.sin(np.pi * np.linspace(0, 1, len(x)) ** 0.6) ** 1.5


def water():
    x = sweep(noise(0.70), 180, 700, 500, 2600) * env(int(0.70 * SR), 0.13, 0.22)
    for _ in range(26):
        at, f = rng.uniform(0.10, 0.55), rng.uniform(500, 1900)
        k = t(0.05)
        drop = np.sin(2 * np.pi * (f * k + f * 5 * k ** 2)) * np.exp(-k / 0.012) * rng.uniform(0.05, 0.22)
        i = int(at * SR)
        x[i:i + len(k)] += drop[: len(x) - i]
    return x


def earth():
    k = t(0.75)
    x = np.sin(2 * np.pi * (46 * k + 30 * (1 - np.exp(-k * 22)) / 22)) * np.exp(-k / 0.13) * 1.2
    x += low(noise(0.75), 420) * np.exp(-k / 0.09) * 1.6
    for _ in range(34):
        i = int((0.04 + rng.exponential(0.16)) * SR)
        c = band(noise(0.014), 900, 5200) * np.exp(-t(0.014) / 0.003) * rng.uniform(0.15, 0.6)
        if i + len(c) < len(x):
            x[i:i + len(c)] += c
    return x


def fire():
    n = int(0.65 * SR)
    x = low(noise(0.65), 900) * env(n, 0.03, 0.17) * 1.5 + band(noise(0.65), 1400, 5200) * env(n, 0.012, 0.07) * 0.8
    return x * (1 + 0.45 * low(noise(0.65), 28) * 9)


def hit(weight):
    k = t(0.32)
    f = 150 - 70 * weight
    x = np.sin(2 * np.pi * (f * k + 26 * (1 - np.exp(-k * 45)) / 7)) * np.exp(-k / (0.045 + 0.05 * weight))
    return x + band(noise(0.32), 500, 3600) * np.exp(-k / (0.013 + 0.012 * weight)) * 0.9


def block():
    k = t(0.22)
    return band(noise(0.22), 240, 900) * np.exp(-k / 0.030) + 0.4 * np.sin(2 * np.pi * 310 * k) * np.exp(-k / 0.022)


def land():
    k = t(0.35)
    return low(noise(0.35), 260) * np.exp(-k / 0.06) * 1.4


def power_up():
    k = t(1.5)
    x = np.sin(2 * np.pi * (40 * k + 9 * k ** 2)) * np.minimum(1, k / 0.5) * np.exp(-np.maximum(0, k - 0.55) / 0.35)
    for i, f in enumerate((220, 330, 495, 660, 990)):
        x += 0.17 * np.sin(2 * np.pi * f * k + i) * np.clip((k - 0.30) / 0.2, 0, 1) * np.exp(-np.maximum(0, k - 0.5) / 0.45)
    return room(x + sweep(noise(1.5), 200, 500, 2500, 6000) * np.clip(k / 0.5, 0, 1) ** 3 * np.exp(-np.maximum(0, k - 0.5) / 0.09) * 0.6, 1.0, 0.3)


def power_end():
    k = t(0.9)
    return room(sum(0.3 * np.sin(2 * np.pi * f * (k - 0.10 * k ** 2)) * np.exp(-k / 0.30) for f in (660, 495, 330)), 0.8, 0.35)


def pluck(f, sec=2.4):
    """Hand-pan style tone: a fundamental, its octave and a slightly detuned twelfth."""
    k = t(sec)
    x = np.sin(2 * np.pi * f * k) * np.exp(-k / 0.85) + 0.42 * np.sin(2 * np.pi * f * 2.003 * k) * np.exp(-k / 0.50)
    return (x + 0.20 * np.sin(2 * np.pi * f * 3.01 * k) * np.exp(-k / 0.22)) * np.minimum(1, k / 0.004)


def music(bpm=104, root=146.83, scale=(1, 9 / 8, 6 / 5, 3 / 2, 27 / 16, 2, 9 / 4, 12 / 5), seed=23, pulse=((0, 1.0), (3, 0.55), (5, 0.85), (7, 0.35))):
    """Original 16-bar loop: uneven pulse, frame drum, low drone and a sparse answering line."""
    beat, bars = 60 / bpm / 2, 16
    n = int(bars * 8 * beat * SR)
    x = np.zeros(n + 4 * SR)
    line = np.random.default_rng(seed)

    def put(sig, at, g):
        i = int(at * SR)
        x[i:i + len(sig)] += sig[: len(x) - i] * g

    for bar in range(bars):
        base = bar * 8 * beat
        for step, g in pulse:
            k = t(0.45)
            put(np.sin(2 * np.pi * (62 * k + 3 * (1 - np.exp(-k * 40)))) * np.exp(-k / 0.11), base + step * beat, 0.62 * g)
        for step in (2, 4, 6):
            put(band(noise(0.05), 2500, 7000) * np.exp(-t(0.05) / 0.011), base + step * beat, 0.10)
        put(pluck(root * (1 if bar % 4 < 2 else 3 / 4 if bar % 4 == 2 else 9 / 8)), base, 0.30)
        for step in (1, 3, 4, 6) if bar % 2 == 0 else (0, 2, 5):
            if line.random() < 0.72:
                put(pluck(root * 2 * scale[line.integers(0, len(scale))], 1.6), base + step * beat, 0.13)
    k = np.arange(n) / SR
    x[:n] += 0.055 * np.sin(2 * np.pi * root / 2 * k) * (1 + 0.3 * np.sin(2 * np.pi * k / (n / SR) * 4))
    x[: 4 * SR] += x[n:n + 4 * SR]
    return x[:n]


def voice():
    """Temporary synthetic take of the start cue: one calm word with an airy harmonic tail."""
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "v.wav")
        subprocess.run(["espeak-ng", "-v", "en-gb+f2", "-s", "105", "-p", "30", "-a", "170", "-w", path, "Begin!"], check=True)
        rate, raw = wavfile.read(path)
    x = raw.astype(float) / 32768
    keep = np.nonzero(np.abs(x) > 0.01)[0]
    x = x[keep[0]:keep[-1]]
    x = resample(x, int(len(x) * SR / rate))
    low_copy = resample(x, int(len(x) * 1.10))
    n = max(len(x), len(low_copy)) + int(0.03 * SR)
    y = np.zeros(n)
    y[: len(x)] += x
    y[int(0.012 * SR): int(0.012 * SR) + len(low_copy)] += low_copy[: n - int(0.012 * SR)] * 0.65
    y = low(y, 6500)
    k = t(1.7)
    tail = sum(g * np.sin(2 * np.pi * f * k + 2 * np.sin(2 * np.pi * 4.6 * k) * 0.25) for f, g in ((293.7, 0.10), (440, 0.08), (587.3, 0.05), (880, 0.025)))
    tail = tail * np.minimum(1, k / 0.22) * np.exp(-np.maximum(0, k - 0.25) / 0.42) + band(noise(1.7), 3000, 7500) * np.exp(-((k - 0.35) / 0.30) ** 2) * 0.018
    out = np.zeros(int(0.22 * SR) + len(k) + len(y))
    out[: len(y)] += y / np.max(np.abs(y)) * 0.8
    out[int(0.22 * SR): int(0.22 * SR) + len(k)] += tail
    return room(out, 1.4, 0.26, 5200)


def tap():
    k = t(0.10)
    return np.sin(2 * np.pi * 620 * k) * np.exp(-k / 0.012) + band(noise(0.10), 900, 3000) * np.exp(-k / 0.006) * 0.5


def confirm():
    x = pluck(293.7, 1.3)
    y = pluck(440.0, 1.3)
    x[int(0.07 * SR):] += y[: len(x) - int(0.07 * SR)] * 0.8
    return x


def bell(f=196.0, sec=2.6):
    k = t(sec)
    return sum(g * np.sin(2 * np.pi * f * r * k) * np.exp(-k / d) for r, g, d in ((1, 1.0, 0.9), (2.0, 0.6, 0.7), (2.74, 0.45, 0.45), (3.76, 0.25, 0.30), (5.4, 0.18, 0.16))) * np.minimum(1, k / 0.002)


def last_second():
    """Shimmer that rises through the final second, with one clear tick at the start."""
    k = t(1.05)
    x = 0.5 * np.sin(2 * np.pi * 1320 * k) * np.exp(-k / 0.03)
    for i, f in enumerate((523, 784, 1047)):
        x += 0.22 * np.sin(2 * np.pi * (f * k + 60 * k ** 2) + i) * (k / 1.05) ** 1.6 * (0.7 + 0.3 * np.sin(2 * np.pi * 14 * k))
    return x


def steam():
    k = t(0.9)
    return band(noise(0.9), 2200, 9000) * np.minimum(1, k / 0.02) * np.exp(-k / 0.24) + low(noise(0.9), 300) * np.exp(-k / 0.05) * 1.2


def crack():
    k = t(0.7)
    x = np.sin(2 * np.pi * (70 * k + 3 * (1 - np.exp(-k * 50)))) * np.exp(-k / 0.08)
    for _ in range(46):
        i = int(rng.exponential(0.10) * SR)
        c = band(noise(0.02), 700, 6000) * np.exp(-t(0.02) / 0.004) * rng.uniform(0.2, 0.9)
        if i + len(c) < len(x):
            x[i:i + len(c)] += c
    return x


def knockout():
    k = t(1.8)
    x = np.sin(2 * np.pi * (38 * k + 7 * (1 - np.exp(-k * 9)))) * np.exp(-k / 0.42) * 1.3
    x += low(noise(1.8), 700) * np.exp(-k / 0.10) * 1.1 + band(noise(1.8), 500, 2600) * np.exp(-k / 0.03)
    return room(x, 1.3, 0.35, 2600)


def victory():
    x = np.zeros(int(3.6 * SR))
    for at, f, g in ((0.0, 146.83, 0.9), (0.18, 220.0, 0.7), (0.36, 293.7, 0.8), (0.72, 440.0, 0.8), (0.90, 392.0, 0.6), (1.08, 587.3, 0.9)):
        p = pluck(f, 2.4) * g
        i = int(at * SR)
        x[i:i + len(p)] += p[: len(x) - i]
    for at in (0.0, 0.36, 1.08):
        k = t(0.5)
        i = int(at * SR)
        x[i:i + len(k)] += np.sin(2 * np.pi * (58 * k + 3 * (1 - np.exp(-k * 40)))) * np.exp(-k / 0.13) * 0.9
    return room(x, 1.2, 0.28)


def step(floor):
    """One footfall. The floor decides the ring, the grit and the thud."""
    thud, lo, hi, grit, ring, decay = {
        "ice": (0.5, 1800, 7000, 0.7, 2100, 0.010), "salt": (0.6, 1200, 6500, 1.5, 0, 0.045), "tile": (0.6, 900, 3600, 0.6, 980, 0.012),
        "wood": (1.0, 300, 1500, 0.7, 190, 0.030), "stone": (0.8, 700, 2800, 0.7, 0, 0.018), "metal": (0.7, 800, 4000, 0.5, 640, 0.050)}[floor]
    k = t(0.20)
    x = low(noise(0.20), 240) * np.exp(-k / 0.022) * thud * 1.6 + band(noise(0.20), lo, hi) * np.exp(-k / decay) * grit
    return x + (np.sin(2 * np.pi * ring * k) * np.exp(-k / decay / 1.6) * 0.35 if ring else 0)


LOOP = 12.0


def ambience(court):
    """Twelve-second seamless bed for one court. Events wrap around the loop point."""
    n, fade = int(LOOP * SR), int(1.5 * SR)
    r = np.random.default_rng(abs(hash_name(court)))
    k = np.arange(n + fade) / SR

    def drift(speed, depth):
        return 1 - depth + depth * (0.5 + 0.5 * np.sin(2 * np.pi * k * round(speed * LOOP) / LOOP + r.uniform(0, 6)))

    def bed(lo, hi, g):
        x = band(r.standard_normal(n + fade), lo, hi) * drift(0.17, 0.6) * drift(0.42, 0.35) * g
        ramp = np.linspace(0, 1, fade)
        x[:fade] = x[:fade] * np.sqrt(ramp) + x[n:] * np.sqrt(1 - ramp)
        return x[:n]

    out = np.zeros(n)

    def put(sig, g):
        i = (int(r.uniform(0, n)) + np.arange(len(sig))) % n
        np.add.at(out, i, sig * g)

    def creak(f, sec=0.7):
        q = t(sec)
        saw = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.25 * np.sin(2 * np.pi * 2.3 * q))) / SR)
        return band(np.sign(saw) * np.abs(saw) ** 0.3, 200, 1400) * np.sin(np.pi * q / sec) ** 2

    def crackle(count, g):
        for _ in range(count):
            q = t(0.012)
            put(band(r.standard_normal(len(q)), 1200, 6500) * np.exp(-q / 0.0025), g * r.uniform(0.3, 1.0))

    if court == "rink":
        out += bed(180, 700, 0.8) + bed(900, 2400, 0.18)
        for _ in range(4):
            put(creak(r.uniform(38, 60)), 0.10)
        for _ in range(3):
            put(bell(r.uniform(520, 700), 1.8), 0.035)
    elif court == "saltpan":
        out += bed(250, 1100, 0.7) + bed(2500, 6000, 0.10)
        for _ in range(20):
            q = t(0.09)
            put(band(r.standard_normal(len(q)), 300, 1800) * np.sin(np.pi * q / 0.09), 0.22 * r.uniform(0.4, 1))
        for _ in range(3):
            put(creak(r.uniform(60, 90)), 0.08)
    elif court == "tilewright":
        out += bed(60, 260, 1.4) + bed(400, 900, 0.10)
        crackle(90, 0.35)
        for _ in range(6):
            put(bell(r.uniform(1500, 2400), 0.5), 0.030)
    elif court == "underbough":
        out += bed(300, 1300, 0.35) + bed(3800, 6800, 0.07)
        for _ in range(16):
            q, f = t(0.12), r.uniform(700, 1700)
            put(np.sin(2 * np.pi * (f * q + f * 2.2 * q ** 2)) * np.exp(-q / 0.022), 0.16 * r.uniform(0.4, 1))
        for _ in range(4):
            put(creak(r.uniform(30, 48), 1.1), 0.10)
    elif court == "bellcrest":
        out += bed(350, 1500, 0.55)
        for _ in range(9):
            put(bell(r.choice([392.0, 440.0, 587.3, 659.3, 880.0]), 2.4), 0.055 * r.uniform(0.5, 1))
    elif court == "cinder":
        out += bed(40, 160, 1.6)
        swell = 0.5 + 0.5 * np.sin(2 * np.pi * k[:n] * 2 / LOOP)
        out += bed(300, 2600, 0.7) * swell ** 2
        for _ in range(4):
            q = t(1.4)
            put(band(r.standard_normal(len(q)), 2500, 8000) * np.sin(np.pi * q / 1.4) ** 2, 0.14)
    elif court == "foundry":
        out += bed(50, 220, 1.3) + bed(500, 1200, 0.10)
        crackle(130, 0.35)
        for _ in range(5):
            put(room(bell(r.uniform(300, 420), 0.8), 1.0, 0.8, 1500), 0.06)
    else:
        out += bed(250, 1600, 0.40) + bed(3000, 6500, 0.09)
        for i in range(12):
            q = t(0.6)
            sig = band(r.standard_normal(len(q)), 400, 2600) * np.sin(np.pi * q / 0.6) ** 2
            at = (int((i + 0.1) * SR) + np.arange(len(q))) % n
            np.add.at(out, at, sig * 0.35)
            c = creak(52, 0.5)
            np.add.at(out, (int((i + 0.55) * SR) + np.arange(len(c))) % n, c * 0.05)
    return out


def hash_name(name):
    return sum(ord(c) * 31 ** i for i, c in enumerate(name)) % 100003


def theme():
    """Menu loop: the fight mode at half pace, drone and hand-pan only."""
    beat, bars = 60 / 66 / 2, 8
    n = int(bars * 8 * beat * SR)
    x = np.zeros(n + 5 * SR)
    line = np.random.default_rng(5)
    for bar in range(bars):
        base = int(bar * 8 * beat * SR)
        for step, ratio, g in ((0, 1, 0.5), (3, (3 / 2, 2, 9 / 5, 4 / 3)[bar % 4], 0.34), (5, (2, 9 / 4, 12 / 5, 2)[(bar + 1) % 4], 0.30), (6, 3, 0.12)):
            if step and line.random() < 0.18:
                continue
            p = pluck(146.83 * ratio, 3.6)
            i = base + int(step * beat * SR)
            x[i:i + len(p)] += p[: len(x) - i] * g
    k = np.arange(n) / SR
    x[:n] += 0.09 * (np.sin(2 * np.pi * 73.4 * k) + 0.5 * np.sin(2 * np.pi * 110 * k)) * (1 + 0.4 * np.sin(2 * np.pi * k / (n / SR) * 2))
    x[: 5 * SR] += x[n:n + 5 * SR]
    wet = room(np.concatenate([x[:n], x[:n]]), 1.2, 0.30)
    return wet[n:2 * n]


HIJAZ = (1, 16 / 15, 5 / 4, 3 / 2, 8 / 5, 2, 32 / 15, 5 / 2)
MAJOR = (1, 9 / 8, 5 / 4, 3 / 2, 5 / 3, 2, 9 / 4, 5 / 2)
DORIAN = (1, 9 / 8, 6 / 5, 4 / 3, 3 / 2, 5 / 3, 9 / 5, 2)

SOUNDS = {
    "air": (air, 0.55), "water": (water, 0.70), "earth": (earth, 0.90), "fire": (fire, 0.75),
    "hit_light": (lambda: hit(0.0), 0.75), "hit_heavy": (lambda: hit(1.0), 0.95), "block": (block, 0.60), "land": (land, 0.60),
    "power_up": (power_up, 0.90), "power_end": (power_end, 0.55), "begin": (voice, 0.95), "music": (music, 0.60),
    "music_2": (lambda: music(112, 130.81, DORIAN, 31, ((0, 1.0), (2, 0.5), (4, 0.8), (6, 0.45), (7, 0.3))), 0.60),
    "music_3": (lambda: music(96, 164.81, HIJAZ, 47, ((0, 1.0), (3, 0.7), (6, 0.8))), 0.60),
    "music_4": (lambda: music(108, 146.83, MAJOR, 12, ((0, 1.0), (3, 0.5), (4, 0.7), (6, 0.5))), 0.60),
    "theme": (theme, 0.55), "tap": (tap, 0.35), "confirm": (confirm, 0.45), "bell": (bell, 0.60), "last_second": (last_second, 0.60),
    "steam": (steam, 0.60), "crack": (crack, 0.80), "knockout": (knockout, 0.95), "victory": (victory, 0.75),
}
for _f in ("ice", "salt", "tile", "wood", "stone", "metal"):
    SOUNDS["step_" + _f] = (lambda f=_f: step(f), 0.35)
for _c in ("rink", "saltpan", "tilewright", "underbough", "bellcrest", "cinder", "foundry", "reedmouth"):
    SOUNDS["amb_" + _c] = (lambda c=_c: ambience(c), 0.55)

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    chosen = sys.argv[2:] or list(SOUNDS)
    for name in chosen:
        make, peak = SOUNDS[name]
        rng = np.random.default_rng(hash_name(name))  # Each sound comes out the same whatever else is built.
        x = np.asarray(make(), float)
        x = x / np.max(np.abs(x)) * peak
        looped = name.startswith(("music", "amb_", "theme"))
        if not looped:
            f = int(0.012 * SR)
            x[-f:] *= np.linspace(1, 0, f)
        with tempfile.TemporaryDirectory() as d:
            wav = os.path.join(d, "a.wav")
            wavfile.write(wav, SR, (x * 32767).astype(np.int16))
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "2" if name.startswith("amb_") else "4", os.path.join(out, name + ".ogg")], check=True)
        print("%-10s %5.2fs peak %.2f rms %.3f %4dKB" % (name, len(x) / SR, np.max(np.abs(x)), np.sqrt(np.mean(x ** 2)), os.path.getsize(os.path.join(out, name + ".ogg")) // 1024))
