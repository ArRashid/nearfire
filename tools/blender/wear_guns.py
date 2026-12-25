"""Gives guns with flat colours the look of used metal: rounded edges, bare corners, dirt in nooks.

Usage: blender -b --python tools/blender/wear_guns.py -- <assets/arms> <result folder> <rifle|scope>
Run it after build_guns.py; it reads and writes the finished *.glb.
"""
import math
import sys
import bpy
import numpy as np

FOLDER, RESULT, NAME = sys.argv[-3:]
SIZE = 2048

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=f"{FOLDER}/{NAME}.glb")
parts = [o for o in bpy.data.objects if o.type == "MESH"]
s = bpy.context.scene
s.render.engine = "CYCLES"
s.cycles.device, s.cycles.samples = "CPU", 24
s.view_settings.view_transform = "Standard"
s.render.bake.margin = 8


def bake(output):
    """output: function of (nodes, links, principled of the old material) giving a socket."""
    image = bpy.data.images.new("bake", SIZE, SIZE, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    olds = []
    for m in bpy.data.materials:
        if not m.use_nodes or m.name == "Dots Stroke":
            continue
        n, l = m.node_tree.nodes, m.node_tree.links
        old = next((x for x in n if x.type == "BSDF_PRINCIPLED"), None)
        end = next((x for x in n if x.type == "OUTPUT_MATERIAL"), None)
        if old is None:
            continue
        have = set(n)
        glow = n.new("ShaderNodeEmission")
        l.new(output(n, l, old), glow.inputs[0])
        l.new(glow.outputs[0], end.inputs[0])
        goal = n.new("ShaderNodeTexImage")
        goal.image = image
        n.active = goal
        olds.append((n, l, old, end, have))
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.bake(type="EMIT")
    for n, l, old, end, have in olds:
        for x in [x for x in n if x not in have]:
            n.remove(x)
        l.new(old.outputs[0], end.inputs[0])
    p = np.empty(SIZE * SIZE * 4, "f")
    image.pixels.foreach_get(p)
    return p.reshape(SIZE, SIZE, 4)[..., :3]


def maths(n, l, kind, a, b):
    x = n.new("ShaderNodeVectorMath")
    x.operation = kind
    for i, v in enumerate((a, b)):
        if hasattr(v, "links"):
            l.new(v, x.inputs[i])
        else:
            x.inputs[i].default_value = v
    return x.outputs["Value"] if kind == "DOT_PRODUCT" else x.outputs[0]


def value(socket_name):
    def give(n, l, old):
        socket = old.inputs[socket_name]
        if socket.links:
            return socket.links[0].from_socket
        x = n.new("ShaderNodeRGB")
        v = socket.default_value
        x.outputs[0].default_value = tuple(v) if hasattr(v, "__len__") else (v, v, v, 1)
        return x.outputs[0]
    return give


def bevel(radius):
    def give(n, l, _):
        x = n.new("ShaderNodeBevel")
        x.samples = 12
        x.inputs["Radius"].default_value = radius
        return x.outputs[0]
    return give


def edges(radius):
    """0 on flat metal, more where the rounded normal leaves the real one."""
    def give(n, l, old):
        g = n.new("ShaderNodeNewGeometry")
        return maths(n, l, "DOT_PRODUCT", bevel(radius)(n, l, old), g.outputs["Normal"])
    return give


def nooks(n, l, _):
    x = n.new("ShaderNodeAmbientOcclusion")
    x.samples = 16
    x.inputs["Distance"].default_value = 0.035
    return x.outputs["Color"]


def noise(scale, stretch=(1, 1, 1), detail=8.0):
    def give(n, l, _):
        c, m, x = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeMapping"), n.new("ShaderNodeTexNoise")
        l.new(c.outputs["Object"], m.inputs[0])
        m.inputs["Scale"].default_value = stretch
        l.new(m.outputs[0], x.inputs["Vector"])
        x.inputs["Scale"].default_value, x.inputs["Detail"].default_value = scale, detail
        return x.outputs[0]
    return give


def tangent_normal(radius):
    """Rounded edges as a normal map in the layout of the gun."""
    image = bpy.data.images.new("normal", SIZE, SIZE, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    olds = []
    for m in bpy.data.materials:
        if not m.use_nodes:
            continue
        n, l = m.node_tree.nodes, m.node_tree.links
        old = next((x for x in n if x.type == "BSDF_PRINCIPLED"), None)
        if old is None:
            continue
        had = old.inputs["Normal"].links[0].from_socket if old.inputs["Normal"].links else None
        x = n.new("ShaderNodeBevel")
        x.samples = 16
        x.inputs["Radius"].default_value = radius
        if had:
            l.new(had, x.inputs["Normal"])
        l.new(x.outputs[0], old.inputs["Normal"])
        goal = n.new("ShaderNodeTexImage")
        goal.image = image
        n.active = goal
        olds.append((l, old, had))
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
    p = np.empty(SIZE * SIZE * 4, "f")
    image.pixels.foreach_get(p)
    return p.reshape(SIZE, SIZE, 4)[..., :3]


def soft(x, low, high):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


base = bake(value("Base Color")).mean(2)  # Linear light
metal = bake(value("Metallic")).mean(2) if NAME == "rifle" else np.ones((SIZE, SIZE), "f")
edge = 1.0 - bake(edges(0.0016))[..., 0]
wide = 1.0 - bake(edges(0.005))[..., 0]
shade = bake(nooks).mean(2)
cloud = bake(noise(28.0)).mean(2)
fine = bake(noise(260.0, (1, 1, 1), 3.0)).mean(2)
scratch = bake(noise(90.0, (6.0, 0.5, 2.0), 4.0)).mean(2)
bumps = tangent_normal(0.0011)
print("@ base", base.mean(), "metal", metal.mean(), "edge", np.percentile(edge, [50, 90, 99]), "shade", np.percentile(shade, [5, 50]))

bright = base > 0.18  # Bolt and pins of bare steel stay as they are.
is_metal = np.clip(metal, 0, 1)
if NAME == "rifle":  # The packed picture holds metal in its blue channel.
    blue = bake(value("Metallic"))
    is_metal = soft(blue.max(2), 0.4, 0.6) if blue.max() > 0 else is_metal
# Linear colours: anodised aluminium, slightly blue; polymer, slightly warm.
colour = np.where(is_metal[..., None] > 0.5, np.array((0.044, 0.046, 0.050)), np.array((0.028, 0.027, 0.026)))
colour = np.where(bright[..., None], np.array((0.34, 0.34, 0.35)), colour)
colour = colour * (0.72 + 0.56 * soft(cloud, 0.3, 0.7))[..., None] * (0.86 + 0.28 * fine)[..., None]
worn = soft(edge * 3.2 + (cloud - 0.5) * 0.75 + (scratch - 0.5) * 0.5, 0.18, 0.62) * np.where(is_metal > 0.5, 0.62, 0.22)
rubbed = soft(wide * 1.6 + (cloud - 0.5) * 0.6, 0.12, 0.7) * np.where(is_metal > 0.5, 0.15, 0.10)
lines = soft(scratch, 0.66, 0.74) * soft(cloud, 0.5, 0.62) * 0.22 * (is_metal > 0.5)
steel = np.array((0.36, 0.35, 0.335))
for share in (rubbed, lines, worn):
    colour = colour * (1 - share[..., None]) + steel * share[..., None]
dust = (1 - soft(shade, 0.25, 0.85)) * soft(cloud, 0.35, 0.65) * 0.22
colour = colour * (1 - dust[..., None]) + np.array((0.085, 0.07, 0.052)) * dust[..., None]
colour = colour * (0.35 + 0.65 * soft(shade, 0.05, 0.9))[..., None]
rough = np.where(is_metal > 0.5, 0.50, 0.68) + (cloud - 0.5) * 0.35 + (fine - 0.5) * 0.15 - worn * 0.16 + dust * 0.8
rough = np.clip(np.where(bright, 0.32, rough), 0.24, 0.95)
shine = np.clip(np.where(is_metal > 0.5, 0.35, 0.0) + worn * 0.5 + bright * 0.4, 0, 1)

encoded = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.clip(colour, 1e-6, 1) ** (1 / 2.4) - 0.055)


def picture(name, p, size, colour_space):
    i = bpy.data.images.new(name, SIZE, SIZE)
    i.colorspace_settings.name = colour_space
    full = np.ones((SIZE, SIZE, 4), "f")
    full[..., :3] = p
    i.pixels.foreach_set(np.clip(full, 0, 1).reshape(-1))
    i.scale(size, size)
    i.pack()
    return i


m = bpy.data.materials.new(NAME)
m.use_nodes = True
n, l = m.node_tree.nodes, m.node_tree.links
out = next(x for x in n if x.type == "BSDF_PRINCIPLED")


def tex(i):
    t = n.new("ShaderNodeTexImage")
    t.image = i
    return t.outputs[0]


l.new(tex(picture(NAME + "_colour", encoded, 1024, "sRGB")), out.inputs["Base Color"])
split = n.new("ShaderNodeSeparateColor")
l.new(tex(picture(NAME + "_metallic", np.stack([np.ones_like(rough), rough, shine], 2), 1024, "Non-Color")), split.inputs[0])
l.new(split.outputs[1], out.inputs["Roughness"])
l.new(split.outputs[2], out.inputs["Metallic"])
bump = n.new("ShaderNodeNormalMap")
l.new(tex(picture(NAME + "_normal", bumps, 1024, "Non-Color")), bump.inputs["Color"])
l.new(bump.outputs[0], out.inputs["Normal"])
for o in parts:
    o.data.materials.clear()
    o.data.materials.append(m)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=f"{RESULT}/{NAME}.glb", export_animations=False, export_image_format="JPEG", export_image_quality=92)
