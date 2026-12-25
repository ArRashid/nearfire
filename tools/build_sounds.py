"""Cuts the downloaded recordings into the sounds the game uses: assets/audio.

Usage: python -I tools/build_sounds.py <download folder>/snd assets/audio
Needs numpy, scipy and soundfile. More sounds: build_more_sounds.py
"""
import os
import sys

import numpy as np

SOURCE, RESULT = sys.argv[1:3]
GUNS = "the-free-firearm-sound-library/x/Prepared SFX Library/"

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sound_tools import RATE, band, cut, load, mix, punch, save, speed  # noqa: E402

# Shots: near ones, and the same guns from the distance
for name, near, takes, far, far_at, drive, length in (
        ("rifle", "AR-15/D_32P", (0.70, 5.65), "AR-15/D_24P", 0.55, 7.0, 0.9),
        ("pistol", "Walther PPQ/X_39P", (1.41, 6.44, 10.66), "Walther PPQ/X_31P", 1.08, 6.0, 0.7),
        ("shotgun", "Nova/O_21P", (0.43, 3.46), "Nova/O_17P", 0.69, 9.0, 1.2),
        ("sniper", "Mosin Nagant/M_21P", (1.03, 5.01, 9.15), "Mosin Nagant/M_26P", 1.14, 9.0, 1.6)):
    x = load(GUNS + near)
    for number, at in enumerate(takes):
        save(f"{name}_{number + 1}", punch(cut(x, at - 0.006, length, length * 0.6), drive))
    save(f"{name}_far", band(punch(cut(load(GUNS + far), far_at - 0.006, 1.7, 1.2), 5.0), 60, 1700), 0.8)

