"""Gives every gun its own voice: assets/audio/{rifle,pistol,shotgun,sniper}_*.wav

Usage: python -I tools/build_gun_sounds.py <download folder> assets/audio
Needs numpy, scipy and soundfile. The other sounds of guns: build_sounds.py

Each shot is a mix of the blast next to the gun, the same blast slowed down as its body,
the metal parts that move, and the echo which a second microphone recorded further away.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sound_tools import RATE, band, cut, load, mix, punch, save, speed  # noqa: E402

GUNS = "the-free-firearm-sound-library/x/Prepared SFX Library/"


def level(x):
    return x / np.abs(x).max()


def shot(file, near, length):
    """One shot, starting right at its peak."""
    x = load(GUNS + file)
    start = int((near - 0.15) * RATE)
    peak = start + int(np.abs(x[start:start + int(0.35 * RATE)]).argmax())
    return level(cut(x, peak / RATE - 0.004, length, length * 0.5))


def echo(file, near, after, length, low, high):
    """What comes back from the land, without the blast itself, at an even loudness."""
    x = shot(file, near, after + length)[int(after * RATE):]
    x = band(x, low, high)
    rise = min(int(0.03 * RATE), len(x))
    x[:rise] *= np.linspace(0.0, 1.0, rise)
    size = int(0.004 * RATE)  # Single peaks would hide the rest.
    around = np.sqrt(np.convolve(x ** 2, np.ones(size) / size, "same"))
    return level(np.tanh(x / np.percentile(around, 90) * 0.5)) * np.linspace(1.0, 0.0, len(x)) ** 1.6


def loud(x, wanted):
    """Raises the shot until its loudest moment, as a phone plays it, has that many dB."""
    x = level(x)
    size = int(0.03 * RATE)
    for gain in np.geomspace(1.0, 12.0, 60):
        y = np.tanh(x * gain) / np.tanh(gain) * 0.9
        heard = band(y, 250)[:int(0.2 * RATE)]
        most = max(np.sqrt(np.mean(heard[i:i + size] ** 2)) for i in range(0, len(heard) - size, size // 4))
        if 20 * np.log10(most) >= wanted:
            break
    return y


def later(x, seconds):
    return np.concatenate([np.zeros(int(seconds * RATE)), x])



# Pistol: a short, bright and dry snap, and its slide.
snap = [("Walther PPQ/X_39P", at) for at in (1.40, 6.44, 10.66)]
for number, (file, at) in enumerate(snap):
    blast = band(punch(shot(file, at, 0.16), 5.0), 330, 12000)
    ring = band(shot("Ruger Mark III/R_35P", (0.48, 4.49)[number % 2], 0.12), 1800, 9000)
    back = echo("Bersa/F_47P", 0.33, 0.05, 0.22, 700, 5000)
    save(f"pistol_{number + 1}", loud(mix(level(blast), later(level(ring) * 0.2, 0.045), later(back * 0.06, 0.05)), -8.5))
save("pistol_far", mix(band(shot("Bersa/F_41P", 0.43, 0.5), 500, 2600), later(echo("Bersa/F_41P", 0.43, 0.1, 0.6, 500, 2200) * 0.3, 0.1)), 0.7)

# Rifle: a hard crack in the middle, the rattle of its bolt, a short echo.
for number, (file, at) in enumerate((("AR-15/D_32P", 0.70), ("AR-15/D_32P", 5.64), ("AR-15/D_32P", 0.70), ("AR-15/D_32P", 5.64))):
    blast = speed(punch(shot(file, at, 0.30), 7.0), (1.0, 1.0, 1.05, 0.96)[number])
    body = band(speed(shot(file, at, 0.2), 0.8), 160, 900)
    bolt = band(shot("PPSh/P_30P", (0.97, 4.38, 8.25, 11.43)[number], 0.09), 1500, 6000)
    back = echo("AR-15/D_24P", (0.58, 3.93)[number % 2], 0.06, 0.5, 350, 3000)
    save(f"rifle_{number + 1}", loud(mix(level(band(blast, 140, 9000)), band(blast, 2200, 10000) * 0.7, level(body) * 0.45, later(level(bolt) * 0.28, 0.055),
                                    later(back * 0.09, 0.05)), -7.5))
save("rifle_far", mix(band(shot("AR-15/D_24P", 0.58, 0.5), 250, 1800),
                      later(band(shot("AR-15/D_24P", 3.93, 0.5), 150, 900) * 0.8, 0.075),
                      later(echo("AR-15/D_24P", 3.93, 0.1, 1.1, 200, 1300) * 0.4, 0.1)), 0.8)

# Shotgun: a wide, deep boom without a crack.
for number, at in enumerate((0.43, 3.46)):
    blast = band(punch(speed(shot("Nova/O_21P", at, 0.5), 0.72), 12.0), 70, 1500)
    body = band(speed(shot("Model 12/K_22P", (0.84, 7.44)[number], 0.5), 0.45), 60, 420)
    gas = band(punch(shot("Mossberg/N_30P", (1.70, 4.96)[number], 0.3), 14.0), 500, 2200)
    back = echo("Mossberg/N_26P", (0.78, 4.57)[number], 0.05, 0.9, 120, 900)
    save(f"shotgun_{number + 1}", loud(mix(level(blast), level(body) * 0.9, level(gas) * 0.18, later(back * 0.15, 0.05)), -6.0))
save("shotgun_far", mix(band(speed(shot("Nova/O_17P", 0.69, 0.8), 0.75), 70, 600),
                        later(echo("Mossberg/N_26P", 0.78, 0.1, 1.2, 80, 600) * 0.5, 0.12)), 0.85)

# Sniper: the crack of a bullet faster than sound, a heavy blast, and thunder over the hills.
for number, at in enumerate((1.03, 5.02, 9.16)):
    crack = band(punch(shot("Savage 10 .300 Blackout/T_27P", (0.95, 4.96, 0.95)[number], 0.05), 6.0), 1600, 11000)
    blast = punch(shot("Mosin Nagant/M_21P", at, 0.45), 10.0)
    body = band(speed(shot("Tikka/W_29P", (0.58, 5.67, 0.58)[number], 0.6), 0.8), 60, 500)
    first = echo("Mosin Nagant/M_26P", (1.13, 6.10, 10.74)[number], 0.07, 1.0, 180, 2600)
    roll = speed(echo("Tikka/W_24P", (0.77, 5.40, 0.77)[number], 0.1, 1.7, 160, 1900), 0.7)
    save(f"sniper_{number + 1}", loud(mix(level(crack) * 0.8, later(level(band(blast, 90, 7000)), 0.012), later(level(body) * 0.5, 0.012),
                                     later(first * 0.08, 0.09), later(roll * 0.10, 0.28)), -6.0))
save("sniper_far", mix(band(shot("Tikka/W_24P", 0.77, 0.1), 700, 2800) * 0.7,
                       later(band(speed(shot("Mosin Nagant/M_26P", 1.13, 0.9), 0.8), 80, 900), 0.16),
                       later(speed(echo("Tikka/W_24P", 5.40, 0.1, 1.9, 100, 900), 0.65) * 0.6, 0.35)), 0.9)
print("ok")
