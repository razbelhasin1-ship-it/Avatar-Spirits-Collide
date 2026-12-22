"""Synthesises every sound in the game from scratch.

Usage: python art/build_audio.py OUT_DIR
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


def music():
    """Original 16-bar loop: 5+3 pulse, frame drum, low drone and a sparse answering line."""
    beat, bars = 60 / 104 / 2, 16
    n = int(bars * 8 * beat * SR)
    x = np.zeros(n + 4 * SR)
    root = 146.83
    scale = [1, 9 / 8, 6 / 5, 3 / 2, 27 / 16, 2, 9 / 4, 12 / 5]
    line = np.random.default_rng(23)

    def put(sig, at, g):
        i = int(at * SR)
        x[i:i + len(sig)] += sig[: len(x) - i] * g

    for bar in range(bars):
        base = bar * 8 * beat
        for step, g in ((0, 1.0), (3, 0.55), (5, 0.85), (7, 0.35)):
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


SOUNDS = {
    "air": (air, 0.55), "water": (water, 0.70), "earth": (earth, 0.90), "fire": (fire, 0.75),
    "hit_light": (lambda: hit(0.0), 0.75), "hit_heavy": (lambda: hit(1.0), 0.95), "block": (block, 0.60), "land": (land, 0.60),
    "power_up": (power_up, 0.90), "power_end": (power_end, 0.55), "begin": (voice, 0.95), "music": (music, 0.60),
}

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, (make, peak) in SOUNDS.items():
        x = np.asarray(make(), float)
        x = x / np.max(np.abs(x)) * peak
        if name != "music":
            f = int(0.012 * SR)
            x[-f:] *= np.linspace(1, 0, f)
        with tempfile.TemporaryDirectory() as d:
            wav = os.path.join(d, "a.wav")
            wavfile.write(wav, SR, (x * 32767).astype(np.int16))
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", os.path.join(out, name + ".ogg")], check=True)
        print("%-10s %5.2fs peak %.2f rms %.3f %4dKB" % (name, len(x) / SR, np.max(np.abs(x)), np.sqrt(np.mean(x ** 2)), os.path.getsize(os.path.join(out, name + ".ogg")) // 1024))
