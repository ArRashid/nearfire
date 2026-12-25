"""Trees, bushes and plants for the open maps: assets/world/{pine,oak,bush_b,plants}.glb and their
pictures assets/surfaces/{pine,broad,plants}_leaves.png.

Usage: blender -b --python tools/blender/build_trees.py -- <download folder> <assets folder> <pine,broad,plants>
Real branches with every leaf are drawn into one picture per kind. Together with a strip of bark and
a drawing of the whole tree for far away, that makes one draw call per tree. The branches grow
towards points of the crown (space colonization). Corner colours: red is light, green 1 on leaves,
blue how far the wind moves it.
"""
import math
import os
import random
import sys
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from build_world import arrays, built, empty, meshes

SOURCE, RESULT, WHAT = sys.argv[-3:]
SIZE = 1024
SHOT = f"{SOURCE}/shot.png"


# --- Pictures -------------------------------------------------------------------

def lit_leaf(m, shade):
    """Plain colour times the shade between the leaves, cut out where the picture is black."""
    n, l = m.node_tree.nodes, m.node_tree.links
    colour = next((x for x in n if x.type == "TEX_IMAGE" and x.image and "diff" in x.image.name.lower()), None)
    end = next((x for x in n if x.type == "OUTPUT_MATERIAL"), None)
    if colour is None or end is None:
        return
    glow, clear, mix = n.new("ShaderNodeEmission"), n.new("ShaderNodeBsdfTransparent"), n.new("ShaderNodeMixShader")
    dark = n.new("ShaderNodeAmbientOcclusion")
    dark.samples = 8
    dark.inputs["Distance"].default_value = shade
    times = n.new("ShaderNodeMix")
    times.data_type, times.blend_type = "RGBA", "MULTIPLY"
    times.inputs[0].default_value = 0.75
    l.new(colour.outputs[0], times.inputs[6])
    l.new(dark.outputs["Color"], times.inputs[7])
    l.new(times.outputs[2], glow.inputs[0])
    cut = n.new("ShaderNodeMath")
    cut.operation = "GREATER_THAN"
    cut.inputs[1].default_value = 0.012
    l.new(colour.outputs[0], cut.inputs[0])
    l.new(cut.outputs[0], mix.inputs[0])
    l.new(clear.outputs[0], mix.inputs[1])
    l.new(glow.outputs[0], mix.inputs[2])
    l.new(mix.outputs[0], end.inputs["Surface"])


def shoot(objects, middle, width, height, columns, rows, way=(0, 1, 0), up=(0, 0, 1), samples=24):
    """An orthographic picture as an array, bottom row first."""
    s = bpy.context.scene
    for o in bpy.data.objects:
        o.hide_render = o not in objects
    cd = bpy.data.cameras.new("c")
    cd.type, cd.clip_end = "ORTHO", 200
    cd.ortho_scale = max(width, height)
    c = bpy.data.objects.new("c", cd)
    s.collection.objects.link(c)
    way, up = Vector(way).normalized(), Vector(up).normalized()
    side = way.cross(up).normalized()
    c.matrix_world = Matrix.Translation(Vector(middle) - way * 60) @ Matrix((side, side.cross(way), -way)).transposed().to_4x4()
    s.camera = c
    s.render.engine = "CYCLES"
    s.cycles.device, s.cycles.samples = "CPU", samples
    s.cycles.transparent_max_bounces = 24
    s.view_settings.view_transform = "Standard"
    s.render.film_transparent = True
    s.render.resolution_x, s.render.resolution_y = columns, rows
    s.render.image_settings.file_format, s.render.image_settings.color_mode = "PNG", "RGBA"
    s.render.filepath = SHOT
    bpy.ops.render.render(write_still=True)
    i = bpy.data.images.load(SHOT, check_existing=False)
    p = np.empty(columns * rows * 4, "f")
    i.pixels.foreach_get(p)
    bpy.data.images.remove(i)
    p = p.reshape(rows, columns, 4)
    print("  shot", columns, rows, "filled", round(float((p[..., 3] > 0.5).mean()), 2))
    return p


