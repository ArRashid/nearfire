"""Draws the Nearfire logo, app icon and start picture into assets/brand.

Usage: python tools/build_brand.py <Barlow-ExtraBold.ttf>
Needs Pillow. The font: https://github.com/google/fonts/tree/main/ofl/barlow
"""
import math
import sys

from PIL import Image, ImageDraw, ImageFont

OUT = "assets/brand/"
BLACK, AMBER, WHITE = (14, 17, 13), (255, 197, 61), (242, 240, 232)
FINE = 4  # Drawn this much bigger, then made smaller, for smooth edges.


def bullet(draw, x, top, width, height, color):
    """A cartridge standing upright: tip, case, groove and rim."""
    half, shoulder = width / 2, top + height * 0.40
    side = [(half * math.sqrt(1 - (1 - i / 40) ** 2.0) * 0.86, top + (shoulder - top) * i / 40) for i in range(41)]
    draw.polygon([(x - w, y) for w, y in side] + [(x + w, y) for w, y in reversed(side)], fill=color)
    gap = height * 0.035
    draw.rectangle((x - half, shoulder + gap, x + half, top + height * 0.86), fill=color)
    draw.rectangle((x - half * 0.8, top + height * 0.86, x + half * 0.8, top + height * 0.90), fill=color)
    draw.rectangle((x - half, top + height * 0.90, x + half, top + height), fill=color)


def mark(size, share, color, waves):
    """The sign: a bullet that sends like Wi-Fi. Share is the part of the picture it fills."""
    big = size * FINE
    picture = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(picture)
    tall = big * share
    top = (big - tall) / 2
    tip = top + tall * 0.36
    bullet(draw, big / 2, tip, tall * 0.30, tall * 0.64, color)
    line = tall * 0.08
    for radius in (0.21, 0.36):
        r = tall * radius
        center = tip + tall * 0.02
        draw.arc((big / 2 - r, center - r, big / 2 + r, center + r), 222, 318, fill=waves, width=round(line))
        for angle in (222, 318):  # Round ends.
            x = big / 2 + (r - line / 2) * math.cos(math.radians(angle))
            y = center + (r - line / 2) * math.sin(math.radians(angle))
            draw.ellipse((x - line / 2, y - line / 2, x + line / 2, y + line / 2), fill=waves)
    return picture.resize((size, size), Image.LANCZOS)


def ground(size):
    """Near-black with a warm glow in the middle."""
    small = Image.new("RGB", (108, 108))
    for y in range(108):
        for x in range(108):
            glow = max(0.0, 1 - math.hypot(x - 54, y - 50) / 62) ** 1.6 * 0.20
            small.putpixel((x, y), tuple(round(a + (b - a) * glow) for a, b in zip(BLACK, AMBER)))
    return small.resize((size, size), Image.BICUBIC).convert("RGBA")


def word(height, font_file):
    """NEARFIRE, with the bullet as the I."""
    font = ImageFont.truetype(font_file, height * FINE)
    top, bottom = font.getbbox("E")[1], font.getbbox("E")[3]
    track, tall = height * FINE * 0.045, bottom - top
    picture = Image.new("RGBA", (height * FINE * 8, tall), (0, 0, 0, 0))
    draw, x = ImageDraw.Draw(picture), 0.0
    for letter in "NEARF|RE":
        if letter == "|":
            wide = tall * 0.27
            bullet(draw, x + wide / 2 + track * 0.3, 0, wide, tall, AMBER)
            x += wide + track * 1.6
        else:
            draw.text((x - font.getbbox(letter)[0], -top), letter, font=font, fill=WHITE)
            x += font.getbbox(letter)[2] - font.getbbox(letter)[0] + track
    picture = picture.crop((0, 0, round(x - track), tall))
    return picture.resize((picture.width // FINE, picture.height // FINE), Image.LANCZOS)


front = mark(432, 0.60, AMBER, WHITE)  # Android cuts off all but the middle two thirds.
front.save(OUT + "icon_front.png")
ground(432).save(OUT + "icon_back.png")
mark(432, 0.60, (255, 255, 255), (255, 255, 255)).save(OUT + "icon_plain.png")
whole = ground(512)
whole.alpha_composite(mark(512, 0.74, AMBER, WHITE))
corners = Image.new("L", (2048, 2048), 0)
ImageDraw.Draw(corners).rounded_rectangle((0, 0, 2047, 2047), 400, fill=255)
whole.putalpha(corners.resize((512, 512), Image.LANCZOS))
whole.save(OUT + "icon.png")
whole.resize((192, 192), Image.LANCZOS).save(OUT + "icon_192.png")
logo = word(230, sys.argv[1])
logo.save(OUT + "logo.png")
splash = Image.new("RGBA", (1280, 720), BLACK + (255,))
sign = mark(300, 0.95, AMBER, WHITE)
splash.alpha_composite(sign, (490, 150))
line = logo.resize((620, round(logo.height * 620 / logo.width)), Image.LANCZOS)
splash.alpha_composite(line, (330, 490))
splash.convert("RGB").save(OUT + "splash.png")
print("logo", logo.size)
