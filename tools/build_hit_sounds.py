"""Sounds that say what a bullet did, made from sounds the game already has.

A phone speaker plays little below 500 Hz, and the own rifle covers up to 1500 Hz, so what
matters lies above that.
Usage: python tools/build_hit_sounds.py assets/audio assets/audio
Needs numpy, scipy and soundfile. First: build_sounds.py and build_more_sounds.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sound_tools import RATE, band, cut, load, mix, punch, save, speed  # noqa: E402


def level(x):
    return x / np.abs(x).max()


def later(x, seconds):
    return np.concatenate([np.zeros(int(seconds * RATE)), x])


thud = level(load("hit_body"))
tick = level(cut(band(load("mark_hit"), 1500, 6500), 0.0, 0.09, 0.06))
ping = level(cut(band(load("hit_metal"), 1800, 8000), 0.0, 0.26, 0.2))

# A bullet that arrives in cloth and flesh, heard from where the body is.
for number, pace in enumerate((1.25, 1.5)):
    slap = level(band(speed(load(f"hit_dirt_{number + 1}"), pace), 600, 5000))
    save(f"hit_flesh_{number + 1}", punch(cut(mix(slap, band(thud, 180) * 0.7), 0.0, 0.26, 0.15), 2.5), 0.85)

# Only the shooter hears these: a dry tick, a helmet that rings, a knock with a heavy end.
save("mark_body", punch(tick, 3.0), 0.75)
save("mark_helmet", punch(mix(tick * 0.8, ping), 2.5), 0.8)
save("mark_kill", punch(mix(tick, later(tick, 0.085), later(level(band(load("mark_out"), 250)), 0.085)), 2.2), 0.9)
