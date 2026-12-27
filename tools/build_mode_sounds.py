"""Sounds of the modes with a plane, a bomb and points: engines, free fall, parachute, beep, planting, point taken.

Usage: python -I tools/build_mode_sounds.py <download folder> assets/audio
Needs numpy, scipy and soundfile. The folder holds bsb/<number>.ogg from https://bigsoundbank.com (CC0) and
clicks/equipmentclicks.wav from https://opengameart.org/content/equipment-clicks-ii (CC0).
"""
import os
import sys

import numpy as np
import soundfile as sf
from scipy.signal import fftconvolve

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sound_tools  # noqa: E402
from sound_tools import RATE, RESULT, band, cut, load, mix, save, speed  # noqa: E402

sound_tools.OGG += ("plane", "wind_fall")


def level(x, peak=1.0):
    return x / np.abs(x).max() * peak


def steady(x, seconds, strength=1.0):
    """Takes out slow changes of loudness."""
    n = int(seconds * RATE) | 1
    power = fftconvolve(np.pad(x ** 2, n // 2, mode="reflect"), np.hanning(n) / np.hanning(n).sum(), "valid")
    return x / np.sqrt(np.maximum(power, 1e-10)) ** strength


def seamless(x, seconds, fade=1.5):
    """A piece whose end runs into its start, equally loud all the way."""
    whole, tail = int((seconds + fade) * RATE), int(fade * RATE)
    assert len(x) >= whole, (len(x) / RATE, seconds + fade)
    x = x[:whole].copy()
    ramp = np.linspace(0.0, np.pi / 2, tail)
    x[:tail] = x[:tail] * np.sin(ramp) + x[-tail:] * np.cos(ramp)
    return x[:-tail]


def save_loop(name, x, peak):
    """The .ogg changes both ends a little, which can tick. Tries other places to start and keeps the smoothest."""
    best, best_step = 0, 9.0
    for start in range(0, len(x), len(x) // 40):
        save(name, np.roll(x, -start), peak)
        y = sf.read(f"{RESULT}/{name}.ogg")[0]
        bend = abs((y[0] - y[-1]) - (y[1] - y[0] + y[-1] - y[-2]) / 2)
        if bend < best_step:
            best, best_step = start, bend
    save(name, np.roll(x, -best), peak)
    print(name, "step at the seam", round(float(best_step), 5))


def shaped(x, start, end, bend):
    return x * np.linspace(start, end, len(x)) ** bend


def after(seconds, x):
    return np.concatenate([np.zeros(int(seconds * RATE)), x])


# Two engines: one recorded propeller, slower because this plane is large, and a second one slightly beside it
engine = steady(load("bsb/0501"), 0.8)
one, two = speed(engine, 0.72), speed(engine[int(0.6 * RATE):], 0.735)
hum = mix(one, two * 0.8)
save_loop("plane", np.tanh(level(seamless(mix(band(hum, 45, 2400), band(hum, 45, 220) * 0.8)[RATE // 2:], 12)) * 1.6), 0.8)

# Free fall: recorded storm made steady, over computed rushing air
storm = steady(band(load("bsb/0152"), 90, 6000), 0.5, 0.85)
noise = np.random.default_rng(14).standard_normal(15 * RATE)
rush = band(noise, 250, 1400)
time = np.arange(len(rush)) / RATE
rush = rush / rush.std() * (1.0 + 0.18 * np.sin(time * 2.1) + 0.12 * np.sin(time * 5.3 + 1.0))
storm = seamless(storm, 12)
air = mix(storm / storm.std(), seamless(rush, 12) * 0.8)
save_loop("wind_fall", np.tanh(air / air.std() * 0.45), 0.8)

# Canopy: a rush of cloth, the crack when it fills, then flutter that calms down
flag, hands = load("bsb/1632"), load("bsb/1633")
crack = level(cut(load("bsb/1787"), 0.62, 0.16, 0.1))
thump = level(band(speed(cut(load("bsb/0576"), 5.08, 0.3, 0.2), 0.6), 45, 900))
flutter = shaped(level(steady(cut(hands, 33.3, 1.2, 0.1), 0.25, 0.6)), 1.0, 0.0, 1.5)
rise = shaped(level(cut(flag, 106.6, 0.3, 0.02)), 0.1, 1.0, 2)
save("parachute", np.tanh(mix(rise * 0.5, after(0.24, crack * 0.7), after(0.24, thump * 1.3),
                              after(0.32, flutter * 0.8)) * 1.6), 0.9)

# Bomb
beep = level(load("bsb/0758")[int(0.10 * RATE):int(0.19 * RATE)])
beep[-int(0.01 * RATE):] *= np.linspace(1.0, 0.0, int(0.01 * RATE))
beep[:int(0.002 * RATE)] *= np.linspace(0.0, 1.0, int(0.002 * RATE))
beep = speed(beep, 0.72)
save("bomb_beep", beep, 0.6)
clicks = load("clicks/equipmentclicks")


def click(start, length):
    return level(band(cut(clicks, start, length, 0.05), 150, 6500))


key = cut(beep, 0.0, 0.06, 0.02) * 0.16
save("bomb_plant", mix(click(3.77, 0.27) * 0.9, after(0.32, mix(click(1.13, 0.08) * 0.6, key)),
                       after(0.47, mix(click(1.13, 0.08) * 0.5, key)), after(0.62, mix(click(2.05, 0.08) * 0.6, key)),
                       after(0.80, click(5.45, 0.2))), 0.7)

# Point: a radio opens, gives its call tone, and closes
tone = band(cut(load("bsb/0589"), 0.71, 0.5, 0.03), 300, 3000)
hiss = level(band(np.random.default_rng(3).standard_normal(int(0.62 * RATE)), 600, 3000))
save("point_taken", mix(cut(hiss, 0.0, 0.62, 0.04) * 0.07, click(1.13, 0.06) * 0.4, after(0.07, level(tone) * 0.6)), 0.5)
print("ok")
