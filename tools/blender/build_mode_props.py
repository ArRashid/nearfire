"""Models of the modes with a plane, a bomb and points: assets/world/bomb, flag_pole, parachute, plane (.glb).

Usage: blender -b --factory-startup --python tools/blender/build_mode_props.py -- <download folder> <project folder> [name]
The folder holds plastic/x/ (unpacked https://opengameart.org/content/plastic-bomb-pack), turboprop/t.blend
(https://opengameart.org/content/twin-turboprop-rigged-airplane-low-poly) and linen/rough_linen_diff.jpg
(https://polyhaven.com/a/rough_linen, 1k). All CC0. Metal and concrete come from assets/surfaces.
In Blender the nose points to +y and up is +z; the export turns that into -z and +y.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
SOURCE, PROJECT = ARGS[:2]
SURFACES = f"{PROJECT}/assets/surfaces"


# --- Pictures ----------------------------------------------------------------------------------------------------

def read(path, size):
    """A picture as rows from top to bottom, values 0 to 1."""
    i = bpy.data.images.load(path)
    i.scale(size, size)
    a = np.array(i.pixels[:], "f").reshape(size, size, 4)[::-1, :, :3].copy()
    bpy.data.images.remove(i)
    return a


def grain(path, size, strength):
    """Only light and dark of a photograph, around 1."""
    a = read(path, size).mean(2)
    return 1.0 + (a / a.mean() - 1.0) * strength


def picture(name, a, colour=True):
    height, width = a.shape[:2]
    if a.ndim == 2:
        a = np.repeat(a[:, :, None], 3, 2)
    i = bpy.data.images.new(name, width, height)
    if not colour:
        i.colorspace_settings.name = "Non-Color"
    full = np.ones((height, width, 4), "f")
    full[:, :, :3] = np.clip(a[::-1], 0.0, 1.0)
    i.pixels.foreach_set(full.reshape(-1))
    i.update()
    i.pack()
    return i


def material(name, base, rough=0.7, metal=0.0, both_sides=False, normal=None, glow=None):
    """Base is a colour or a picture; rough is a number or a picture whose green is the roughness."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not both_sides
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def show(image, socket):
        t = nodes.new("ShaderNodeTexImage")
        t.image = image
        links.new(t.outputs[0], shader.inputs[socket])

    if isinstance(base, tuple):
        shader.inputs["Base Color"].default_value = (*base, 1.0)
    else:
        show(base, "Base Color")
    if isinstance(rough, float):
        shader.inputs["Roughness"].default_value = rough
    else:
        t, split = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeSeparateColor")
        t.image = rough
        links.new(t.outputs[0], split.inputs[0])
        links.new(split.outputs["Green"], shader.inputs["Roughness"])
    shader.inputs["Metallic"].default_value = metal
    if normal:
        t, k = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeNormalMap")
        t.image = normal
        links.new(t.outputs[0], k.inputs["Color"])
        links.new(k.outputs[0], shader.inputs["Normal"])
    if glow:
        show(glow, "Emission Color")
        shader.inputs["Emission Strength"].default_value = 1.0
    return m


# --- Shapes ------------------------------------------------------------------------------------------------------

class Shape:
    def __init__(self):
        self.points, self.faces, self.uvs, self.kinds = [], [], [], []

    def face(self, points, uvs, kind=0):
        at = len(self.points)
        self.points += [tuple(p) for p in points]
        self.faces.append(tuple(range(at, at + len(points))))
        self.uvs += uvs
        self.kinds.append(kind)

    def tube(self, path, radii, sides, kind=0, metres=1.0, cap=False):
        """A round bar along points; the picture covers so many metres."""
        rings, along = [], 0.0
        for i, p in enumerate(path):
            p = Vector(p)
            way = (Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
            side = way.cross(Vector((0.3, 1.0, 0.1))).normalized()
            up = side.cross(way)
            if i:
                along += (p - Vector(path[i - 1])).length
            rings.append(([p + (side * math.cos(a) + up * math.sin(a)) * radii[i]
                           for a in (math.tau * k / sides for k in range(sides))], along))
        for (low, v), (high, w) in zip(rings, rings[1:]):
            for k in range(sides):
                n, u, s = (k + 1) % sides, k / sides, (k + 1) / sides
                self.face([low[k], high[k], high[n], low[n]],
                          [(u, v / metres), (u, w / metres), (s, w / metres), (s, v / metres)], kind)
        if cap:
            self.face(rings[-1][0][::-1], [(0.5, 0.5)] * sides, kind)

    def box(self, low, high, kind=0, metres=1.0):
        for axis in range(3):
            a, b = (axis + 1) % 3, (axis + 2) % 3
            for end, order in ((low, (0, 3, 2, 1)), (high, (0, 1, 2, 3))):
                corners = []
                for s, t in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    p = [0.0] * 3
                    p[axis], p[a], p[b] = end[axis], (low, high)[s][a], (low, high)[t][b]
                    corners.append(p)
                corners = [corners[k] for k in order]
                self.face(corners, [(p[a] / metres, p[b] / metres) for p in corners], kind)

    def build(self, name, materials, angle=40.0):
        m = bpy.data.meshes.new(name)
        m.from_pydata(self.points, [], self.faces)
        m.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(self.uvs, "f").reshape(-1))
        for x in materials:
            m.materials.append(x)
        m.polygons.foreach_set("material_index", self.kinds)
        o = bpy.data.objects.new(name, m)
        bpy.context.scene.collection.objects.link(o)
        smooth(o, angle)
        return o


