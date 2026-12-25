"""Railway and farm models for the valley map, modelled here part by part: assets/world/*.glb.

Usage: blender -b --python tools/blender/build_valley.py -- <download folder> <assets/world> <railway,farm,locomotive>
The files hold no pictures. The game lays its own surfaces on them by the name of the material
(WorldStyle.dress), so ten models cost one picture. The colour of a corner is the paint times the
shade in nooks; its alpha is how much rust shows through.
"""
import math
import random
import sys
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SOURCE, RESULT, WHAT = sys.argv[-3:]
RAIL = 0.2  # Top of the rails; zero is the top of the ballast.
OXIDE, DARK, GREY = (0.20, 0.055, 0.035), (0.045, 0.042, 0.04), (0.23, 0.25, 0.25)
GREEN, SAND, BARE = (0.05, 0.095, 0.06), (0.42, 0.36, 0.26), (1.0, 1.0, 1.0)


class Kit:
    """Collects faces with material, paint and rust."""

    def __init__(self, size=1.0):
        self.co, self.faces, self.looks, self.at = [], [], [], Matrix()
        self.size = size

    def face(self, points, material="coat", paint=OXIDE, rust=0.35, turn=False, smooth=False):
        start = len(self.co)
        self.co += [self.at @ Vector(p) for p in points]
        self.faces.append(tuple(range(start, len(self.co))))
        self.looks.append((material, paint, rust, turn, smooth))

    def wall(self, a, b, c, d, rows=1, columns=1, **look):
        """A four-sided sheet cut into pieces, so that shade and rust can change over it."""
        a, b, c, d = map(Vector, (a, b, c, d))
        def at(u, v):
            return a.lerp(b, u).lerp(d.lerp(c, u), v)
        for i in range(columns):
            for j in range(rows):
                u, v, s, t = i / columns, j / rows, (i + 1) / columns, (j + 1) / rows
                self.face((at(u, v), at(s, v), at(s, t), at(u, t)), **look)

    def box(self, low, high, skip="", tilt=None, **look):
        """skip names sides nobody sees: x X y Y z Z."""
        l, h = Vector(low), Vector(high)
        c = [Vector((h[0] if i & 1 else l[0], h[1] if i & 2 else l[1], h[2] if i & 4 else l[2])) for i in range(8)]
        if tilt is not None:
            m = (l + h) / 2
            c = [m + tilt @ (p - m) for p in c]
        for name, order in (("x", (2, 0, 4, 6)), ("X", (1, 3, 7, 5)), ("y", (0, 1, 5, 4)), ("Y", (3, 2, 6, 7)),
                            ("z", (2, 3, 1, 0)), ("Z", (4, 5, 7, 6))):
            if name not in skip:
                self.face([c[i] for i in order], **look)

    def tube(self, a, b, radius, sides=12, end=None, caps=True, rings=1, **look):
        a, b = Vector(a), Vector(b)
        end = radius if end is None else end
        way = (b - a).normalized()
        side = way.orthogonal().normalized()
        up = way.cross(side)
        def ring(at, r):
            return [at + side * (math.cos(math.tau * i / sides) * r) + up * (math.sin(math.tau * i / sides) * r)
                    for i in range(sides)]
        circles = [ring(a.lerp(b, k / rings), radius + (end - radius) * k / rings) for k in range(rings + 1)]
        for p, q in zip(circles, circles[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                self.face((p[i], p[j], q[j], q[i]), smooth=True, **look)
        if caps:
            self.face(circles[0][::-1], **look)
            self.face(circles[-1], **look)

    def lathe(self, along, profile, sides=16, axis="Y", **look):
        """profile: pairs of place on the axis and radius."""
        def point(t, r, i):
            x, z = math.cos(math.tau * i / sides) * r, math.sin(math.tau * i / sides) * r
            local = {"Y": (x, t, z), "Z": (x, z, t), "X": (t, x, z)}[axis]
            return Vector(along) + Vector(local)
        flip = axis == "Y"
        for (t, r), (s, q) in zip(profile, profile[1:]):
            for i in range(sides):
                points = [point(t, r, i), point(t, r, i + 1), point(s, q, i + 1), point(s, q, i)]
                if r < 1e-4:
                    points.pop(1)
                elif q < 1e-4:
                    points.pop(2)
                self.face(points[::-1] if flip else points, smooth=True, **look)

    def build(self, name, shade=1.6, ground=True):
        print("@", name, "faces", len(self.faces))
        co = np.array(self.co)
        tree = BVHTree.FromPolygons([tuple(p) for p in self.co], self.faces)
        m = bpy.data.meshes.new(name)
        m.from_pydata([tuple(p) for p in self.co], [], self.faces)
        materials = sorted({x[0] for x in self.looks})
        for x in materials:
            m.materials.append(bpy.data.materials.get(x) or painted(x))
        uv = m.uv_layers.new(name="UVMap")
        colour = m.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        rays = [Vector(r) for r in hemisphere(40)]
        random.seed(4)
        shift = {}
        low = co[:, 2].min()
        for p, look in zip(m.polygons, self.looks):
            material, paint, rust, turn, smooth = look
            p.material_index = materials.index(material)
            p.use_smooth = smooth
            n = p.normal
            flat = max(range(3), key=lambda i: abs(n[i]))
            turned = n.to_track_quat("Z", "Y").to_matrix()
            middle = p.center
            for i in p.loop_indices:
                v = m.vertices[m.loops[i].vertex_index].co
                u, w = ((v.y, v.z), (v.x, v.z), (v.x, v.y))[flat]
                uv.data[i].uv = (w * self.size, u * self.size) if turn else (u * self.size, w * self.size)
                start = v.lerp(middle, 0.12) + n * 0.012
                open_ = 0.0
                for r in rays:
                    way = turned @ r
                    if ground and way.z < -0.05 and start.z - low < shade * 1.5:
                        far = (start.z - low) / -way.z
                        open_ += min(far / shade, 1.0) * 0.8
                        if far < shade:
                            continue
                    hit = tree.ray_cast(start, way, shade)
                    open_ += 1.0 if hit[0] is None else min(hit[3] / shade, 1.0) ** 0.7 * 0.75
                light = min(1.0, open_ / len(rays) * 1.12) ** 1.15
                light = 0.22 + 0.78 * light
                colour.data[i].color = (*(c * light for c in paint), rust)
        m.color_attributes.active_color = colour
        o = bpy.data.objects.new(name, m)
        bpy.context.scene.collection.objects.link(o)
        # Corners that look the same become one.
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0004)
        bpy.ops.object.mode_set(mode="OBJECT")
        m.calc_loop_triangles()
        c = np.array([v.co for v in m.vertices])
        print("@size", name, (c.max(0) - c.min(0)).round(2), "from", c.min(0).round(2), "triangles", len(m.loop_triangles))
        return o


def hemisphere(amount):
    """Directions around +Z, denser towards the middle."""
    for i in range(amount):
        r, a = math.sqrt((i + 0.5) / amount), i * 2.39996
        yield (r * math.cos(a), r * math.sin(a), math.sqrt(1.0 - r * r))


def painted(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m


def save(name, objects):
    for o in list(bpy.data.objects):
        if o not in objects:
            bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=f"{RESULT}/{name}.glb", export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)


def start(size=0.5):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return Kit(size)


# --- Railway --------------------------------------------------------------------

def bogie(k, y):
    """Two axles, frame, springs and axle boxes. Rust-brown, as brake dust makes them."""
    iron = dict(paint=DARK, rust=0.5)
    for a in (y - 0.9, y + 0.9):
        k.tube((-0.78, a, RAIL + 0.46), (0.78, a, RAIL + 0.46), 0.075, 6, caps=False, **iron)
        for s in (-1, 1):
            profile = [(-0.07, 0.10), (-0.07, 0.49), (-0.045, 0.49), (-0.04, 0.46), (0.07, 0.455), (0.07, 0.40), (0.035, 0.36),
                       (0.03, 0.17), (0.09, 0.13), (0.09, 0.0)]
            k.lathe((s * 0.755, a, RAIL + 0.46), [(t * s, r) for t, r in profile] if s > 0
                    else [(t * s, r) for t, r in profile][::-1], 14, "X", **iron)
            k.box((s * 0.98 - 0.09, a - 0.14, RAIL + 0.32), (s * 0.98 + 0.09, a + 0.14, RAIL + 0.6), skip="z", **iron)
    for s in (-1, 1):
        low, high = sorted((s * 0.93, s * 1.05))
        k.box((low, y - 1.12, RAIL + 0.6), (high, y + 1.12, RAIL + 0.72), **iron)
        k.box((low, y - 0.5, RAIL + 0.27), (high, y + 0.5, RAIL + 0.38), **iron)
        for t in (-1, 1):
            k.box((low, y + t * 0.52 - 0.07, RAIL + 0.27), (high, y + t * 0.52 + 0.07, RAIL + 0.66), skip="zZ", **iron)
        for t in (-0.22, 0.0, 0.22):
            k.tube((s * 1.0, y + t, RAIL + 0.38), (s * 1.0, y + t, RAIL + 0.6), 0.075, 6, caps=False, **iron)
    k.box((-0.95, y - 0.2, RAIL + 0.38), (0.95, y + 0.2, RAIL + 0.75), skip="Z", **iron)


def chassis(k, long, wide, paint):
    """Frame below the floor at 1.1, bogies, couplers, buffers, brakes."""
    iron = dict(paint=DARK, rust=0.4)
    half = long / 2
    for y in (-half + 1.75, half - 1.75):
        bogie(k, y)
    k.box((-0.22, -half, 0.72), (0.22, half, 1.0), skip="Z", **iron)
    for s in (-1, 1):
        low, high = sorted((s * (wide / 2 - 0.02), s * (wide / 2 - 0.14)))
        k.wall((s * wide / 2, -half * s, 0.84), (s * wide / 2, half * s, 0.84), (s * wide / 2, half * s, 1.1),
               (s * wide / 2, -half * s, 1.1), columns=8, paint=paint, rust=0.55)
        k.face([(s * wide / 2, -half, 0.84), (s * wide / 2, half, 0.84), (s * (wide / 2 - 0.12), half, 0.84),
                (s * (wide / 2 - 0.12), -half, 0.84)][:: -s], **iron)
        end = s * half
        k.box((-wide / 2, min(end, end - s * 0.12), 0.8), (wide / 2, max(end, end - s * 0.12), 1.1), paint=paint, rust=0.55)
        # Coupler with its jaw, and two buffers
        k.box((-0.09, min(end, end + s * 0.34), 0.84), (0.09, max(end, end + s * 0.34), 1.02), **iron)
        k.box((-0.17, min(end + s * 0.34, end + s * 0.6), 0.78), (0.05, max(end + s * 0.34, end + s * 0.6), 1.08), **iron)
        k.box((0.05, min(end + s * 0.3, end + s * 0.5), 0.8), (0.17, max(end + s * 0.3, end + s * 0.5), 1.06), **iron)
        for x in (-0.88, 0.88):
            k.tube((x, end, 0.95), (x, end + s * 0.36, 0.95), 0.09, 8, caps=False, **iron)
            k.tube((x, end + s * 0.36, 0.95), (x, end + s * 0.41, 0.95), 0.2, 12, **iron)
        # Steps at the corners
        for x in (-1, 1):
            k.box((x * wide / 2 - 0.03, end - s * 0.35 - 0.22, 0.45), (x * wide / 2 + 0.03, end - s * 0.35 + 0.22, 0.49), **iron)
            for t in (-0.2, 0.2):
                k.box((x * wide / 2 - 0.015, end - s * 0.35 + t - 0.02, 0.48), (x * wide / 2 + 0.015, end - s * 0.35 + t + 0.02, 0.85),
                      skip="zZ", **iron)
    k.tube((0.62, -0.9, 0.72), (0.62, 0.1, 0.72), 0.2, 10, **iron)  # Air tank and brake cylinder
    k.tube((-0.6, 0.0, 0.72), (-0.6, 0.6, 0.72), 0.15, 8, **iron)
    for x in (-0.55, 0.55):
        k.box((x - 0.04, -half + 0.2, 0.82), (x + 0.04, half - 0.2, 1.0), skip="Zyx" if x > 0 else "ZyX", **iron)


def ribs(k, places, x, low, high, paint, thick=0.055):
    """Upright steel sections on the outside of a wall."""
    s = 1 if x > 0 else -1
    for y in places:
        k.box((min(x, x + s * thick), y - 0.045, low), (max(x, x + s * thick), y + 0.045, high), skip="zxX"[0] + ("x" if s > 0 else "X"),
              paint=paint, rust=0.45)


def ladder(k, x, y, low, high, along, out, paint):
    """along: the way a rung points."""
    step = Vector(along) * 0.2
    away = Vector(out) * 0.09
    at = Vector((x, y, 0)) + away
    for e in (-1, 1):
        a = at + step * e
        k.tube((a.x, a.y, low), (a.x, a.y, high), 0.018, 4, caps=False, paint=paint, rust=0.4)
    for i in range(int((high - low) / 0.33)):
        z = low + 0.2 + i * 0.33
        a, b = at - step, at + step
        k.tube((a.x, a.y, z), (b.x, b.y, z), 0.014, 4, caps=False, paint=paint, rust=0.6)


def wagon_box():
    k = start()
    long, wide, floor, top, crest = 10.0, 2.8, 1.1, 3.45, 3.9
    chassis(k, long, wide, OXIDE)
    gap, lintel = 1.1, 3.3  # Half the door, and its top
    half, w = long / 2, wide / 2
    look = dict(paint=OXIDE, rust=0.38)
    k.wall((-w, -half, floor), (w, -half, floor), (w, half, floor), (-w, half, floor), 8, 3, material="planks", paint=(0.6,) * 3, rust=0)
    for s in (-1, 1):
        for low, high in ((-half, -gap), (gap, half)):
            a, b = (low, high) if s > 0 else (high, low)
            k.wall((s * w, a, floor), (s * w, b, floor), (s * w, b, top), (s * w, a, top), 4, 5, **look)
            i = w - 0.07
            k.wall((s * i, b, floor), (s * i, a, floor), (s * i, a, top), (s * i, b, top), 2, 3, material="planks", paint=(0.75,) * 3, rust=0)
            k.box((min(s * i, s * w), (gap if low > 0 else -gap - 0.02), floor), (max(s * i, s * w), (gap + 0.02 if low > 0 else -gap), lintel),
                  skip="zZxX", **look)
        # Above the door
        a, b = (-gap, gap) if s > 0 else (gap, -gap)
        k.wall((s * w, a, lintel), (s * w, b, lintel), (s * w, b, top), (s * w, a, top), 1, 2, **look)
        i = w - 0.07
        k.wall((s * i, b, lintel), (s * i, a, lintel), (s * i, a, top), (s * i, b, top), 1, 2, **look)
        k.face([(s * i, -gap, lintel), (s * i, gap, lintel), (s * w, gap, lintel), (s * w, -gap, lintel)][::s], **look)
        ribs(k, [-half + 0.05, -4.05, -3.15, -2.25, -gap - 0.05, gap + 0.05, 2.25, 3.15, 4.05, half - 0.05], s * w, floor, top, OXIDE)
        k.box((min(s * w, s * (w + 0.05)), -half, top - 0.07), (max(s * w, s * (w + 0.05)), half, top), skip="x" if s > 0 else "X", **look)
        # Door, pushed aside, hanging on its rail
        d = w + 0.065
        slide = 2.3 * s
        lo, hi = sorted((s * d, s * (d + 0.06)))
        k.box((lo, slide - 1.13, floor - 0.02), (hi, slide + 1.13, lintel + 0.04), paint=(0.17, 0.05, 0.034), rust=0.42)
        out = s * (d + 0.06)
        for y in (-1.08, -0.38, 0.38, 1.08):
            k.box((min(out, out + s * 0.035), slide + y - 0.05, floor), (max(out, out + s * 0.035), slide + y + 0.05, lintel + 0.02),
                  skip="x" if s > 0 else "X", paint=(0.17, 0.05, 0.034), rust=0.5)
        for z in (floor + 0.03, 2.2, lintel - 0.06):
            k.box((min(out, out + s * 0.03), slide - 1.12, z), (max(out, out + s * 0.03), slide + 1.12, z + 0.08),
                  skip="x" if s > 0 else "X", paint=(0.17, 0.05, 0.034), rust=0.5)
        k.box((min(out, out + s * 0.07), slide - s * 0.9 - 0.03, 1.9), (max(out, out + s * 0.07), slide - s * 0.9 + 0.03, 2.35), paint=DARK, rust=0.4)
        for z in (lintel + 0.05, floor - 0.1):
            k.box((lo, -1.3 if s > 0 else -3.55, z), (hi + 0.0, 3.55 if s > 0 else 1.3, z + 0.05), paint=DARK, rust=0.55)
        # Side stencil plate
        plate = -3.6 * s
        k.box((min(s * w, s * (w + 0.02)), plate - 0.33, 1.85), (max(s * w, s * (w + 0.02)), plate + 0.33, 2.25), paint=(0.5, 0.48, 0.42), rust=0.3)
        # End walls
        y = s * half
        k.wall((-s * w * -1, y, floor), (-s * w, y, floor), (-s * w, y, top), (s * w, y, top), 4, 4, **look)
        k.wall((-s * i, y - s * 0.07, floor), (s * i, y - s * 0.07, floor), (s * i, y - s * 0.07, top), (-s * i, y - s * 0.07, top), 2, 3,
               material="planks", paint=(0.75,) * 3, rust=0)
        for x in (-0.95, -0.32, 0.32, 0.95):
            k.box((x - 0.05, min(y, y + s * 0.06), floor), (x + 0.05, max(y, y + s * 0.06), top + 0.1), skip="y" if s > 0 else "Y", **look)
        for z in (1.9, 2.7):
            k.box((-w, min(y, y + s * 0.04), z), (w, max(y, y + s * 0.04), z + 0.08), skip="y" if s > 0 else "Y", **look)
        ladder(k, s * (w - 0.32), y, 1.1, 3.6, (1, 0, 0), (0, s, 0), OXIDE)
    # Rounded roof with seams, and the gables under it
    arc = []
    for i in range(9):
        a = -1 + i / 4
        arc.append((a * (w + 0.06), top - 0.02 + (crest - top) * (1 - abs(a) ** 2.2)))
    for (x, z), (u, v) in zip(arc, arc[1:]):
        for j in range(6):
            y, t = -half - 0.06 + j * (long + 0.12) / 6, -half - 0.06 + (j + 1) * (long + 0.12) / 6
            k.face(((x, y, z), (u, y, v), (u, t, v), (x, t, z)), paint=(0.16, 0.13, 0.12), rust=0.55, smooth=True)
        k.face(((x, half - 0.1, z - 0.05), (u, half - 0.1, v - 0.05), (u, -half + 0.1, v - 0.05), (x, -half + 0.1, z - 0.05)),
               material="planks", paint=(0.5,) * 3, rust=0, smooth=True)
        for j in range(1, 6):
            y = -half + j * long / 6
            seam = dict(paint=(0.16, 0.13, 0.12), rust=0.6)
            k.face(((x, y - 0.03, z + 0.035), (u, y - 0.03, v + 0.035), (u, y + 0.03, v + 0.035), (x, y + 0.03, z + 0.035)), **seam)
            for t, order in ((-0.03, 1), (0.03, -1)):
                k.face(((x, y + t, z - 0.01), (u, y + t, v - 0.01), (u, y + t, v + 0.035), (x, y + t, z + 0.035))[::order], **seam)
    for s in (-1, 1):
        points = [(x, s * half, z) for x, z in arc] + [(w, s * half, top - 0.1), (-w, s * half, top - 0.1)]
        k.face(points if s > 0 else points[::-1], **look)
        inner = [(x, s * (half - 0.07), z) for x, z in arc] + [(w, s * (half - 0.07), top - 0.1), (-w, s * (half - 0.07), top - 0.1)]
        k.face(inner[::-1] if s > 0 else inner, **look)
    k.box((-0.25, -half, crest + 0.0), (0.25, half, crest + 0.04), material="planks", paint=(0.6,) * 3, rust=0, turn=False)
    save("wagon_box", [k.build("wagon_box")])


def wagon_open():
    k = start()
    long, wide, floor, top = 10.0, 2.8, 1.1, 2.2
    paint = (0.075, 0.10, 0.105)
    chassis(k, long, wide, paint)
    half, w = long / 2, wide / 2
    look = dict(paint=paint, rust=0.55)
    k.wall((-w, -half, floor), (w, -half, floor), (w, half, floor), (-w, half, floor), 8, 3, paint=(0.16, 0.12, 0.1), rust=0.75)
    for s in (-1, 1):
        for x, flip in ((w, 1), (w - 0.05, -1)):
            a, b = (-half, half) if s * flip > 0 else (half, -half)
            k.wall((s * x, a, floor), (s * x, b, floor), (s * x, b, top), (s * x, a, top), 3, 10, paint=paint, rust=0.55 if flip > 0 else 0.7)
            y = s * (half - (0 if flip > 0 else 0.05))
            a, b = (w, -w) if s * flip > 0 else (-w, w)
            k.wall((a, y, floor), (b, y, floor), (b, y, top), (a, y, top), 3, 3, paint=paint, rust=0.55 if flip > 0 else 0.7)
        ribs(k, [-half + 0.05] + [-half + i * long / 8 for i in range(1, 8)] + [half - 0.05], s * w, floor, top, paint, 0.09)
        k.box((min(s * (w - 0.08), s * (w + 0.1)), -half - 0.08, top), (max(s * (w - 0.08), s * (w + 0.1)), half + 0.08, top + 0.07), **look)
        k.box((-w, min(s * (half - 0.05), s * (half + 0.09)), top), (w, max(s * (half - 0.05), s * (half + 0.09)), top + 0.07), skip="xX", **look)
        k.box((min(s * w, s * (w + 0.05)), -half, floor), (max(s * w, s * (w + 0.05)), half, floor + 0.08), skip="x" if s > 0 else "X", **look)
        for x in (-0.95, -0.32, 0.32, 0.95):
            y = s * half
            k.box((x - 0.05, min(y, y + s * 0.09), floor), (x + 0.05, max(y, y + s * 0.09), top), skip="y" if s > 0 else "Y", **look)
        ladder(k, s * w, s * (half - 0.5), 0.8, 2.2, (0, 1, 0), (s, 0, 0), paint)
        plate = -1.9 * s
        k.box((min(s * w, s * (w + 0.02)), plate - 0.33, 1.5), (max(s * w, s * (w + 0.02)), plate + 0.33, 1.85), paint=(0.5, 0.48, 0.42), rust=0.3)
    save("wagon_open", [k.build("wagon_open")])


def wagon_tank():
    k = start()
    long, wide = 10.0, 2.8
    black = (0.06, 0.06, 0.062)
    chassis(k, long, wide, black)
    half = long / 2
    r, z = 1.22, 2.42
    k.wall((-1.4, -half, 1.1), (1.4, -half, 1.1), (1.4, half, 1.1), (-1.4, half, 1.1), 6, 2, paint=black, rust=0.6)
    dome = [(0.0, 0.0), (0.05, 0.45), (0.16, 0.8), (0.32, 1.05), (0.5, 1.18), (0.66, r)]
    body = [(-half + 0.45 + t, q) for t, q in dome]
    body += [(y, r) for y in (-2.6, -1.3, 0.0, 1.3, 2.6)]
    body += [(half - 0.45 - t, q) for t, q in dome[::-1]]
    k.lathe((0, 0, z), body, 24, "Y", paint=(0.17, 0.16, 0.14), rust=0.42)
    for y in (-2.9, -0.95, 0.95, 2.9):  # Bands and saddles
        k.lathe((0, 0, z), [(y - 0.06, r), (y - 0.05, r + 0.025), (y + 0.05, r + 0.025), (y + 0.06, r)], 24, "Y", paint=DARK, rust=0.5)
        if abs(y) > 2:
            k.box((-1.05, y - 0.1, 1.1), (1.05, y + 0.1, 1.85), skip="z", paint=black, rust=0.5)
    k.lathe((0, 0, z + r - 0.12), [(0.0, 0.5), (0.36, 0.5), (0.42, 0.44), (0.45, 0.0)], 16, "Z", paint=(0.17, 0.16, 0.14), rust=0.4)
    k.lathe((0, 0, z + r + 0.32), [(0.0, 0.2), (0.12, 0.2), (0.15, 0.0)], 10, "Z", paint=DARK, rust=0.4)
    # Walkway with rails on top, ladders down both sides
    for s in (-1, 1):
        k.box((min(s * 0.55, s * 1.0), -0.95, z + r - 0.02), (max(s * 0.55, s * 1.0), 0.95, z + r + 0.02), paint=GREY, rust=0.6)
        for y in (-0.93, 0.0, 0.93):
            k.tube((s * 0.98, y, z + r), (s * 0.98, y, z + r + 0.75), 0.02, 4, caps=False, paint=(0.45, 0.32, 0.06), rust=0.4)
        for h in (0.4, 0.75):
            k.tube((s * 0.98, -0.93, z + r + h), (s * 0.98, 0.93, z + r + h), 0.018, 4, caps=False, paint=(0.45, 0.32, 0.06), rust=0.4)
        ladder(k, s * 1.24, 0.0, 1.1, z + r, (0, 1, 0), (s, 0, 0), GREY)
        k.box((min(s * 1.2, s * 1.24), s * 2.0 - 0.4, 2.2), (max(s * 1.2, s * 1.24), s * 2.0 + 0.4, 2.65), paint=(0.55, 0.5, 0.4), rust=0.25)
        # Railing at the ends
        for x in (-1.3, 1.3):
            k.tube((x, s * (half - 0.05), 1.1), (x, s * (half - 0.05), 2.0), 0.02, 4, caps=False, paint=GREY, rust=0.5)
        for h in (1.55, 2.0):
            k.tube((-1.3, s * (half - 0.05), h), (1.3, s * (half - 0.05), h), 0.018, 4, caps=False, paint=GREY, rust=0.5)
    save("wagon_tank", [k.build("wagon_tank")])


def wagon_flat():
    k = start()
    long, wide = 10.0, 2.8
    chassis(k, long, wide, (0.13, 0.05, 0.035))
    half, w = long / 2, wide / 2
    k.wall((-w, -half, 1.16), (w, -half, 1.16), (w, half, 1.16), (-w, half, 1.16), 10, 3, material="planks", paint=(0.75,) * 3, rust=0)
    for s in (-1, 1):
        a, b = (-half, half) if s > 0 else (half, -half)
        k.wall((s * w, a, 1.1), (s * w, b, 1.1), (s * w, b, 1.16), (s * w, a, 1.16), 1, 5, material="planks", paint=(0.6,) * 3, rust=0)
        k.wall((s * w, s * half, 1.1), (-s * w, s * half, 1.1), (-s * w, s * half, 1.16), (s * w, s * half, 1.16), material="planks", paint=(0.6,) * 3, rust=0)
        for i in range(6):
            y = -half + 0.8 + i * (long - 1.6) / 5
            lo, hi = sorted((s * w, s * (w + 0.1)))
            k.box((lo, y - 0.08, 0.86), (hi, y + 0.08, 1.12), skip="x" if s > 0 else "X", paint=DARK, rust=0.5)
            if i in (0, 2, 5):
                k.box((lo + 0.02, y - 0.04, 1.1), (hi - 0.02, y + 0.04, 1.85), skip="z", paint=DARK, rust=0.6)
    save("wagon_flat", [k.build("wagon_flat")])


def track():
    """Ten metres of straight track, on two parts: Rails and Bed."""
    k = start()
    random.seed(9)
    for i in range(16):
        y = -4.7 + i * 0.6267
        turn = Matrix.Rotation(random.uniform(-0.02, 0.02), 3, "Z")
        wide, dark = 1.27 + random.uniform(-0.03, 0.04), random.uniform(0.32, 0.55)
        k.box((-wide, y - 0.125, -0.06), (wide, y + 0.125, 0.05 + random.uniform(-0.01, 0.01)), skip="z", tilt=turn, material="timber",
              paint=(dark, dark * 0.9, dark * 0.8), rust=0, turn=True)
        for s in (-1, 1):
            k.box((s * 0.75 - 0.17, y - 0.08, 0.05), (s * 0.75 + 0.17, y + 0.08, 0.068), skip="z", paint=DARK, rust=0.8)
    # Section of a rail: foot, web, head
    half = [(0.0, 0.2), (0.03, 0.2), (0.036, 0.19), (0.036, 0.165), (0.01, 0.15), (0.01, 0.085), (0.07, 0.07), (0.07, 0.062)]
    outline = [(x, z) for x, z in half] + [(-x, z) for x, z in half[::-1][:-1]]
    for s in (-1, 1):
        for number, ((x, z), (u, v)) in enumerate(zip(outline, outline[1:])):
            if z == v == 0.062:
                continue
            shiny = z == v == 0.2
            k.face(((s * 0.7535 + x, -5, z), (s * 0.7535 + u, -5, v), (s * 0.7535 + u, 5, v), (s * 0.7535 + x, 5, z)),
                   paint=(0.32, 0.31, 0.3) if shiny else (0.12, 0.07, 0.05), rust=0.0 if shiny else 0.9)
        for x in (-0.028, 0.02):  # Fishplates
            k.box((s * 0.7535 + x, -0.32, 0.09), (s * 0.7535 + x + 0.012, 0.32, 0.15), paint=DARK, rust=0.8)
    # The normals of the rails have to look outwards whatever the order was.
    rails = k.build("Rails", shade=0.35)
    b = Kit(1.0)
    random.seed(2)
    xs = [-2.3, -1.75, -1.35, -0.7535, 0.0, 0.7535, 1.35, 1.75, 2.3]
    zs = [-0.42, -0.12, 0.0, -0.01, 0.015, -0.01, 0.0, -0.12, -0.42]
    rows = 11
    bump = {(i, j): random.uniform(-0.025, 0.025) if 0 < j < rows - 1 else 0.0 for i in range(9) for j in range(rows)}
    for i in range(8):
        for j in range(rows - 1):
            points = [(xs[a], -5 + 10 * c / (rows - 1), zs[a] + bump[a, c]) for a, c in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
            middle = 0.72 if 2 < i < 5 else 0.95
            b.face(points, material="gravel", paint=(middle, middle * 0.95, middle * 0.9), rust=0, smooth=True)
    save("track", [rails, b.build("Bed", ground=False)])


def buffer_stop():
    k = start()
    for s in (-1, 1):
        k.box((s * 0.75 - 0.08, -0.1, 0.0), (s * 0.75 + 0.08, 0.1, 1.15), skip="z", paint=(0.35, 0.04, 0.03), rust=0.5)
        k.box((s * 0.75 - 0.06, 0.1, 0.35), (s * 0.75 + 0.06, 1.55, 0.5), tilt=Matrix.Rotation(-0.62, 3, "X"), paint=DARK, rust=0.6)
    k.box((-1.3, -0.24, 0.8), (1.3, -0.1, 1.12), material="timber", paint=(0.6,) * 3, rust=0)
    for x in (-0.88, 0.88):
        k.tube((x, -0.24, 0.95), (x, -0.36, 0.95), 0.17, 10, paint=DARK, rust=0.5)
    save("buffer_stop", [k.build("buffer_stop")])


def locomotive():
    """CC0 model by 32kda. Its flat colours are baked again with rust, soot, worn paint and shade."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    folder = f"{SOURCE}/oga/locomotive00_zip/locomotive00_x"
    bpy.ops.import_scene.gltf(filepath=f"{folder}/locomotive00.glb")
    s = bpy.context.scene
    parts = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.data.transform(Matrix.Translation((0, 0, RAIL)))
    while len(o.data.uv_layers) > 1:
        o.data.uv_layers.remove(o.data.uv_layers[-1])
    # A fresh layout without overlaps, so that every place gets its own dirt.
    o.data.uv_layers[0].name = "old"
    fresh = o.data.uv_layers.new(name="UVMap")
    o.data.uv_layers.active = fresh
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0015)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = bpy.data.materials.new("bake")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    n.clear()
    def node(kind, **values):
        x = n.new(kind)
        for key, value in values.items():
            setattr(x, key, value)
        return x
    def picture(path, vector, colour=True, box=False):
        t = node("ShaderNodeTexImage", image=bpy.data.images.load(path, check_existing=True))
        if box:
            t.projection, t.projection_blend = "BOX", 0.2
        if not colour:
            t.image.colorspace_settings.name = "Non-Color"
        l.new(vector, t.inputs[0])
        return t.outputs[0]
    def mix(kind, share, a, b):
        x = node("ShaderNodeMix", data_type="RGBA", blend_type=kind)
        for socket, value in ((x.inputs[0], share), (x.inputs[6], a), (x.inputs[7], b)):
            if hasattr(value, "links"):
                l.new(value, socket)
            else:
                socket.default_value = value
        return x.outputs[2]
    def number(kind, a, b=0.0, c=0.0, clamp=True):
        x = node("ShaderNodeMath", operation=kind, use_clamp=clamp)
        for socket, value in zip(x.inputs, (a, b, c)):
            if hasattr(value, "links"):
                l.new(value, socket)
            else:
                socket.default_value = value
        return x.outputs[0]
    old = node("ShaderNodeUVMap", uv_map="old").outputs[0]
    place = node("ShaderNodeTexCoord").outputs["Object"]
    def scaled(size, z=1.0):
        x = node("ShaderNodeMapping")
        l.new(place, x.inputs[0])
        x.inputs["Scale"].default_value = (size, size, size * z)
        return x.outputs[0]
    base = picture(f"{folder}/locomotive00.png", old)
    dull = node("ShaderNodeHueSaturation")
    dull.inputs["Saturation"].default_value, dull.inputs["Value"].default_value = 0.72, 0.62
    l.new(base, dull.inputs["Color"])
    worn = picture(f"{SOURCE}/ph/tex/rusty_metal_04_Diffuse.jpg", scaled(0.45), box=True)
    split = node("ShaderNodeSeparateColor")
    l.new(worn, split.inputs[0])
    rusty = number("MULTIPLY", number("SUBTRACT", split.outputs[0], split.outputs[2]), 9.0)
    noise = node("ShaderNodeTexNoise")
    l.new(scaled(1.0, 0.35), noise.inputs["Vector"])
    noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = 1.1, 8.0
    high = node("ShaderNodeSeparateXYZ")
    l.new(place, high.inputs[0])
    low_down = number("SUBTRACT", 1.0, number("DIVIDE", high.outputs[2], 2.6))
    much = number("MULTIPLY", number("SUBTRACT", number("ADD", noise.outputs[0], number("MULTIPLY", low_down, 0.16)), 0.56), 7.0)
    share = number("MULTIPLY", rusty, much)
    colour = mix("MIX", share, dull.outputs[0], picture(f"{SOURCE}/ph/tex/rust_coarse_01_Diffuse.jpg", scaled(0.6), box=True))
    # Streaks running down, dust from below, soot
    streak = node("ShaderNodeTexNoise")
    l.new(scaled(1.0, 0.05), streak.inputs["Vector"])
    streak.inputs["Scale"].default_value, streak.inputs["Detail"].default_value = 5.0, 6.0
    colour = mix("MULTIPLY", 0.8, colour, mix("MIX", number("MULTIPLY", number("SUBTRACT", streak.outputs[0], 0.4), 4.0), (0.42, 0.4, 0.37, 1), (1.1, 1.1, 1.1, 1)))
    colour = mix("MIX", number("MULTIPLY", low_down, number("MULTIPLY", noise.outputs[0], 0.8)), colour, (0.17, 0.125, 0.085, 1))
    shade = node("ShaderNodeAmbientOcclusion", samples=16)
    shade.inputs["Distance"].default_value = 0.9
    colour = mix("MULTIPLY", 0.85, colour, shade.outputs["Color"])
    glow = node("ShaderNodeEmission")
    l.new(colour, glow.inputs[0])
    l.new(glow.outputs[0], node("ShaderNodeOutputMaterial").inputs[0])
    result = bpy.data.images.new("locomotive", 2048, 2048)
    goal = node("ShaderNodeTexImage", image=result)
    n.active = goal
    o.data.materials.clear()
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.material_index = 0
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = 8
    s.view_settings.view_transform = "Standard"
    bpy.ops.object.bake(type="EMIT", margin=6)
    result.scale(1024, 1024)
    o.data.uv_layers.remove(o.data.uv_layers["old"])
    real = bpy.data.materials.new("locomotive")
    real.use_nodes = True
    out = next(x for x in real.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    t = real.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = result
    real.node_tree.links.new(t.outputs[0], out.inputs["Base Color"])
    out.inputs["Roughness"].default_value, out.inputs["Metallic"].default_value = 0.62, 0.0
    o.data.materials.clear()
    o.data.materials.append(real)
    o.name = o.data.name = "locomotive"
    c = np.array([v.co for v in o.data.vertices])
    print("@size locomotive", (c.max(0) - c.min(0)).round(2), "from", c.min(0).round(2), "faces", len(o.data.polygons))
    if len(o.data.polygons) > 9000:
        less = o.modifiers.new("less", "DECIMATE")
        less.ratio = 9000 / len(o.data.polygons)
        less.delimit = {"UV"}
        bpy.ops.object.modifier_apply(modifier="less")
    for x in list(bpy.data.objects):
        if x != o:
            bpy.data.objects.remove(x)
    bpy.ops.export_scene.gltf(filepath=f"{RESULT}/locomotive.glb", export_animations=False, export_image_format="JPEG", export_image_quality=90)


# --- Farm and station -----------------------------------------------------------

def fence_field():
    """Three metres; the right post belongs to the next piece."""
    k = start(1.0)
    random.seed(5)
    grey = (0.85, 0.83, 0.8)
    k.tube((-1.5, 0, -0.3), (-1.49, 0.01, 1.25), 0.075, 7, 0.06, material="timber", paint=grey, rust=0)
    k.tube((0.0, 0, -0.3), (0.02, 0.0, 1.18), 0.06, 6, 0.05, material="timber", paint=grey, rust=0)
    for z, tilt in ((0.42, 0.015), (0.76, -0.02), (1.06, 0.01)):
        k.box((-1.56, 0.05, z - 0.065), (1.56, 0.085, z + 0.065), tilt=Matrix.Rotation(tilt, 3, "Y"), material="timber",
              paint=[c * random.uniform(0.8, 1.05) for c in grey], rust=0, turn=True)
    save("fence_field", [k.build("fence_field", 0.6)])


def power_pole():
    k = start(1.0)
    wood = dict(material="timber", paint=(0.42, 0.36, 0.3), rust=0)
    k.tube((0, 0, -0.5), (0, 0, 8.2), 0.15, 9, 0.1, rings=3, **wood)
    for z, w in ((7.75, 1.1), (6.95, 0.85)):
        k.box((-w, 0.1, z - 0.06), (w, 0.2, z + 0.06), turn=True, **wood)
        for s in (-1, 1):
            k.tube((s * w * 0.55, 0.22, z), (0.0, 0.14, z - 0.55), 0.018, 4, caps=False, paint=DARK, rust=0.5)
        for x in (-w + 0.12, -w + 0.55, w - 0.55, w - 0.12):
            k.tube((x, 0.15, z + 0.05), (x, 0.15, z + 0.12), 0.02, 4, caps=False, paint=DARK, rust=0.4)
            k.lathe((x, 0.15, z + 0.1), [(0.0, 0.05), (0.04, 0.055), (0.06, 0.035), (0.12, 0.03), (0.13, 0.0)], 6, "Z",
                    paint=(0.3, 0.32, 0.31), rust=0)
    k.box((0.1, -0.11, 1.6), (0.14, 0.11, 1.9), paint=(0.5, 0.42, 0.1), rust=0.35)
    save("power_pole", [k.build("power_pole", 0.6)])


def hay_bale():
    """Round bale, lying on its side, axis along x."""
    k = start(0.7)
    r = 0.7
    straw = dict(material="straw", paint=(0.95, 0.88, 0.75), rust=0)
    k.lathe((0, 0, r - 0.03), [(-0.6, 0.0), (-0.585, 0.3), (-0.6, 0.55), (-0.54, 0.66), (-0.3, r), (0.0, r - 0.015), (0.3, r), (0.54, 0.66),
                        (0.6, 0.55), (0.585, 0.3), (0.6, 0.0)], 16, "X", **straw)
    save("hay_bale", [k.build("hay_bale", 0.8)])


def water_tower():
    k = start()
    steel = dict(paint=(0.2, 0.21, 0.2), rust=0.45)
    top, spread = 7.0, 1.5
    legs = [(x * spread, y * spread) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for x, y in legs:
        k.box((x * 1.35 - 0.3, y * 1.35 - 0.3, -0.4), (x * 1.35 + 0.3, y * 1.35 + 0.3, 0.25), skip="z", material="concrete", paint=(1.6, 1.55, 1.45), rust=0)
        k.tube((x * 1.35, y * 1.35, 0.2), (x, y, top), 0.11, 8, caps=False, rings=3, **steel)
    for n, z in enumerate((0.9, 3.1, 5.2)):
        w, v = 1.35 - 0.35 * z / top, 1.35 - 0.35 * (z + 1.9) / top
        for (a, b), (c, d) in zip(legs, legs[1:] + legs[:1]):
            k.tube((a * w, b * w, z), (c * w, d * w, z), 0.05, 6, caps=False, **steel)
            if n < 2:
                k.tube((a * w, b * w, z), (c * v, d * v, z + 1.9), 0.022, 4, caps=False, **steel)
                k.tube((c * w, d * w, z), (a * v, b * v, z + 1.9), 0.022, 4, caps=False, **steel)
    k.lathe((0, 0, top), [(0.0, 0.0), (0.0, 2.3), (0.1, 2.3), (0.1, 0.0)], 20, "Z", paint=DARK, rust=0.55)
    k.lathe((0, 0, top + 0.1), [(0.0, 1.9), (0.75, 1.9), (0.76, 1.93), (0.84, 1.93), (0.85, 1.9), (1.6, 1.9), (1.61, 1.93), (1.69, 1.93),
                                (1.7, 1.9), (2.6, 1.9), (2.62, 2.02), (2.68, 2.02), (3.35, 0.35), (3.36, 0.3), (3.6, 0.28), (3.7, 0.0)], 20, "Z",
            paint=(0.24, 0.2, 0.16), rust=0.5)
    k.tube((0, 0, 0), (0, 0, top), 0.16, 10, caps=False, rings=3, **steel)
    for i in range(10):
        a, b = math.tau * i / 10, math.tau * (i + 1) / 10
        p, q = Vector((math.cos(a), math.sin(a), 0)) * 2.25, Vector((math.cos(b), math.sin(b), 0)) * 2.25
        k.tube(p + Vector((0, 0, top + 0.1)), p + Vector((0, 0, top + 1.05)), 0.02, 4, caps=False, **steel)
        for h in (0.6, 1.05):
            k.tube(p + Vector((0, 0, top + h)), q + Vector((0, 0, top + h)), 0.018, 4, caps=False, **steel)
    ladder(k, 0.0, -2.35, 0.3, top + 1.0, (1, 0, 0), (0, -1, 0), GREY)
    save("water_tower", [k.build("water_tower")])


def shell(k, w, half, base, eaves, ridge, material, paint, openings=()):
    """Four walls with gables. openings: side x or y sign, middle, half width, bottom, top."""
    for s in (-1, 1):
        for axis in "xy":
            far = half if axis == "x" else w
            holes = sorted(o for o in ((m, h, z0, z1) for a, t, m, h, z0, z1 in openings if a == axis and t == s))
            def at(u, z):
                return (s * w, u, z) if axis == "x" else (u, s * half, z)
            flip = (axis == "x") == (s > 0)
            def sheet(u0, u1, z0, z1):
                if u1 - u0 < 0.01 or z1 - z0 < 0.01:
                    return
                a, b = (u0, u1) if flip else (u1, u0)
                k.wall(at(a, z0), at(b, z0), at(b, z1), at(a, z1), max(1, round((z1 - z0) / 1.1)), max(1, round((u1 - u0) / 1.6)),
                       material=material, paint=paint, rust=0, turn=material == "planks")
            u = -far
            for m, h, z0, z1 in holes:
                sheet(u, m - h, base, eaves)
                sheet(m - h, m + h, base, z0)
                sheet(m - h, m + h, z1, eaves)
                u = m + h
            sheet(u, far, base, eaves)
        points = [(-w, s * half, eaves), (w, s * half, eaves), (0, s * half, ridge)]
        k.face(points if s < 0 else points[::-1], material=material, paint=paint, rust=0, turn=material == "planks")


def slopes(k, w, half, eaves, ridge, over, material, paint, rust=0.0, thick=0.08, rows=4, columns=8):
    fall = (ridge - eaves) / w
    for s in (-1, 1):
        x, z = s * (w + over), eaves - over * fall + thick
        a, b = (-half - over, half + over) if s > 0 else (half + over, -half - over)
        k.wall((x, a, z), (x, b, z), (0, b, ridge + thick), (0, a, ridge + thick), rows, columns, material=material, paint=paint, rust=rust)
        k.wall((x, b, z - thick), (x, a, z - thick), (0, a, ridge), (0, b, ridge), 2, 4, material="timber", paint=(0.5, 0.45, 0.4), rust=0)
        k.wall((x, a, z - thick), (x, b, z - thick), (x, b, z), (x, a, z), 1, 1, material="timber", paint=(0.6, 0.55, 0.5), rust=0)
        for t in (-1, 1):
            y = t * (half + over)
            points = [(x, y, z - thick - 0.06), (0, y, ridge - 0.06), (0, y, ridge + thick), (x, y, z)]
            k.face(points if s * t < 0 else points[::-1], material="timber", paint=(0.7, 0.65, 0.6), rust=0)


def leaf_door(k, axis, s, far, m, h, z0, z1, paint):
    """Closed double door with cross braces, a little in front of the wall."""
    def slab(u0, u1, a, b, near, out, **look):
        lo, hi = sorted((s * (far + near), s * (far + out)))
        k.box((lo, u0, a) if axis == "x" else (u0, lo, a), (hi, u1, b) if axis == "x" else (u1, hi, b), **look)
    slab(m - h, m + h, z0, z1, -0.04, 0.03, material="planks", paint=paint, rust=0, turn=True)
    beam = dict(material="timber", paint=[c * 0.75 for c in paint], rust=0)
    for u in (m - h, m - 0.09, m + 0.01, m + h - 0.12):
        slab(u, u + 0.12 if u != m - 0.09 else m - 0.01, z0, z1, 0.03, 0.07, **beam)
    for z in (z0 + 0.1, (z0 + z1) / 2, z1 - 0.22):
        slab(m - h, m + h, z, z + 0.12, 0.03, 0.065, turn=True, **beam)


def barn():
    k = start()
    w, half, eaves, ridge = 4.0, 6.0, 3.4, 6.3
    red = (0.62, 0.34, 0.26)
    k.box((-w - 0.06, -half - 0.06, -0.6), (w + 0.06, half + 0.06, 0.35), skip="z", material="concrete", paint=(1.7, 1.65, 1.5), rust=0)
    gates = [("y", -1, 0.0, 1.5, 0.35, 3.1), ("y", 1, 0.0, 1.5, 0.35, 3.1), ("x", 1, 2.5, 0.6, 1.4, 2.3), ("x", 1, -2.5, 0.6, 1.4, 2.3),
             ("x", -1, 2.5, 0.6, 1.4, 2.3), ("x", -1, -2.5, 0.6, 1.4, 2.3)]
    shell(k, w, half, 0.35, eaves, ridge, "planks", red)
    slopes(k, w, half, eaves, ridge, 0.45, "coat", (0.2, 0.19, 0.18), 0.55)
    for axis, s, m, h, z0, z1 in gates:
        leaf_door(k, axis, s, w if axis == "x" else half, m, h, z0, z1, (0.5, 0.42, 0.34))
    for s in (-1, 1):  # Hatch to the hay, corner posts
        leaf_door(k, "y", s, half, 0.0, 0.55, 4.0, 5.1, (0.5, 0.42, 0.34))
        for x in (-1, 1):
            k.box((x * w - 0.1, s * half - 0.1, 0.35), (x * w + 0.1, s * half + 0.1, eaves), skip="zZ", material="timber", paint=(0.6, 0.5, 0.42), rust=0)
    save("barn", [k.build("barn", 2.2)])


def station():
    """Small country station; the platform side is +x."""
    k = start(0.45)
    w, half, eaves, ridge, base = 3.2, 6.5, 3.8, 6.0, 0.5
    k.box((-w - 0.08, -half - 0.08, -0.6), (w + 0.08, half + 0.08, base), skip="z", material="concrete", paint=(1.8, 1.7, 1.6), rust=0)
    holes = []
    for s in (-1, 1):
        holes += [("x", s, m, 0.5, 1.35, 2.85) for m in (-4.9, -2.6, 2.6, 4.9)]
        holes += [("x", s, 0.0, 0.7, base, 2.95), ("y", s, 0.0, 0.5, 1.35, 2.85)]
    shell(k, w, half, base, eaves, ridge, "brick", (0.95, 0.9, 0.85), openings=holes)
    slopes(k, w, half, eaves, ridge, 0.55, "roof", (0.75, 0.7, 0.7))
    white = dict(material="plaster", paint=(1.0, 0.95, 0.86), rust=0)
    for axis, s, m, h, z0, z1 in holes:
        far = w if axis == "x" else half
        def slab(u0, u1, a, b, near, out, **look):
            lo, hi = sorted((s * (far + near), s * (far + out)))
            k.box((lo, u0, a) if axis == "x" else (u0, lo, a), (hi, u1, b) if axis == "x" else (u1, hi, b), **look)
        door = z0 == base
        slab(m - h, m + h, z0, z1, -0.18, -0.12, paint=(0.05, 0.11, 0.08) if door else (0.012, 0.016, 0.02), rust=0.15 if door else 0.0)
        for u in (m - h - 0.13, m + h):
            slab(u, u + 0.13, z0 - (0 if door else 0.1), z1, -0.12, 0.05, **white)
        slab(m - h - 0.2, m + h + 0.2, z1, z1 + 0.2, -0.12, 0.08, **white)
        if not door:
            slab(m - h - 0.2, m + h + 0.2, z0 - 0.12, z0, -0.12, 0.12, **white)
            wood = dict(paint=(0.42, 0.4, 0.34), rust=0.15)
            slab(m - 0.03, m + 0.03, z0, z1, -0.13, -0.08, **wood)
            slab(m - h, m + h, z1 - 0.52, z1 - 0.46, -0.13, -0.08, **wood)
            for u in (m - h, m + h - 0.05):
                slab(u, u + 0.05, z0, z1, -0.13, -0.08, **wood)
    # Roof over the platform on four posts
    k.wall((w, -half + 0.6, 3.35), (w + 2.6, -half + 0.6, 3.0), (w + 2.6, half - 0.6, 3.0), (w, half - 0.6, 3.35), 6, 2, paint=(0.1, 0.13, 0.1), rust=0.5)
    k.wall((w + 2.6, -half + 0.6, 2.95), (w, -half + 0.6, 3.3), (w, half - 0.6, 3.3), (w + 2.6, half - 0.6, 2.95), 6, 2, material="planks", paint=(0.7,) * 3, rust=0)
    k.box((w + 2.55, -half + 0.6, 2.86), (w + 2.65, half - 0.6, 3.06), paint=(0.1, 0.13, 0.1), rust=0.4)
    for y in (-5.4, -1.8, 1.8, 5.4):
        k.box((w + 2.2, y - 0.07, -0.3), (w + 2.34, y + 0.07, 2.98), skip="zZ", material="timber", paint=(0.55, 0.48, 0.42), rust=0)
        for t in (-0.45, 0.45):
            k.tube((w + 2.27, y, 2.45), (w + 2.27, y + t, 2.95), 0.04, 4, caps=False, material="timber", paint=(0.55, 0.48, 0.42), rust=0)
    for y in (-3.6, 3.6):
        k.box((-0.4, y - 0.3, 5.0), (0.4, y + 0.3, 6.9), skip="z", material="brick", paint=(0.75, 0.7, 0.66), rust=0)
        k.box((-0.48, y - 0.38, 6.9), (0.48, y + 0.38, 7.05), material="concrete", paint=(1.2, 1.15, 1.1), rust=0)
    save("station", [k.build("station", 2.0)])


def ruin():
    """Two corners and one straight piece of a burnt-out brick building."""
    pieces = []
    for name, lengths, seed in (("Corner", (4.0, 3.0), 3), ("Straight", (4.5, 0.0), 8)):
        k = start(0.5) if not pieces else Kit(0.5)
        random.seed(seed)
        for number, long in enumerate(lengths):
            if long == 0.0:
                continue
            steps = int(long / 0.5)
            tops = [max(0.5, min(3.3, 3.2 - 2.4 * (i / steps) ** 1.4 + random.uniform(-0.45, 0.35))) for i in range(steps)]
            for i, top in enumerate(tops):
                a, b = i * 0.5, i * 0.5 + 0.5
                top = round(top / 0.25) * 0.25
                window = number == 0 and i in (3, 4)
                for z0, z1 in ([(0, 0.95)] + ([(2.1, top)] if top > 2.2 else []) if window else [(0, top)]):
                    low, high = ((a, -0.18, z0 - (0.4 if z0 == 0 else 0)), (b, 0.18, z1)) if number == 0 else ((-0.18, a, z0 - 0.4), (0.18, b, z1))
                    k.box(low, high, skip="z" if z0 == 0 else "", material="brick", paint=(0.72, 0.66, 0.62), rust=0)
        for _ in range(9):  # Fallen bricks
            x, y = random.uniform(0.2, 3.6), random.uniform(0.4, 1.6) * random.choice((-1, 1))
            q = random.uniform(0.12, 0.3)
            k.box((x - q, y - q * 0.7, -0.05), (x + q, y + q * 0.7, q), skip="z", tilt=Matrix.Rotation(random.uniform(0, 3), 3, "Z")
                  @ Matrix.Rotation(random.uniform(-0.4, 0.4), 3, "X"), material="brick", paint=(0.6, 0.55, 0.52), rust=0)
        pieces.append(k.build(name, 1.2))
    save("ruin", pieces)


def farm():
    fence_field()
    power_pole()
    hay_bale()
    water_tower()
    barn()
    station()
    ruin()


def railway():
    wagon_box()
    wagon_open()
    wagon_tank()
    wagon_flat()
    track()
    buffer_stop()


if __name__ == "__main__":
    for step in WHAT.split(","):
        globals()[step]()
