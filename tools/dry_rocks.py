"""Makes dry, grey versions of the photographed rocks, which are wet and nearly black.

Usage: python -I tools/dry_rocks.py assets/world
Needs pillow. Run it after Godot has imported rock_a.glb and rock_b.glb.
"""
import glob
import sys

from PIL import Image, ImageEnhance, ImageOps

for rock in ("rock_a", "rock_b"):
    source = glob.glob(f"{sys.argv[1]}/{rock}_*diff*.jpg")[0]
    picture = Image.open(source).convert("RGB").resize((512, 512))
    picture = ImageOps.autocontrast(ImageEnhance.Color(picture).enhance(0.3), cutoff=2)
    picture = Image.blend(picture, Image.new("RGB", picture.size, (138, 132, 120)), 0.55)
    picture.save(f"{sys.argv[1]}/{rock}_dry.jpg", quality=90)