def smooth(o, angle):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))


def save(name, objects):
    for o in list(bpy.data.objects):
        if o not in objects:
            bpy.data.objects.remove(o)
    bpy.context.view_layer.update()
    all_points = np.array([o.matrix_world @ v.co for o in objects for v in o.data.vertices])
    print("@", name, sum(len(p.vertices) - 2 for o in objects for p in o.data.polygons), "triangles, from",
          all_points.min(0).round(2), "to", all_points.max(0).round(2), [o.name for o in objects])
    bpy.ops.export_scene.gltf(filepath=f"{PROJECT}/assets/world/{name}.glb", export_animations=False,
                              export_image_format="JPEG", export_image_quality=88)


def empty():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# --- Models ------------------------------------------------------------------------------------------------------

def bomb():
    """Two blocks of plastic explosive with straps, detonators and a timer."""
    empty()
    folder = f"{SOURCE}/plastic/x"
    bpy.ops.wm.obj_import(filepath=f"{folder}/plastic.obj")
    o = next(o for o in bpy.data.objects if o.type == "MESH")
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    c = np.array([v.co for v in o.data.vertices])
    low, high = c.min(0), c.max(0)
    o.data.transform(Matrix.Scale(0.42 / (high - low).max(), 4)
                     @ Matrix.Translation((-(low[0] + high[0]) / 2, -(low[1] + high[1]) / 2, -low[2])))
    shine = read(f"{folder}/specular.tga", 512).mean(2)
    rough = np.clip(0.92 - shine * 0.75, 0.3, 1.0)
    o.data.materials.clear()
    o.data.materials.append(material(
        "bomb", picture("bomb", np.clip(read(f"{folder}/diffus.tga", 1024) * 1.15, 0, 1)),
        picture("bomb_rough", rough, False), 0.0,
        normal=picture("bomb_normal", read(f"{folder}/normal.tga", 512), False),
        glow=picture("bomb_glow", read(f"{folder}/glow.tga", 512))))
    o.name = o.data.name = "Bomb"
    save("bomb", [o])


