"""Shared by build_sounds.py and build_more_sounds.py: reads, shapes and saves recordings.
Both get the source and the result folder as arguments."""
import glob
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt

SOURCE, RESULT = sys.argv[1:3]
RATE = 44100


def load(name):
    path = sorted(glob.glob(f"{SOURCE}/{glob.escape(name)}*"))[0]
    x, rate = sf.read(path, always_2d=True)
    x = x.mean(1)
    if rate != RATE:
        step = np.gcd(rate, RATE)
        x = resample_poly(x, RATE // step, rate // step)
    return x


def cut(x, start, length, fade=0.05):
    x = x[max(0, int(start * RATE)):int((start + length) * RATE)].copy()
    n = min(int(fade * RATE), len(x))
    x[-n:] *= np.linspace(1.0, 0.0, n) ** 2
    m = min(int(0.002 * RATE), len(x))
    x[:m] *= np.linspace(0.0, 1.0, m)
    return x


def band(x, low=None, high=None):
    if low:
        x = sosfilt(butter(2, low, "high", fs=RATE, output="sos"), x)
    return sosfilt(butter(3, high, "low", fs=RATE, output="sos"), x) if high else x


def speed(x, factor):
    return np.interp(np.arange(0, len(x) - 1, factor), np.arange(len(x)), x)


def punch(x, drive):
    """Recorded shots are one sharp peak; this lifts the body behind it, like a phone speaker needs."""
    x = x / np.abs(x).max()
    return np.tanh(x * drive) / np.tanh(drive)


def mix(*parts):
    out = np.zeros(max(len(p) for p in parts))
    for p in parts:
        out[:len(p)] += p
    return out


# Loops and long sounds. Every start of an .ogg costs a phone milliseconds, so the short
# sounds that shots and steps start many times a second are .wav, which Godot imports smaller.
OGG = ("heartbeat", "breath", "engine", "engine_start", "city", "desert", "outdoors", "explosion", "explosion_far", "rain", "thunder")


def save(name, x, peak=0.9):
    x = x / max(np.abs(x).max(), 1e-6) * peak
    if name not in OGG:
        sf.write(f"{RESULT}/{name}.wav", x, RATE, subtype="PCM_16")
        return
    with sf.SoundFile(f"{RESULT}/{name}.ogg", "w", RATE, 1, format="OGG", subtype="VORBIS") as file:
        for i in range(0, len(x), 4096):  # libsndfile crashes on one long write.
            file.write(x[i:i + 4096])