# Steps
steps = "fantozzis-footsteps-grasssand-stone/x/Fantozzi-footsteps/flac/Fantozzi-"
old = "different-steps-on-wood-stone-leaves-gravel-and-mud/x/"
leaves = load(old + "leaves01")
wood = [load(old + f"wood0{i}") for i in (1, 2, 3)]
for number, side in enumerate(("L1", "R1", "L2", "R2", "L3", "R3")):
    sand, stone = load(steps + "Sand" + side), load(steps + "Stone" + side)
    rustle = np.roll(leaves / np.abs(leaves).max(), 0) * (0.35 if number % 2 else 0.2)
    save(f"step_grass_{number + 1}", mix(band(sand, 60, 3800), rustle * 0.6), 0.7)
    save(f"step_stone_{number + 1}", band(stone, 70, 7000), 0.7)
    board = speed(wood[number % 3], (0.8, 0.9, 1.0)[number // 2])
    save(f"step_wood_{number + 1}", mix(band(board / np.abs(board).max(), 50, 3000), band(stone, 200, 2500) * 0.25), 0.7)
cloth = [load(f"footsteps-leather-cloth-armor/x/footsteps/step_cloth{i}") for i in (1, 2, 3, 4)]
save("cloth", np.concatenate([speed(c, 0.7) for c in cloth[:2]]), 0.5)
save("land", mix(band(load(steps + "StoneL2"), 40, 2500), speed(cloth[2], 0.6) / np.abs(cloth[2]).max() * 0.5), 0.8)

# Handling
save("reload_rifle", load("gun-reload-sounds/assaultriflereload1"))
save("reload_pistol", speed(load("handgun-reload-sound-effect/reload"), 1.35))
shells = load("shotgun-reload-sound-effects/x/ShotgunSounds/4 Shell Reload")
save("reload_shotgun", cut(shells, 1.05, 2.2))
save("reload_sniper", speed(load("gun-reload-sounds/gunreload1"), 0.8))
save("pump", load("gun-reload-sounds/shotguncock"), 0.7)
save("bolt", cut(load("shotgun-reload-sound-effects/x/ShotgunSounds/Rack"), 0.3, 0.8), 0.6)
save("swap", load("gun-reload-sound-effects/clipload1"), 0.6)
save("pickup", load("gun-reload-sound-effects/clipload2"), 0.7)
save("dry", load("gun-reload-sound-effects/singlebullet1"), 0.6)
save("casing", speed(load("metal-impact-sounds/clink2"), 1.8), 0.4)

# Bullets arriving
noise = np.random.default_rng(1).normal(size=int(0.22 * RATE))
curve = np.linspace(0.0, 1.0, len(noise))
hiss = band(noise, 900, 5000) * (1.0 - curve) + band(noise, 300, 1600) * curve
save("whiz", hiss * np.sin(np.pi * curve ** 0.5) ** 2, 0.7)
crack = cut(load(GUNS + "AR-15/D_24P"), 0.545, 0.09, 0.08)
for number, file in enumerate(("StoneR1", "StoneL3")):
    save(f"hit_stone_{number + 1}", mix(speed(band(load(steps + file), 400), 1.5), band(crack, 1500) * 0.5), 0.8)
    save(f"hit_dirt_{number + 1}", speed(band(load(steps + ("SandR1", "SandL2")[number]), 60, 2200), 0.8), 0.8)
save("hit_metal", mix(load("metal-impact-sounds/clink3"), band(crack, 1500) * 0.4), 0.7)
save("hit_wood", mix(speed(wood[2], 1.3) / np.abs(wood[2]).max(), band(crack, 800, 5000) * 0.4), 0.8)
save("hit_body", band(load("metal-impact-sounds/thud3"), None, 900), 0.8)

# Voices
for number, take in enumerate((1, 4, 7, 9)):
    save(f"hurt_male_{number + 1}", load(f"15-vocal-male-strainhurtpainjump-sounds/x/slightscream-{take:02}"), 0.7)


def spoken(x, wanted, longest):
    """Start and length of the loudest separate sounds in a long recording."""
    size = int(0.02 * RATE)
    level = np.array([np.abs(x[i:i + size]).max() for i in range(0, len(x), size)])
    loud, found, start, quiet = level > level.max() * 0.09, [], None, 0
    for i, yes in enumerate(np.append(loud, [False] * 20)):
        if yes:
            start, quiet = (i if start is None else start), 0
        elif start is not None:
            quiet += 1
            if quiet > 8:
                found.append((level[start:i].max(), start * 0.02, min((i - start) * 0.02, longest)))
                start = None
    good = [f for f in found if f[2] > 0.25]
    return [(a, b) for _, a, b in sorted(good, reverse=True)[:wanted]]


voice = load("grunts-male-death-and-pain/death")
for number, (at, length) in enumerate(spoken(voice, 3, 1.6)):
    save(f"death_male_{number + 1}", cut(voice, at - 0.02, length, 0.15), 0.7)
voice = load("female-hurt-grunts-groans/female")
for number, (at, length) in enumerate(spoken(voice, 5, 1.3)):
    save(f"hurt_female_{number + 1}" if number < 3 else f"death_female_{number - 2}", cut(voice, at - 0.02, length, 0.1), 0.7)

# Explosion: a blast slowed down, its rumble and its echo
blast = speed(punch(cut(load(GUNS + "Nova/O_21P"), 0.424, 1.6, 1.0), 12.0), 0.5)
save("explosion", mix(blast, load("chunky-explosion/Chunky")[:int(3.2 * RATE)] * 0.8), 0.95)
save("explosion_far", band(load("muffled-distant-explosion/Nenad"), 30, 900), 0.9)

# Doors, jeep
for number, file in enumerate(("door.2", "door.3")):
    save(("door_open", "door_close")[number], speed(load("4-door-closes/x/" + file), 0.85), 0.7)
loop = load("racing-car-engine-sound-loops/loop_0")
save("engine", band(np.tile(loop, 6), 40, 1400), 0.7)
save("engine_start", band(load("car-engine-start-01/generic_car_startengine.wav"), 40, 4000), 0.7)

# Outdoors: birds over a light wind, without a seam
seconds = 26
birds, wind = load("ambient-bird-sounds/birds"), load("mild-wind-background-noise/wind")
air = band(wind[:int(4 * RATE)], 80, 700)
air = np.concatenate([band(wind[int(6 * RATE):int(18.5 * RATE)], 80, 700)] * 3)
x = birds[:int((seconds + 2) * RATE)] / np.abs(birds).max() * 0.7 + air[:int((seconds + 2) * RATE)] / np.abs(air).max() * 0.35
tail = int(2 * RATE)
ramp = np.linspace(0.0, 1.0, tail)
x[:tail] = x[:tail] * ramp + x[-tail:] * (1.0 - ramp)
save("outdoors", x[:-tail], 0.6)
print("ok")