def flag_pole():
    """Steel pole of 4 m on a concrete foot, with its rope. The cloth belongs between 2.75 and 3.85 m."""
    empty()
    s = Shape()
    s.tube([(0, 0, 0.16), (0, 0, 1.4), (0, 0, 1.42), (0, 0, 3.95)], [0.045, 0.045, 0.036, 0.03], 12, 0, 1.0)
    s.tube([(0, 0, 3.94), (0, 0, 3.96), (0, 0, 3.99), (0, 0, 4.03), (0, 0, 4.05)],
           [0.03, 0.05, 0.058, 0.04, 0.012], 12, 0, 1.0, True)
    s.box((-0.14, -0.14, 0.16), (0.14, 0.14, 0.18), 0)
    for x in (-0.11, 0.11):
        for y in (-0.11, 0.11):
            s.tube([(x, y, 0.17), (x, y, 0.21)], [0.014, 0.014], 6, 0, 1.0, True)
    for turn in range(4):  # Plates that hold the pole
        a = turn * math.pi / 2
        out, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0)) * 0.005
        p = [out * 0.04 + Vector((0, 0, 0.18)), out * 0.13 + Vector((0, 0, 0.18)), out * 0.04 + Vector((0, 0, 0.36))]
        s.face([p[0] - side, p[1] - side, p[2] - side], [(0, 0), (0.1, 0), (0, 0.2)])
        s.face([p[2] + side, p[1] + side, p[0] + side], [(0, 0.2), (0.1, 0), (0, 0)])
        s.face([p[1] - side, p[1] + side, p[2] + side, p[2] - side], [(0, 0), (0.01, 0), (0.01, 0.2), (0, 0.2)])
    s.tube([(0.055, -0.0, 1.10), (0.075, 0.0, 1.13), (0.075, 0.0, 1.27), (0.055, 0.0, 1.30)], [0.01] * 4, 5)
    s.box((0.02, -0.008, 3.86), (0.08, 0.008, 3.90))
    for x in (0.062, 0.076):
        s.tube([(x, 0, 1.15), (x + 0.004, 0.004, 2.4), (x, 0, 3.88)], [0.004] * 3, 4, 2)
    # Foot of concrete with sloping edges
    foot = [[Vector((x * w, y * w, z)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            for w, z in ((0.34, -0.05), (0.34, 0.10), (0.28, 0.16))]
    for low, high in zip(foot, foot[1:]):
        for k in range(4):
            n = (k + 1) % 4
            s.face([low[k], low[n], high[n], high[k]],
                   [(0, low[k].z), (0.68, low[k].z), (0.64, high[k].z + 0.02), (0.04, high[k].z + 0.02)], 1)
    s.face(foot[-1], [(0, 0), (0.56, 0), (0.56, 0.56), (0, 0.56)], 1)
    steel = np.array([0.50, 0.51, 0.50]) * grain(f"{SURFACES}/metal.jpg", 256, 0.35)[:, :, None]
    s_o = s.build("Pole", [material("pole_steel", picture("pole_steel", steel), 0.45, 0.4),
                           material("pole_foot", picture("pole_foot", read(f"{SURFACES}/concrete.jpg", 256)), 0.95),
                           material("pole_rope", (0.45, 0.42, 0.35), 0.95)], 35)
    save("flag_pole", [s_o])


def parachute():
    """Round canopy of 28 panels, 6.6 m wide. The lines run to the shoulders of the soldier at the origin."""
    empty()
    gores, rings, width, tall, floor, last = 28, 9, 3.3, 2.35, 6.1, math.radians(107)
    s = Shape()

    def at(gore, half, ring):
        t = 0.05 + (ring / rings) * 0.95
        a = last * t
        swell = 1.0 + (0.035 if half else -0.02) * t          # Every panel bulges between its seams
        hem = 0.12 * t ** 6 if half else 0.0                 # and its hem is cut in a bow.
        turn = math.tau * (gore + half * 0.5) / gores
        r = width * math.sin(a) * swell
        return Vector((r * math.cos(turn), r * math.sin(turn), floor + tall * (math.cos(a) - math.cos(last)) + hem))

    for g in range(gores):
        for half in range(2):
            u = (half * 0.5, half * 0.5 + 0.5)
            ends = ((g, 0), (g, 1)) if half == 0 else ((g, 1), (g + 1, 0))
            for r in range(rings):
                v = (1.0 - r / rings, 1.0 - (r + 1) / rings)
                p = [at(*ends[0], r), at(*ends[0], r + 1), at(*ends[1], r + 1), at(*ends[1], r)]
                s.face(p, [(u[0], v[0]), (u[0], v[1]), (u[1], v[1]), (u[1], v[0])])
    canopy = s
    lines = Shape()
    for g in range(gores):
        hem = at(g, 0, rings)
        corner = Vector((0.23 if hem.x > 0 else -0.23, 0.10 if hem.y > 0 else -0.10, 0.75))
        lines.tube([corner, hem], [0.011, 0.007], 3)
    for x in (-1, 1):
        for y in (-1, 1):
            lines.tube([(0.17 * x, 0.03 * y, 0.0), (0.23 * x, 0.10 * y, 0.77)], [0.022, 0.018], 4)
    size = 512
    weave = grain(f"{SOURCE}/linen/rough_linen_diff.jpg", size, 0.3)
    across = np.abs(np.linspace(0.0, 1.0, size) * 2.0 - 1.0)[None, :]      # 1 at the seams
    down = np.linspace(0.0, 1.0, size)[:, None]
    shade = 1.0 - 0.22 * across ** 6
    wave = np.random.default_rng(5)
    for _ in range(14):  # Small folds that run into the seams
        y, slope, side = wave.uniform(0.05, 1), wave.uniform(-0.25, 0.25), wave.integers(2)
        reach = across if side else 1.0 - across
        shade = shade - 0.05 * np.exp(-((down - y - slope * across) / 0.012) ** 2) * reach
    seam = across > 0.965
    stitch = np.abs(across - 0.955) < 0.006
    shade = np.where(seam, 0.80, np.where(stitch, 0.7, shade))
    for band in (0.0, 0.33, 0.66, 0.985):
        shade = np.where(np.abs(down - band) < 0.012, 0.8, shade)
    cloth = np.array([0.27, 0.29, 0.20])[None, None] * (shade * weave)[:, :, None]
    c = canopy.build("Canopy", [material("parachute_cloth", picture("parachute_cloth", cloth), 0.85, both_sides=True)], 80)
    l = lines.build("Lines", [material("parachute_lines", (0.22, 0.22, 0.16), 0.9, both_sides=True)], 80)
    save("parachute", [c, l])


def plane():
    """Transport with two turboprops, wheels up, in plain military grey-green. The propellers can turn."""
    bpy.ops.wm.open_mainfile(filepath=f"{SOURCE}/turboprop/t.blend", use_scripts=False)
    o = bpy.data.objects["an24"]
    o.modifiers.clear()
    o.vertex_groups.clear()
    place = o.matrix_world.copy()
    o.parent = None
    o.data.transform(place)
    o.matrix_world = Matrix.Identity(4)
    old = o.data
    names = [m.name if m else "" for m in old.materials]
    group = list(range(len(old.vertices)))

    def head(a):
        while group[a] != a:
            group[a] = group[group[a]]
            a = group[a]
        return a

    for e in old.edges:
        group[head(e.vertices[0])] = head(e.vertices[1])
    pieces = {}
    for p in old.polygons:
        pieces.setdefault(head(p.vertices[0]), []).append(p)
    hub = Vector((4.71, 2.48, 2.49))
    body, left, right = Shape(), Shape(), Shape()
    for faces in pieces.values():
        c = np.array([old.vertices[v].co for p in faces for v in p.vertices])
        low, high = c.min(0), c.max(0)
        if high[2] < 1.3 and low[2] < -0.05:
            continue  # Wheels and legs
        blades = low[1] > 1.7 and high[1] < 2.8 and abs(low[0]) > 2.0
        shape = body if not blades else right if low[0] > 0 else left
        shift = Vector() if not blades else Vector((hub.x if low[0] > 0 else -hub.x, hub.y, hub.z))
        for p in faces:
            n = names[p.material_index]
            kind = 1 if blades else 2 if n == "Glass" else 1 if n in ("cock.000", "wint.000") else 0
            points = [old.vertices[v].co - shift for v in p.vertices]
            normal = p.normal
            # The picture covers 6 m; its long lines run along the body and across the wings.
            if abs(normal.x) > 0.75:
                uv = [(q.y / 6, q.z / 6) for q in points]
            elif len(faces) in (8, 20, 5):
                uv = [(q.x / 6, q.y / 6) for q in points]
            else:
                uv = [(q.y / 6, q.x / 6) for q in points]
            shape.face(points, uv, kind)
    size = 1024
    y, x = np.mgrid[0:size, 0:size] / size
    rows = np.random.default_rng(8)
    wear = grain(f"{SURFACES}/metal.jpg", size, 0.22)
    tone = np.ones((size, size))
    for i in range(4):       # Sheets of 1.5 m x 1.2 m, each a little different
        for k in range(5):
            tone[((y * 5).astype(int) == k) & ((x * 4).astype(int) == i)] = rows.uniform(0.95, 1.04)
    away = np.minimum(np.abs((x * 4 + 0.5) % 1 - 0.5) / 4, np.abs((y * 5 + 0.5) % 1 - 0.5) / 5)
    tone *= 1.0 - 0.06 * np.exp(-(away / 0.012) ** 2)
    tone = np.where(away < 0.0012, 0.76, tone)
    for count, over, along in ((4, x, y), (5, y, x)):
        lines_at = np.abs(np.abs((over * count + 0.5) % 1 - 0.5) / count - 0.007)
        rivet = (lines_at < 0.0012) & ((along * 80) % 1 < 0.2)
        tone = np.where(rivet, tone * 0.82, tone)
    skin = np.array([0.27, 0.295, 0.275])[None, None] * (tone * wear)[:, :, None]
    materials = [material("plane_skin", picture("plane_skin", skin), 0.6, 0.0),
                 material("plane_dark", (0.035, 0.036, 0.038), 0.55), material("plane_glass", (0.02, 0.025, 0.03), 0.12)]
    made = [body.build("Body", materials, 38), left.build("PropellerLeft", materials, 38),
            right.build("PropellerRight", materials, 38)]
    c = np.array([v.co for v in made[0].data.vertices])
    middle = Vector((0.0, (c[:, 1].min() + c[:, 1].max()) / 2, 1.4))
    made[0].data.transform(Matrix.Translation(-middle))
    for blade, side in ((made[1], -1), (made[2], 1)):
        blade.location = Vector((hub.x * side, hub.y, hub.z)) - middle
    for m in list(bpy.data.materials):
        if m not in materials:
            bpy.data.materials.remove(m)
    save("plane", made)


for job in ARGS[2:] or ("bomb", "flag_pole", "parachute", "plane"):
    globals()[job]()
