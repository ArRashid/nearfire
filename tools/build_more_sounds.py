"""Second set of recordings: metal and sand steps, ricochets, hit marks, heartbeat, air of the maps.

Usage: python -I tools/build_more_sounds.py <download folder> assets/audio
Needs numpy, scipy and soundfile. The first set: build_sounds.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sound_tools import RATE, band, cut, load, mix, punch, save, speed  # noqa: E402


def level(x, peak=1.0):
    return x / np.abs(x).max() * peak


def seamless(x, seconds, fade=2.0):
    """A piece whose end runs into its start."""
    whole, tail = int((seconds + fade) * RATE), int(fade * RATE)
    x = np.tile(x, whole // len(x) + 1)[:whole].copy()
    ramp = np.linspace(0.0, 1.0, tail)
    x[:tail] = x[:tail] * ramp + x[-tail:] * (1.0 - ramp)
    return x[:-tail]


def separate(x, gap, wanted):
    """Starts of the loudest separate sounds in a long recording."""
    left, found = np.abs(x).copy(), []
    for _ in range(wanted):
        at = int(left.argmax())
        found.append(at / RATE)
        left[max(0, at - int(gap * RATE)):at + int(gap * RATE)] = 0.0
    return sorted(found)


# Steps
sand = load("water-splash-and-sand-footsteps/sand_footsteps")
for number, at in enumerate(separate(sand, 0.45, 6)):
    save(f"step_sand_{number + 1}", band(cut(sand, at - 0.09, 0.36, 0.15), 60, 4500), 0.6)
for number, file in enumerate((1, 6, 9, 10, 23, 25)):
    ring = level(load(f"metal-footsteps-on-concrete/x/metal_steps_{file:02}"))
    save(f"step_metal_{number + 1}", mix(speed(ring, 0.75), band(speed(ring, 0.4), 60, 900) * 0.7), 0.6)

# Belts and buckles of somebody who runs
gear = load("equipment-clicks-ii/equipmentclicks")
for number, at in enumerate(separate(gear, 0.4, 3)):
    save(f"gear_{number + 1}", band(cut(gear, at - 0.02, 0.22, 0.12), 300, 5500), 0.5)

# A bullet that bounces off: a short ping that falls while it flies away
pings = "31-pings-and-metal-filing-sounds/x/pings and scrapes/pings and scrapes - Marker #"
for number, (file, fall) in enumerate(((11, 0.5), (8, 0.62), (26, 0.55))):
    ping = level(load(f"{pings}{file}.wav"))
    ping = ping[max(0, int(np.abs(ping).argmax()) - 200):][:int(0.9 * RATE)]
    steps = np.cumsum(np.linspace(1.5, 1.5 * fall, int(0.55 * RATE)))
    ping = np.interp(steps[steps < len(ping) - 1], np.arange(len(ping)), ping)
    save(f"ricochet_{number + 1}", cut(band(ping, 700, 8000), 0.0, 0.55, 0.45), 0.6)

# What the shooter hears after a hit
tick = level(load("hit-sounds/x/Hits/Hit"))
save("mark_hit", band(speed(tick, 1.6), 500, 6000), 0.6)
save("mark_head", mix(band(speed(tick, 1.6), 500, 6000), cut(level(load(f"{pings}26.wav")), 0.0, 0.3, 0.28) * 0.6), 0.7)
save("mark_out", mix(band(speed(level(load("hit-sounds/x/Hits/Hard Hits")), 0.8)[:int(0.5 * RATE)], 40, 1800),
                     band(tick, 500, 6000) * 0.5), 0.8)

# The own body
save("heartbeat", band(load("heartbeat-sounds/heartbeat_slow_0"), 30, 700), 0.9)
save("breath", band(load("breathing-tired/breathing"), 150, 5000), 0.6)
for number, file in enumerate((7, 9)):
    save(f"swish_{number + 1}", band(speed(level(load(f"swishes-sound-pack/x/swishes/swish-{file}.wav")), 0.6), 200, 4000), 0.5)

# A few words of static before news
save("radio", mix(band(cut(load("radio-noise-1/radio"), 8.0, 0.28, 0.05), 500, 3200) * 0.5,
                  np.concatenate([np.zeros(int(0.27 * RATE)), level(gear[:int(0.1 * RATE)] + 1e-9) * 0.3])), 0.4)

# Air of the maps
desert = seamless(load("desert/desert"), 24)
save("desert", mix(level(band(desert, 60, 2500)), level(seamless(load("wind-whoosh-loop/wind"), 24)) * 0.35), 0.6)
street = load("high-traffic-road-sounds/gatve")
save("city", level(band(seamless(street, 26), 50, 900)), 0.5)
print("ok")
