"""Splits the recording "Rain + Long Thunder" into a loop of rain with gusts, and one thunder.

Usage: python -I tools/build_storm_sounds.py <folder with storm.ogg> assets/audio
Needs numpy, scipy and soundfile.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sound_tools import RATE, band, cut, load, save  # noqa: E402

LOOP, FADE = 18.0, 2.0


def level(x):
    return x / np.sqrt(np.mean(x ** 2))


def seamless(x):
    size, tail = int(LOOP * RATE), int(FADE * RATE)
    x = x[:size + tail].copy()
    ramp = np.sin(np.linspace(0.0, np.pi / 2, tail))
    x[:tail] = x[:tail] * ramp + x[size:] * ramp[::-1]
    return x[:size]


source = load("storm")
rain = level(band(source[int(0.3 * RATE):int(20.5 * RATE)], 250, 9000))

# Gusts: air around a few pitches that swell and fall; every swell fits the loop.
size = int((LOOP + FADE) * RATE)
time = np.arange(size) / RATE
air = np.random.default_rng(3).normal(size=size)
gusts = np.zeros(size)
for low, high, turns, start in ((120, 260, 2, 0.0), (240, 420, 3, 1.9), (430, 640, 5, 4.0)):
    swell = (0.5 + 0.5 * np.sin(2 * np.pi * turns * time / LOOP + start)) ** 2
    gusts += level(band(air, low, high)) * swell * (240 / low) ** 0.4
mixed = seamless(rain[:size] * 0.55 + level(gusts) * 0.8)
save("rain", np.tanh(level(mixed) * 0.28), 0.8)

# The first crack of the thunder is the loudest: louder rumble behind it, less hiss.
thunder = cut(source, 21.3, 11.5, 5.0)
save("thunder", np.tanh(level(band(thunder, 35, 5000)) * 0.45), 0.9)
print("ok")