def fill_holes(p):
    """Leaf colour behind the holes, or the edges turn black in the distance."""
    colour, a = p[..., :3] * (p[..., 3:] > 0.25), (p[..., 3:] > 0.25).astype("f")
    result, done = p[..., :3].copy(), p[..., 3] > 0.25
    for step in (1, 2, 4, 8, 16, 32, 64):
        for axis in (0, 1):
            colour = colour + np.roll(colour, step, axis) + np.roll(colour, -step, axis)
            a = a + np.roll(a, step, axis) + np.roll(a, -step, axis)
        new = (~done) & (a[..., 0] > 0)
        result[new] = (colour / np.maximum(a, 1e-6))[new]
        done |= new
        colour, a = result * done[..., None], done[..., None].astype("f")
    p[..., :3] = result
    return p


class Atlas:
    def __init__(self, size=SIZE):
        self.size, self.p = size, np.zeros((size, size, 4), "f")

    def put(self, picture, x, y):
        h, w = picture.shape[:2]
        for edge in (np.s_[:4], np.s_[-4:]):  # Clear borders, or neighbours show as thin lines.
            if w > 128 or h < self.size:
                picture[edge, :, 3] = 0.0
                picture[:, edge, 3] = 0.0
        self.p[y:y + h, x:x + w] = picture

    def bark(self, name, light=1.0, wide=128):
        i = bpy.data.images.load(f"{SOURCE}/ph/tex/{name}_Diffuse.jpg")
        i.scale(self.size, self.size)
        p = np.empty(self.size * self.size * 4, "f")
        i.pixels.foreach_get(p)
        p = p.reshape(self.size, self.size, 4)
        # Twice as wide as the strip, squeezed; the sides are blended so that the seam does not show.
        q = p[:, :wide * 4].reshape(self.size, wide, 4, 4).mean(2) * light
        t = np.linspace(0, 1, wide // 4)[None, :, None]
        q[:, -(wide // 4):] = q[:, -(wide // 4):] * (1 - t) + q[:, :wide // 4][:, ::-1] * t
        q[..., 3] = 1.0
        self.put(q, 0, 0)

    def save(self, name):
        # Every region fills its own holes, so that nothing bleeds over.
        i = bpy.data.images.new(name, self.size, self.size, alpha=True)
        i.pixels.foreach_set(np.clip(self.p, 0, 1).reshape(-1))
        i.filepath_raw = f"{RESULT}/surfaces/{name}.png"
        i.file_format = "PNG"
        i.save()


# --- Meshes ---------------------------------------------------------------------

class Plant:
    def __init__(self):
        self.co, self.faces, self.uv, self.normal, self.colour = [], [], [], [], []

    def face(self, points, uv, normals, colours):
        start = len(self.co)
        self.co += [Vector(p) for p in points]
        self.faces.append(tuple(range(start, len(self.co))))
        self.uv += uv
        self.normal += [Vector(n).normalized() for n in normals]
        self.colour += colours

    def limb(self, path, radii, sides, light=1.0, per_metre=0.25):
        """A tube along points; bark from the strip at the left of the picture."""
        path = [Vector(p) for p in path]
        rings, run = [], 0.0
        side = None
        for i, p in enumerate(path):
            way = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            side = way.orthogonal().normalized() if side is None else (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            if i:
                run += (p - path[i - 1]).length
            rings.append([(p + (side * math.cos(math.tau * k / sides) + up * math.sin(math.tau * k / sides)) * radii[i],
                           side * math.cos(math.tau * k / sides) + up * math.sin(math.tau * k / sides), run * per_metre) for k in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                four = (a[k], a[j], b[j], b[k])
                u0, u1 = 0.004 + 0.116 * k / sides, 0.004 + 0.116 * (k + 1) / sides
                self.face([x[0] for x in four], [(u0, a[k][2]), (u1, a[j][2]), (u1, b[j][2]), (u0, b[k][2])],
                          [x[1] for x in four], [(light, 0.0, min(0.6, max(0.0, x[0].z - 2.0) * 0.04), 1.0) for x in four])

    def card(self, corners, cell, normals, light, sway, flip=False):
        """cell: x, y, width, height in the picture, from 0 to 1."""
        x, y, w, h = cell
        x, y, w, h = x + 0.002, y + 0.002, w - 0.004, h - 0.004
        us = [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]
        if flip:
            us = [us[1], us[0], us[3], us[2]]
        light = light if isinstance(light, (list, tuple)) else [light] * 4
        sway = sway if isinstance(sway, (list, tuple)) else [sway] * 4
        self.face(corners, us, normals, [(a, 1.0, b, 1.0) for a, b in zip(light, sway)])

    def build(self, name, material):
        m = bpy.data.meshes.new(name)
        m.from_pydata([tuple(p) for p in self.co], [], self.faces)
        m.uv_layers.new(name="UVMap").data.foreach_set("uv", [x for p in self.uv for x in p])
        m.color_attributes.new("Color", "FLOAT_COLOR", "CORNER").data.foreach_set("color", [x for c in self.colour for x in c])
        m.materials.append(bpy.data.materials.get(material) or bpy.data.materials.new(material))
        for p in m.polygons:
            p.use_smooth = True
        m.normals_split_custom_set([tuple(n) for n in self.normal])
        o = bpy.data.objects.new(name, m)
        bpy.context.scene.collection.objects.link(o)
        c = np.array([tuple(p) for p in self.co])
        print("@size", name, (c.max(0) - c.min(0)).round(2), "from", c.min(0).round(2), "triangles", sum(len(f) - 2 for f in self.faces))
        return o


def export(name, objects):
    for o in list(bpy.data.objects):
        if o not in objects:
            bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=f"{RESULT}/world/{name}.glb", export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)


def textured(name, material, picture):
    """The finished plant with its picture, only to draw it for far away."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    n.clear()
    t = n.new("ShaderNodeTexImage")
    t.image = picture
    glow, clear, mix = n.new("ShaderNodeEmission"), n.new("ShaderNodeBsdfTransparent"), n.new("ShaderNodeMixShader")
    c = n.new("ShaderNodeVertexColor")
    c.layer_name = "Color"
    parts = n.new("ShaderNodeSeparateColor")
    l.new(c.outputs[0], parts.inputs[0])
    times = n.new("ShaderNodeVectorMath")
    times.operation = "SCALE"
    l.new(t.outputs[0], times.inputs[0])
    l.new(parts.outputs[0], times.inputs["Scale"])
    l.new(times.outputs[0], glow.inputs[0])
    cut = n.new("ShaderNodeMath")
    cut.operation = "GREATER_THAN"
    cut.inputs[1].default_value = 0.45
    l.new(t.outputs[1], cut.inputs[0])
    l.new(cut.outputs[0], mix.inputs[0])
    l.new(clear.outputs[0], mix.inputs[1])
    l.new(glow.outputs[0], mix.inputs[2])
    l.new(mix.outputs[0], n.new("ShaderNodeOutputMaterial").inputs[0])
    return m


def picture_of(atlas):
    i = bpy.data.images.new("now", atlas.size, atlas.size, alpha=True)
    i.pixels.foreach_set(np.clip(atlas.p, 0, 1).reshape(-1))
    i.pack()
    return i


def far_picture(atlas, o, wide, high, cell):
    """Draws the near model into its cell (pixels) of the picture."""
    real = list(o.data.materials)
    o.data.materials.clear()
    o.data.materials.append(textured("far", None, picture_of(atlas)))
    x, y, w, h = cell
    shot = shoot([o], (0, 0, high / 2), wide, high, w, h, samples=32)
    a = shot[..., 3:]
    shot[..., 3:] = np.clip((a - 0.2) * 1.7, 0, 1)  # Thin twigs would vanish from afar.
    atlas.put(fill_holes(shot), x, y)
    o.data.materials.clear()
    o.data.materials.append(real[0])


def far_cards(name, material, wide, high, cell, planes=2):
    p = Plant()
    x, y, w, h = [c / SIZE for c in cell]
    for i in range(planes):
        a = math.pi * i / planes + 0.4
        s = Vector((math.cos(a), math.sin(a), 0)) * wide / 2
        corners = [-s, s, s + Vector((0, 0, high)), -s + Vector((0, 0, high))]
        normals = [c.normalized() * 0.6 + Vector((0, 0, 0.7)) for c in (-s, s, s, -s)]
        p.card(corners, (x, y, w, h), normals, [0.62, 0.62, 0.86, 0.86], [0, 0, 0.5, 0.5])
    return p.build(name, material)


# --- Conifers -------------------------------------------------------------------

def spray(atlas):
    """Two real fir branches from above, tip upwards in the picture."""
    empty()
    bpy.ops.import_scene.gltf(filepath=f"{SOURCE}/ph/fir_sapling_medium/fir_sapling_medium.gltf")
    big = next(o for o in meshes() if "_a_" in o.name)
    materials = list(big.data.materials)
    co, tri, uv, mat = arrays(big)
    trunk = co[(co[:, 2] > 0.3) & (co[:, 2] < 1.0) & (np.hypot(co[:, 0], co[:, 1]) < 0.25)][:, :2].mean(0)
    middle = co[tri].mean(1)
    around = np.arctan2(middle[:, 1] - trunk[1], middle[:, 0] - trunk[0])
    out = np.hypot(middle[:, 0] - trunk[0], middle[:, 1] - trunk[1])
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for m in materials:
        lit_leaf(m, 0.12)
    random.seed(6)
    long = 2.3
    for number, (low, high) in enumerate(((1.6, 3.0), (3.0, 4.4))):
        # Several branches from all around the tree, turned onto each other: one alone is too thin.
        layers, taken = [], []
        for layer in range(9):
            def load(a):
                if any(abs(np.angle(np.exp(1j * (a - t)))) < 0.42 for t in taken):
                    return -1
                return ((np.abs(np.angle(np.exp(1j * (around - a)))) < 0.25) & (middle[:, 2] > low) & (middle[:, 2] < high) & (out > 1.0)).sum()
            best = max(np.arange(-math.pi, math.pi, 0.1), key=load)
            taken.append(best)
            turn = np.angle(np.exp(1j * (around - best)))
            chosen = (np.abs(turn * out) < 0.42) & (np.abs(turn) < 1.0) & (middle[:, 2] > low) & (middle[:, 2] < high) & (out > 0.12)
            reach = float(np.percentile(out[chosen], 99))
            o = built("spray", co, tri[chosen], uv[chosen], mat[chosen], materials)
            size = random.uniform(0.62, 0.8) if layer else 1.0
            jitter = random.uniform(-0.38, 0.38) if layer else 0.0
            start = random.uniform(0.0, 0.42) * long if layer else 0.0
            o.matrix_world = Matrix.Translation((0, start, layer * -0.02)) @ Matrix.Rotation(math.pi / 2 - best + jitter, 4, "Z") @ \
                Matrix.Scale(size * long / reach, 4) @ Matrix.Translation((-trunk[0], -trunk[1], -low))
            layers.append(o)
        bpy.context.view_layer.update()
        shot = shoot(layers, (0, long / 2 + 0.08, 0), long * 1.12 * 448 / 512, long * 1.12, 448, 512, way=(0, 0, -1), up=(0, 1, 0))
        shot[..., :3] = np.clip(shot[..., :3] * (1.0, 1.02, 0.9), 0, 1)
        atlas.put(fill_holes(shot), 128, number * 512)
        for o in layers:
            bpy.data.objects.remove(o)


def conifer(name, high, bare, wide, whorls, per, sides, full, seed):
    """full: folded branches in two pieces; otherwise flat pairs."""
    random.seed(seed)
    p = Plant()
    lean = Vector((random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12), 0))
    def axis(z):
        return lean * math.sin(z / high * 3.0) + Vector((0, 0, z))
    thick = high * 0.0155
    steps = 7 if full else 3
    path = [axis(z) for z in [-0.3, 0.35] + [high * (i + 1) / steps for i in range(steps)]] if full else [axis(-0.3), axis(high / 2), axis(high)]
    p.limb(path, [thick * 1.35 if q.z < 0 else thick * (1.02 - 0.95 * q.z / high) for q in path], sides)
    for i in range(whorls):
        t = i / (whorls - 1)
        z = bare + (high - bare - 0.35) * t ** 0.92
        reach = wide * ((1 - t) ** 0.8 * (0.72 + 0.28 * min(1.0, t * 6)) + 0.10)
        many = max(3, round(per * (1 - 0.35 * t)))
        for j in range(many):
            a = math.tau * (j + random.uniform(-0.25, 0.25)) / many + i * 2.4
            long = reach * random.uniform(0.78, 1.12)
            way, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
            lift = 0.75 * t ** 1.5 - 0.22 + random.uniform(-0.08, 0.08)  # Hanging below, rising at the top.
            half = min(long * 0.38, 0.85) * (1.35 if not full else 1.05)
            fold = half * 0.6
            root = axis(z + random.uniform(-0.12, 0.12)) + way * thick * 0.4
            mid = root + way * long * 0.5 + Vector((0, 0, long * 0.5 * (lift + 0.16)))
            tip = root + way * long + Vector((0, 0, long * (lift - 0.10)))
            cell = (0.125, 0.5 * random.randrange(2), 0.4375, 0.5)
            x, y, w, h = cell
            # Dark next to the trunk and below, light at the tips
            inner, outer = 0.38 + 0.25 * t, 0.86 + 0.16 * t
            up = Vector((0, 0, 1))
            points = [(root, inner, 0.15, 0.0), (mid, (inner + outer) / 2, 0.45, 0.5), (tip, outer, 1.0, 1.0)] if full else \
                [(root, inner, 0.15, 0.0), (tip, outer, 1.0, 1.0)]
            for s in (-1, 1):
                for (c, l0, w0, v0), (d, l1, w1, v1) in zip(points, points[1:]):
                    e0, e1 = side * s * half - up * fold, side * s * half - up * fold
                    corners = [c, c + e0, d + e1, d]
                    centre, edge = x + w / 2, x + w / 2 + s * w / 2
                    normal = [(way * 0.35 + up * 0.9), (way * 0.3 + up * 0.6 + side * s * 0.6), (way * 0.7 + up * 0.5 + side * s * 0.5), (way * 0.7 + up * 0.7)]
                    us = [(centre, y + h * v0), (edge, y + h * v0), (edge, y + h * v1), (centre, y + h * v1)]
                    p.face(corners, us, normal, [(l0, 1, w0, 1), (l0 * 0.92, 1, w0, 1), (l1 * 0.95, 1, w1, 1), (l1, 1, w1, 1)])
    # The leader at the top
    for i in range(2 if full else 1):
        a = i * math.pi / 2
        s = Vector((math.cos(a), math.sin(a), 0)) * wide * 0.16
        low, top = axis(high - wide * 0.62), axis(high) + Vector((0, 0, 0.25))
        p.card([low - s, low + s, top + s, top - s], (0.125, 0, 0.4375, 0.5), [Vector((0, 0, 1)) + s] * 4, [0.8, 0.8, 1, 1], 0.8)
    return p.build(name, "pine_leaves")


def pine():
    atlas = Atlas()
    spray(atlas)
    atlas.bark("pine_bark", 0.8)
    empty()
    kept = []
    for title, high, bare, wide, whorls, per, cell, seed in (
            ("", 12.0, 2.3, 2.5, 21, 6, (576, 0, 448, 640), 5), ("Small", 5.5, 0.5, 1.6, 13, 5, (576, 640, 288, 384), 9)):
        near = conifer(title + "Near", high, bare, wide, whorls, per, 8 if not title else 6, True, seed)
        mid = conifer(title + "Mid", high, bare, wide, round(whorls * 0.55), per - 1, 4, False, seed)
        tall = high + 0.4
        far_picture(atlas, near, tall * cell[2] / cell[3], tall, cell)
        kept += [near, mid, far_cards(title + "Far", "pine_leaves", tall * cell[2] / cell[3], tall, cell)]
    atlas.save("pine_leaves")
    export("pine", kept)


# --- Broadleaf trees ------------------------------------------------------------

def clump(atlas, folder, x, y, size, radius, low, light=1.0, seed=0):
    """Twigs with their leaves from the outside of a crown."""
    empty()
    bpy.ops.import_scene.gltf(filepath=f"{SOURCE}/ph/{folder}/{folder}.gltf")
    big = max(meshes(), key=lambda o: len(o.data.polygons))
    materials = list(big.data.materials)
    co, tri, uv, mat = arrays(big)
    middle = co[tri].mean(1)
    leaves = mat == next(i for i, m in enumerate(materials) if "leaves" in m.name)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for m in materials:
        lit_leaf(m, radius * 0.35)
    points = middle[leaves]
    points = points[points[:, 2] > low]
    rng = np.random.default_rng(seed)
    best, score = None, 0
    for at in points[rng.integers(0, len(points), 160)]:
        amount = (np.linalg.norm(points - at, axis=1) < radius * 0.75).sum()
        if amount > score:
            best, score = at, amount
    # Ragged, or the clump would be a disc.
    away = middle - best
    angle = np.arctan2(away[:, 2], away[:, 0])
    limit = radius * (0.86 + 0.09 * np.sin(angle * 5 + seed) + 0.06 * np.sin(angle * 11 + 1.3))
    chosen = np.linalg.norm(away, axis=1) < limit
    o = built("clump", co, tri[chosen], uv[chosen], mat[chosen], materials)
    shot = shoot([o], best, radius * 2, radius * 2, size, size)
    shot[..., :3] = np.clip(shot[..., :3] * np.array(light), 0, 1)
    atlas.put(fill_holes(shot), x, y)


def grow(crowns, trunk, step=0.5, seed=1, amount=420, lean=(0, 0)):
    """Space colonization: the tree reaches for points in its crown."""
    rng = np.random.default_rng(seed)
    goals = []
    for (cx, cy, cz), (rx, ry, rz), share in crowns:
        while True:
            q = rng.uniform(-1, 1, (int(amount * share * 3), 3))
            q = q[(np.linalg.norm(q, axis=1) < 1) & (np.linalg.norm(q, axis=1) > 0.35)][: int(amount * share)]
            break
        goals.append(q * (rx, ry, rz) + (cx, cy, cz))
    goals = np.concatenate(goals)
    nodes, parent = [np.array((0.0, 0.0, 0.0))], [-1]
    while nodes[-1][2] < trunk:
        nodes.append(nodes[-1] + np.array((lean[0] + rng.normal(0, 0.05), lean[1] + rng.normal(0, 0.05), 1.0)) * step)
        parent.append(len(nodes) - 2)
    for _ in range(70):
        if not len(goals):
            break
        have = np.array(nodes)
        far = np.linalg.norm(goals[:, None] - have[None], axis=2)
        near = far.argmin(1)
        ways = {}
        for g, k in enumerate(near):
            if far[g, k] < 5.5:
                ways.setdefault(k, []).append((goals[g] - have[k]) / far[g, k])
        for k, w in ways.items():
            v = np.mean(w, 0) + rng.normal(0, 0.12, 3)
            new = have[k] + v / np.linalg.norm(v) * step
            if np.linalg.norm(have - new, axis=1).min() > step * 0.4:
                nodes.append(new)
                parent.append(k)
        now = np.array(nodes)
        goals = goals[np.linalg.norm(goals[:, None] - now[None], axis=2).min(1) > step * 1.5]
    return np.array(nodes), parent


def broadleaf(name, crowns, trunk, base, cells, card, full, seed, sides=8, lean=(0, 0), bare=0.0):
    nodes, parent = grow(crowns, trunk, seed=seed, lean=lean)
    children = {}
    for i, k in enumerate(parent):
        children.setdefault(k, []).append(i)
    weight = np.ones(len(nodes))
    for i in range(len(nodes) - 1, 0, -1):
        if i in children:
            weight[i] = sum(weight[c] for c in children[i])
    weight[0] = weight[1]
    radius = base * (weight / weight[0]) ** 0.47
    p = Plant()
    random.seed(seed)
    thin = 0.028 if full else 0.07
    begin = [0]
    while begin:  # Every limb runs along its thickest child; thin twigs are left to the pictures.
        i = begin.pop()
        chain = [parent[i], i] if parent[i] >= 0 else [i]
        while i in children:
            order = sorted(children[i], key=lambda c: -weight[c])
            begin += [c for c in order[1:] if radius[c] > thin]
            i = order[0]
            if radius[i] < thin * 0.6:
                break
            chain.append(i)
        if len(chain) < 2:
            continue
        keep = chain[:1] + chain[1:-1][:: 2 if full else 3] + chain[-1:]
        r = [min(radius[k], radius[chain[1]]) for k in keep]
        if chain[0] == 0:
            r[0] *= 1.5
        path = [Vector(nodes[k]) - (Vector((0, 0, 0.3)) if k == 0 else Vector()) for k in keep]
        p.limb(path, r, max(3, min(sides, round(sides * (r[0] / base) ** 0.4))), 0.9)
    centre = np.array([c[0] for c in crowns]).mean(0)
    top, bottom = nodes[:, 2].max(), min(c[0][2] - c[1][2] for c in crowns)
    tips = [i for i in range(len(nodes)) if i not in children or weight[i] <= 3]
    tips = [i for i in tips if nodes[i][2] > bare]
    cell_size = 0.82 if full else 1.4  # One clump of leaves for every place of this size.
    seen, places = set(), []
    for i in tips:
        key = tuple((nodes[i] // cell_size).astype(int))
        if key not in seen:
            seen.add(key)
            places.append(nodes[i])
    for at in places:
        away = Vector(at - centre)
        reach = min(1.0, away.length / max(max(c[1]) for c in crowns))
        height = (at[2] - bottom) / max(top - bottom, 0.1)
        light = 0.46 + 0.30 * reach + 0.30 * height
        size = card * random.uniform(0.85, 1.2) * (1.0 if full else 1.75)
        for turn in range(2 if full else 1):
            e = Euler((random.uniform(-0.75, 0.75), random.uniform(-0.6, 0.6), random.uniform(0, math.tau))).to_matrix()
            middle = Vector(at) + Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))) * size * 0.14
            corners = [middle + e @ Vector((x * size / 2, 0, y * size / 2)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            normals = [(c - Vector(centre) + Vector((0, 0, 0.5))).normalized() + Vector((0, 0, 0.45)) for c in corners]
            p.card(corners, random.choice(cells), normals, [min(1.1, light + (c - Vector(centre)).z * 0.03) for c in corners],
                   0.35 + 0.6 * reach, random.random() < 0.5)
    print("  cards", len(places), "nodes", len(nodes))
    return p.build(name, "broad_leaves")


def broad():
    atlas = Atlas()
    clump(atlas, "island_tree_02", 128, 0, 448, 0.5, 1.6, (0.92, 1.0, 0.85), 1)
    clump(atlas, "tree_small_02", 128, 448, 448, 0.62, 2.0, (1.15, 1.12, 0.8), 2)
    atlas.bark("bark_brown_02", 0.85)
    empty()
    a, b = (0.127, 0.002, 0.4355, 0.4355), (0.127, 0.4395, 0.4355, 0.4355)
    kept = []
    for title, crowns, trunk, base, cells, card, cell, seed, lean in (
            ("Oak", [((0.3, 0.0, 6.6), (3.6, 3.4, 2.5), 0.6), ((-1.4, 0.8, 5.6), (2.4, 2.4, 1.8), 0.25), ((1.8, -1.2, 5.4), (2.2, 2.2, 1.6), 0.15)],
             2.3, 0.33, [a], 1.6, (576, 0, 448, 512), 4, (0.02, 0.0)),
            ("Birch", [((0.0, 0.0, 6.2), (1.9, 1.9, 3.6), 0.75), ((0.3, 0.2, 9.0), (1.1, 1.1, 1.8), 0.25)],
             2.6, 0.17, [b], 1.35, (576, 512, 320, 512), 7, (0.03, 0.02))):
        near = broadleaf(title + "Near", crowns, trunk, base, cells, card, True, seed, 9, lean, 1.9)
        mid = broadleaf(title + "Mid", crowns, trunk, base, cells, card, False, seed, 5, lean, 1.9)
        tall = max(v.co.z for v in near.data.vertices) + 0.1
        far_picture(atlas, near, tall * cell[2] / cell[3], tall, cell)
        kept += [near, mid, far_cards(title + "Far", "broad_leaves", tall * cell[2] / cell[3], tall, cell)]
    # Bushes from the same leaves
    for title, cells, wide, high, amount, seed in (("Round", [a], 0.95, 1.25, 30, 3), ("Loose", [b], 0.8, 1.6, 26, 6)):
        random.seed(seed)
        p = Plant()
        for i in range(amount):
            way, up = i * 2.4 + random.uniform(-0.3, 0.3), ((i + 0.5) / amount) ** 0.8
            far = wide * math.sqrt(max(0.0, 1 - (up * 0.95) ** 2)) * random.uniform(0.35, 0.8)
            size = random.uniform(0.75, 1.05)
            at = Vector((math.cos(way) * far, math.sin(way) * far, max(size * 0.36, up * (high - 0.3))))
            e = Euler((random.uniform(-0.5, 0.5), random.uniform(-0.4, 0.4), way + math.pi / 2 + random.uniform(-0.6, 0.6))).to_matrix()
            corners = [at + e @ Vector((x * size / 2, 0, y * size / 2)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            p.card(corners, random.choice(cells), [Vector((c.x, c.y, c.z * 0.6)) + Vector((0, 0, 0.45)) for c in corners],
                   [min(1.05, 0.42 + 0.5 * max(0.0, c.z) / high + 0.15 * far) for c in corners], [min(1.0, max(0.0, c.z) * 0.5) for c in corners],
                   random.random() < 0.5)
        kept.append(p.build(title, "broad_leaves"))
    atlas.save("broad_leaves")
    export("broad", kept)


# --- Low plants -----------------------------------------------------------------

def plants():
    """Four small plants on one picture of 512 dots."""
    atlas = Atlas(512)
    sets = (("Grass", "grass_medium_02", None, 0, 0, 0.62), ("Fern", "fern_02", 1, 256, 0, 0.75),
            ("Weed", "shrub_03", None, 0, 256, 0.45), ("Shrub", "shrub_04", None, 256, 256, 0.42))
    shapes = {}
    for title, folder, only, x, y, _ in sets:
        empty()
        bpy.ops.import_scene.gltf(filepath=f"{SOURCE}/ph/{folder}/{folder}.gltf")
        parts = sorted(meshes(), key=lambda o: -o.dimensions.z)
        parts = parts[only:only + 1] if only is not None else parts
        for m in bpy.data.materials:
            if m.node_tree:
                lit_leaf(m, 0.08)
        random.seed(2)
        copies = []
        if title == "Grass":  # Many tufts behind each other make one thick patch.
            for i in range(60):
                o = parts[i % min(4, len(parts))].copy()
                bpy.context.scene.collection.objects.link(o)
                copies.append((o, random.uniform(-0.3, 0.3) if i else 0.0, 1.0))
        elif title == "Fern":
            copies = [(parts[0], 0.0, 1.0)]
        else:
            copies = [(o, (i - (len(parts) - 1) / 2) * 0.11, 1.0) for i, o in enumerate(parts[:4])]
        for i, (o, at, scale) in enumerate(copies):
            box = [o.matrix_world.to_3x3() @ Vector(c) for c in o.bound_box]
            mid = sum(box, Vector()) / 8
            turned = Matrix.Rotation(i * 1.9, 4, "Z")
            basis = o.matrix_world.to_3x3().to_4x4()
            o.parent = None
            o.matrix_world = Matrix.Translation((at, i * 0.12, 0)) @ turned @ Matrix.Translation((-mid.x, -mid.y, 0)) @ basis
        bpy.context.view_layer.update()
        chosen = [o for o, _, _ in copies]
        box = np.array([tuple(o.matrix_world @ Vector(c)) for o in chosen for c in o.bound_box])
        wide = max(np.abs(box[:, 0]).max() * 2, box[:, 2].max()) * 0.98
        print("  ", title, "span", round(float(wide), 2))
        shot = shoot(chosen, (0, 0, wide / 2 - 0.01), wide, wide, 252, 252)
        shot[..., 3] = np.clip((shot[..., 3] - 0.12) * 2.6, 0, 1)  # Blades thinner than a dot.
        shot[..., :3] = np.clip(shot[..., :3] * {"Grass": (0.72, 0.86, 0.5), "Shrub": (0.85, 0.98, 0.7)}.get(title, (1, 1, 1)), 0, 1)
        atlas.put(fill_holes(shot), x + 2, y + 2)
        shapes[title] = ((x + 2) / 512, (y + 2) / 512, 252 / 512, 252 / 512)
    empty()
    kept = []
    for title, size, planes, tilt in (("Grass", 0.9, 4, 0.12), ("Fern", 1.05, 5, 0.35), ("Weed", 0.75, 3, 0.1), ("Shrub", 0.8, 4, 0.16)):
        random.seed(1)
        p = Plant()
        for i in range(planes):
            a = math.pi * i / planes + 0.3
            s, n = Vector((math.cos(a), math.sin(a), 0)) * size / 2, Vector((-math.sin(a), math.cos(a), 0))
            off = n * random.uniform(-0.12, 0.12) * size
            lean = n * tilt * size * (1 if i % 2 else -1)
            corners = [off - s - Vector((0, 0, 0.03)), off + s - Vector((0, 0, 0.03)), off + s + lean + Vector((0, 0, size)), off - s + lean + Vector((0, 0, size))]
            p.card(corners, shapes[title], [Vector((0, 0, 1))] * 4, [0.6, 0.6, 1.1, 1.1], [0.0, 0.0, 1.0, 1.0], i % 2 == 1)
        kept.append(p.build(title, "plants_leaves"))
    atlas.save("plants_leaves")
    export("plants", kept)


if __name__ == "__main__":
    for step in WHAT.split(","):
        globals()[step]()
