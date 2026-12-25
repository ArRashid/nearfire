"""Draws the pictures of bullet holes, blood and dust: assets/effects/*.png.

Usage: python tools/build_effect_pictures.py assets/effects
Then: python tools/set_imports.py and import. Needs numpy, scipy and pillow.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

RESULT = sys.argv[1]
SIZE = 128
rng = np.random.default_rng(7)
Y, X = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE * 2.0 - 1.0


def noise(scale, wrap=False):
    """Smooth noise from -1 to 1; scale is the size of its spots as a share of the picture."""
    n = gaussian_filter(rng.normal(size=(SIZE, SIZE)), scale * SIZE, mode="wrap" if wrap else "reflect")
    return n / np.abs(n).max()


def rough(*scales):
    return sum(noise(s) / (i + 1) for i, s in enumerate(scales))


def step(low, high, x):
    t = np.clip((x - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def shape(at, radius, uneven, soft, detail=(0.12, 0.05, 0.02)):
    """A ragged round spot."""
    far = np.hypot(X - at[0], Y - at[1])
    return 1.0 - step(radius - soft, radius + soft, far + rough(*detail) * uneven)


def picture(rgb, alpha):
    fade = 1.0 - step(0.74, 0.97, np.hypot(X, Y))  # Nothing touches the border.
    return np.dstack([np.clip(rgb, 0.0, 1.0), np.clip(alpha * fade, 0.0, 1.0)])


def layers(*parts):
    """Paints (colour, strength) over each other; returns colour and strength."""
    rgb, alpha = np.zeros((SIZE, SIZE, 3)) + parts[0][0], np.zeros((SIZE, SIZE))
    for color, strength in parts:
        s = np.clip(strength, 0.0, 1.0)[..., None]
        rgb = rgb * (1.0 - s) + np.array(color) * s
        alpha = alpha + (1.0 - alpha) * s[..., 0]
    return rgb, alpha


def stone():
    crushed = shape((0, 0), 0.5, 0.35, 0.12)
    pit = shape((0.02, 0.03), 0.3, 0.2, 0.09)
    hole = shape((0.0, 0.0), 0.17, 0.08, 0.05)
    rgb, a = layers(((0.62, 0.59, 0.54), crushed * 0.85), ((0.33, 0.31, 0.28), pit * 0.8), ((0.05, 0.045, 0.04), hole))
    return picture(rgb * (1.0 + noise(0.015)[..., None] * 0.35), a)


def metal():
    scorch = shape((0, 0), 0.55, 0.2, 0.3) * 0.45
    ring = shape((0, 0), 0.33, 0.06, 0.05)
    hole = shape((0, 0), 0.22, 0.04, 0.04)
    rgb, a = layers(((0.12, 0.11, 0.1), scorch), ((0.72, 0.71, 0.68), ring), ((0.03, 0.03, 0.03), hole))
    shine = 0.75 + 0.35 * (-(X + Y))  # The rim catches the light on one side.
    return picture(rgb * shine[..., None], a)


def wood():
    global X
    keep, X = X, X * 1.9  # Splinters follow the grain, which is upright here.
    torn = shape((0, 0), 0.62, 0.7, 0.1, (0.06, 0.03, 0.015))
    X = keep
    hole = shape((0, 0), 0.2, 0.1, 0.05)
    return picture(*layers(((0.5, 0.4, 0.29), torn * 0.85), ((0.06, 0.04, 0.03), hole)))


def earth():
    thrown = shape((0, 0), 0.6, 0.6, 0.25) * 0.55
    pit = shape((0, 0), 0.32, 0.25, 0.14) * 0.85
    return picture(*layers(((0.3, 0.24, 0.17), thrown), ((0.09, 0.07, 0.05), pit)))


def splat(streak):
    """Blood that arrived with speed: a wet middle and drops thrown to one side (up)."""
    alpha = shape((0, 0.25), 0.3, 0.35, 0.06)
    for _ in range(46):
        far = abs(rng.normal()) * 0.55 + 0.15
        way = rng.normal() * (0.55 if streak else 1.6)
        x, y = np.sin(way) * far, 0.25 - np.cos(way) * far * 1.3
        r = rng.uniform(0.015, 0.075) * (1.2 - min(far, 1.0) * 0.7)
        along = ((X - x) * np.sin(way) - (Y - y) * np.cos(way)) / (2.2 if streak else 1.3)
        across = (X - x) * np.cos(way) + (Y - y) * np.sin(way)
        alpha = np.maximum(alpha, 1.0 - step(r * 0.7, r * 1.2, np.hypot(along, across)))
    thick = gaussian_filter(alpha, 5.0)
    rgb = np.array([0.36, 0.03, 0.02]) * (1.15 - 0.6 * thick)[..., None]
    return picture(rgb, alpha * 0.93)


def wound():
    """Goes on cloth: a hole and the blood that soaks in around it."""
    soaked = shape((0, 0.06), 0.62, 0.55, 0.16)
    wet = shape((0, 0.02), 0.36, 0.35, 0.12)
    hole = shape((0, 0), 0.13, 0.05, 0.05)
    return picture(*layers(((0.3, 0.02, 0.015), soaked * 0.85), ((0.2, 0.008, 0.008), wet * 0.95),
                           ((0.03, 0.0, 0.0), hole)))


def puff():
    """Dust and smoke: lumps with light from above, thin at the border."""
    far = np.hypot(X, Y)
    lumps = rough(0.13, 0.06, 0.03)
    alpha = 1.0 - step(0.15, 0.95, far + lumps * 0.45)
    light = 0.82 + gaussian_filter(lumps, 2.0) * 0.18 - Y * 0.14
    return picture(np.repeat(light[..., None], 3, 2), alpha * 0.85)


def mist():
    """Fine spray: a thin cloud with drops in it."""
    far = np.hypot(X, Y)
    alpha = (1.0 - step(0.0, 0.8, far + rough(0.12, 0.05) * 0.35)) * 0.55
    for _ in range(70):
        x, y = rng.normal(size=2) * 0.34
        r = rng.uniform(0.012, 0.05)
        alpha = np.maximum(alpha, (1.0 - step(r * 0.6, r * 1.2, np.hypot(X - x, Y - y))) * 0.95)
    return picture(np.ones((SIZE, SIZE, 3)) * (1.1 - 0.35 * alpha)[..., None], alpha)


def chip():
    """One torn, angular piece."""
    alpha = np.ones((SIZE, SIZE))
    for turn, near in ((0.3, 0.5), (1.6, 0.34), (2.7, 0.6), (4.0, 0.38), (5.2, 0.52)):
        alpha *= 1.0 - step(near - 0.03, near + 0.03, X * np.cos(turn) + Y * np.sin(turn))
    light = 0.8 + 0.35 * step(-0.05, 0.05, X * 0.6 - Y + noise(0.1) * 0.2)
    return picture(np.repeat(light[..., None], 3, 2), alpha)


def save(name, cells, columns):
    rows = [np.hstack(cells[i:i + columns]) for i in range(0, len(cells), columns)]
    image = Image.fromarray((np.vstack(rows) * 255).astype(np.uint8), "RGBA")
    image.save(os.path.join(RESULT, name + ".png"), optimize=True)


# The order is known to Effects.Mark.
save("marks", [stone(), stone(), metal(), wood(), earth(), splat(False), splat(True), splat(True)], 4)
for name, draw in (("wound", wound), ("puff", puff), ("mist", mist), ("chip", chip)):
    save(name, [draw()], 1)
