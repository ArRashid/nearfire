"""Sets how Godot imports the realistic assets: compressed textures with mipmaps, small normal maps.

Usage: python tools/set_imports.py   (then: godot --headless --path . --import)
"""
import glob
import re

# Things too small on the screen for large pictures.
SMALL = ("accesories", "scope_", "ammo_box", "medical_box", "tyre", "grenade", "stump", "log_", "generator",
         "quiver", "boulder", "cannon", "sack", "lamp", "hydrant", "trash", "power_box", "road_block", "compressor",
         "bench")

for path in [p for f in ("soldiers", "arms", "world", "surfaces", "effects") for p in glob.glob(f"assets/{f}/*.import")]:
    text = old = open(path, encoding="utf-8").read()

    def put(key, value):
        global text
        text = re.sub(rf"^{re.escape(key)}=.*$", f"{key}={value}", text, flags=re.M)

    if 'importer="texture"' in text:
        name = path.lower()
        normal = "nor" in name
        put("compress/mode", 2)
        put("mipmaps/generate", "true")
        put("detect_3d/compress_to", 0)
        put("compress/normal_map", 1 if normal else 2)
        extra = normal or "arm_1k" in name or "metallic" in name or "spec" in name
        put("process/size_limit", 512 if extra or any(small in name for small in SMALL) else 0)
        if "sky" in name:
            put("mipmaps/generate", "false")
    elif path.endswith("moves.glb.import"):
        text = text.replace('importer="scene"', 'importer="animation_library"').replace(
            'type="PackedScene"', 'type="AnimationLibrary"').replace("moves.glb-", "moves.glb-")
    elif path.endswith(("pine.glb.import", "broad.glb.import", "plants.glb.import")):
        put("meshes/generate_lods", "false")  # Cards of leaves; they bring their own far versions.
    elif "soldiers" in path:
        put("animation/import", "false")
    if text != old:
        open(path, "w", encoding="utf-8", newline="\n").write(text)
        print(path)

# The control pictures stay sharp and smooth at every button size.
for path in glob.glob("assets/touch/*.import"):
    old = open(path, encoding="utf-8").read()
    text = re.sub(r"^mipmaps/generate=.*$", "mipmaps/generate=true", old, flags=re.M)
    if text != old:
        open(path, "w", encoding="utf-8", newline="\n").write(text)
        print(path)

# The pictures of the maps are shown large and small, so they need mipmaps too.
for path in glob.glob("assets/maps/*.import"):
    old = open(path, encoding="utf-8").read()
    text = re.sub(r"^mipmaps/generate=.*$", "mipmaps/generate=true", old, flags=re.M)
    text = re.sub(r"^compress/mode=.*$", "compress/mode=1", text, flags=re.M)
    text = re.sub(r"^compress/lossy_quality=.*$", "compress/lossy_quality=0.7", text, flags=re.M)
    if text != old:
        open(path, "w", encoding="utf-8", newline="\n").write(text)
        print(path)
