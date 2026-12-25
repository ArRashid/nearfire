"""Motion maths for bake_moves.py: reads skeletons and moves (glTF, BVH), poses, limbs, writes glTF.

Everything is metres, y up, people look along +z, as in glTF. Rotations are matrices [..., 3, 3].
"""
import json
import struct
import numpy as np

TYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTHS = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16, "VEC2": 2}


# --- Rotations -----------------------------------------------------------------------

def matrix(q):
    q = np.asarray(q, float)
    q = q / np.linalg.norm(q, axis=-1, keepdims=True)
    x, y, z, w = np.moveaxis(q, -1, 0)
    return np.stack([np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], -1),
                     np.stack([2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], -1),
                     np.stack([2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1)], -2)


def quaternion(m):
    """x, y, z, w."""
    m = np.asarray(m, float)
    k = np.empty(m.shape[:-2] + (4, 4))
    xx, yy, zz = m[..., 0, 0], m[..., 1, 1], m[..., 2, 2]
    xy, xz, yz = m[..., 0, 1] + m[..., 1, 0], m[..., 0, 2] + m[..., 2, 0], m[..., 1, 2] + m[..., 2, 1]
    a, b, c = m[..., 2, 1] - m[..., 1, 2], m[..., 0, 2] - m[..., 2, 0], m[..., 1, 0] - m[..., 0, 1]
    rows = [[xx - yy - zz, xy, xz, a], [xy, yy - xx - zz, yz, b], [xz, yz, zz - xx - yy, c], [a, b, c, xx + yy + zz]]
    for i in range(4):
        for j in range(4):
            k[..., i, j] = rows[i][j]
    return np.linalg.eigh(k)[1][..., :, 3]


def about(axis, angle):
    """Rotation about an axis, or arrays of both."""
    axis = unit(np.asarray(axis, float))
    half = np.asarray(angle, float)[..., None] / 2.0
    axis, half = np.broadcast_arrays(axis, half)
    return matrix(np.concatenate([axis * np.sin(half), np.cos(half[..., :1])], -1))


def vector(m):
    """Rotation vector: axis times angle."""
    q = quaternion(m)
    q = q * np.where(q[..., 3:] < 0, -1.0, 1.0)
    s = np.linalg.norm(q[..., :3], axis=-1, keepdims=True)
    return q[..., :3] * np.where(s > 1e-9, 2.0 * np.arctan2(s, q[..., 3:]) / np.maximum(s, 1e-9), 2.0)


def from_vector(v):
    return about(np.where(np.linalg.norm(v, axis=-1, keepdims=True) > 1e-9, v, [0.0, 1.0, 0.0]),
                 np.linalg.norm(v, axis=-1))


def mix(a, b, share):
    share = np.asarray(share, float)
    return from_vector(vector(b @ np.swapaxes(a, -1, -2)) * share[..., None]) @ a


def mean(m):
    """Average over the first axis."""
    q = quaternion(m)
    return matrix(np.linalg.eigh(np.einsum("n...i,n...j->...ij", q, q))[1][..., :, 3])


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def between(a, b):
    """The smallest turn from one direction to another."""
    a, b = np.broadcast_arrays(unit(np.asarray(a, float)), unit(np.asarray(b, float)))
    axis = np.cross(a, b)
    return about(np.where(np.linalg.norm(axis, axis=-1, keepdims=True) > 1e-9, axis, [1.0, 0.0, 0.0]),
                 np.arctan2(np.linalg.norm(axis, axis=-1), (a * b).sum(-1)))


def yaw_of(m):
    """How far a rotation turns +z around the vertical."""
    return np.arctan2(m[..., 0, 2], m[..., 2, 2])


def apply(m, v):
    return np.einsum("...ij,...j->...i", m, v)


# --- Curves that repeat --------------------------------------------------------------

def smooth(x, width):
    """Gaussian over a closed loop; width in frames."""
    if width <= 0:
        return x
    n = len(x)
    d = np.minimum(np.arange(n), n - np.arange(n))
    k = np.exp(-0.5 * (d / width) ** 2)
    k /= k.sum()
    return np.real(np.fft.ifft(np.fft.fft(x, axis=0) * np.fft.fft(k).reshape((-1,) + (1,) * (x.ndim - 1)), axis=0))


def at(x, places, loop=True):
    """Values between frames, linear."""
    n = len(x)
    places = np.asarray(places, float)
    low = np.floor(places).astype(int)
    part = (places - low).reshape((-1,) + (1,) * (x.ndim - 1))
    a, b = (low % n, (low + 1) % n) if loop else (np.clip(low, 0, n - 1), np.clip(low + 1, 0, n - 1))
    return x[a] * (1 - part) + x[b] * part


def turns_at(m, places, loop=True):
    n = len(m)
    places = np.asarray(places, float)
    low = np.floor(places).astype(int)
    a, b = (low % n, (low + 1) % n) if loop else (np.clip(low, 0, n - 1), np.clip(low + 1, 0, n - 1))
    part = (places - low).reshape((-1,) + (1,) * (m.ndim - 3))
    return mix(m[a], m[b], np.broadcast_to(part, m[a].shape[:-2]))


# --- Files ---------------------------------------------------------------------------

def _unpack(data, count, stride):
    """Vertex codec of meshoptimizer, version 0."""
    assert data[0] == 0xA0, "another version of the meshopt codec"
    last = np.frombuffer(data[len(data) - stride:], "u1").copy()
    out = np.zeros((count, stride), "u1")
    size = min((8192 // stride) & ~15, 256)
    place = 1
    for start in range(0, count, size):
        rows = min(size, count - start)
        groups = (rows + 15) // 16
        for k in range(stride):
            head = data[place:place + (groups + 3) // 4]
            place += len(head)
            deltas = []
            for g in range(groups):
                bits = [0, 2, 4, 8][(head[g // 4] >> (g % 4 * 2)) & 3]
                raw = data[place:place + 2 * bits]
                place += len(raw)
                if bits in (0, 8):
                    deltas += raw if bits else bytes(16)
                    continue
                top = (1 << bits) - 1
                for i in range(16):
                    value = (raw[i * bits // 8] >> (8 - bits - i * bits % 8)) & top
                    if value == top:
                        value = data[place]
                        place += 1
                    deltas.append(value)
            d = np.array(deltas[:rows], int)
            out[start:start + rows, k] = (last[k] + np.cumsum((d >> 1) ^ -(d & 1))) & 255
            last[k] = out[start + rows - 1, k]
    return out


def _quaternions(raw):
    v = raw.view("<i2").astype(int)
    q = v[:, :3] / (np.sqrt(2.0) * (v[:, 3:] | 3))
    q = np.column_stack([q, np.sqrt(np.maximum(0.0, 1.0 - (q * q).sum(1)))])
    out = np.zeros_like(q)
    for k in range(4):
        out[np.arange(len(q)), (v[:, 3] + 1 + k) & 3] = q[:, k]
    return np.round(out * 32767).astype("<i2").view("u1").reshape(len(q), 8)


def _exponents(raw):
    v = raw.view("<i4")
    return np.ldexp(((v << 8) >> 8).astype("<f4"), v >> 24).astype("<f4")


class Gltf:
    def __init__(self, path):
        data = open(path, "rb").read()
        size = struct.unpack("<I", data[12:16])[0]
        self.tree = json.loads(data[20:20 + size])
        self.data = data[28 + size:]
        for v in self.tree["bufferViews"]:
            packed = v.get("extensions", {}).get("EXT_meshopt_compression")
            if packed:
                start = packed.get("byteOffset", 0)
                rows = _unpack(self.data[start:start + packed["byteLength"]], packed["count"], packed["byteStride"])
                filtered = packed.get("filter", "NONE")
                v["plain"] = {"NONE": lambda x: x, "QUATERNION": _quaternions,
                              "EXPONENTIAL": _exponents}[filtered](rows).tobytes()
        nodes = self.tree["nodes"]
        self.names = [n.get("name", str(i)) for i, n in enumerate(nodes)]
        self.parent = [-1] * len(nodes)
        for i, n in enumerate(nodes):
            for c in n.get("children", []):
                self.parent[c] = i
        self.order = []
        todo = [i for i, p in enumerate(self.parent) if p < 0]
        while todo:
            i = todo.pop(0)
            self.order.append(i)
            todo += nodes[i].get("children", [])
        self.t = np.array([n.get("translation", [0, 0, 0]) for n in nodes], float)
        self.r = np.array([n.get("rotation", [0, 0, 0, 1]) for n in nodes], float)

    def read(self, number):
        a = self.tree["accessors"][number]
        v = self.tree["bufferViews"][a["bufferView"]]
        width = WIDTHS[a["type"]]
        kind = np.dtype(TYPES[a["componentType"]])
        data = v.get("plain", self.data)
        start = (0 if "plain" in v else v.get("byteOffset", 0)) + a.get("byteOffset", 0)
        step = v.get("byteStride", 0) or kind.itemsize * width
        rows = np.frombuffer(data, "u1", step * (a["count"] - 1) + kind.itemsize * width, start)
        out = np.stack([rows[i * step:i * step + kind.itemsize * width] for i in range(a["count"])])
        out = out.copy().view(kind).reshape(a["count"], width).astype(float)
        return out / np.iinfo(kind).max if a.get("normalized") else out

    def moves(self):
        return [a["name"] for a in self.tree.get("animations", [])]

    def world(self, t, r):
        """t, r: [frame, node, ...] of every node. Returns rotations and places in the world."""
        turns, places = np.zeros(r.shape[:-1] + (3, 3)), np.zeros(t.shape)
        local = matrix(r)
        for i in self.order:
            p = self.parent[i]
            if p < 0:
                turns[:, i], places[:, i] = local[:, i], t[:, i]
            else:
                turns[:, i] = turns[:, p] @ local[:, i]
                places[:, i] = places[:, p] + apply(turns[:, p], t[:, i])
        return turns, places

    def rest(self):
        turns, places = self.world(self.t[None], self.r[None])
        return turns[0], places[0]

    def play(self, name, rate=30.0):
        """World rotations and places of a move, at a steady rate."""
        move = next(a for a in self.tree["animations"] if a["name"] == name)
        channels = []
        end = 0.0
        for c in move["channels"]:
            s = move["samplers"][c["sampler"]]
            times, values = self.read(s["input"])[:, 0], self.read(s["output"])
            if s.get("interpolation") == "CUBICSPLINE":
                values = values.reshape(len(times), 3, -1)[:, 1]
            channels.append((c["target"]["node"], c["target"]["path"], times, values))
            end = max(end, times[-1])
        count = max(int(round(end * rate)), 1) + 1
        when = np.linspace(0.0, end, count)
        t, r = np.repeat(self.t[None], count, 0), np.repeat(self.r[None], count, 0)
        for node, path, times, values in channels:
            if path == "scale":
                continue
            if path == "rotation":
                for i in range(1, len(values)):
                    if values[i] @ values[i - 1] < 0:
                        values[i] *= -1
            out = np.stack([np.interp(when, times, values[:, k]) for k in range(values.shape[1])], -1)
            (r if path == "rotation" else t)[:, node] = out
        return self.world(t, r)


def _euler(axis, angle):
    c, s, o, e = np.cos(angle), np.sin(angle), np.zeros_like(angle), np.ones_like(angle)
    rows = {"X": [[e, o, o], [o, c, -s], [o, s, c]], "Y": [[c, o, s], [o, e, o], [-s, o, c]],
            "Z": [[c, -s, o], [s, c, o], [o, o, e]]}[axis]
    return np.moveaxis(np.array(rows), 2, 0)


def bvh(path, scale=0.01):
    """names, rest places, world rotations and world places of a capture, and its rate."""
    lines = open(path).read().split("\n")
    names, parent, offset, channels, stack, i = [], [], [], [], [], 0
    while not lines[i].strip().startswith("MOTION"):
        w = lines[i].split()
        if w and w[0] in ("ROOT", "JOINT", "End"):
            names.append(w[1] if w[0] != "End" else names[-1] + "End")
            parent.append(stack[-1] if stack else -1)
            channels.append([])
            offset.append([0.0] * 3)
        elif w and w[0] == "{":
            stack.append(len(names) - 1)
        elif w and w[0] == "}":
            stack.pop()
        elif w and w[0] == "OFFSET":
            offset[-1] = [float(x) for x in w[1:4]]
        elif w and w[0] == "CHANNELS":
            channels[-1] = w[2:]
        i += 1
    count = int(lines[i + 1].split()[1])
    rate = 1.0 / float(lines[i + 2].split()[2])
    data = np.array(" ".join(lines[i + 3:i + 3 + count]).split(), float).reshape(count, -1)
    offset = np.array(offset) * scale
    turns, places, rest, k = [], [], [], 0
    for j, p in enumerate(parent):
        local, shift = np.tile(np.eye(3), (count, 1, 1)), np.tile(offset[j], (count, 1))
        for c in channels[j]:
            if c.endswith("position"):
                shift[:, "XYZ".index(c[0])] = data[:, k] * scale
            else:
                local = local @ _euler(c[0], np.radians(data[:, k]))
            k += 1
        rest.append(offset[j] + (rest[p] if p >= 0 else 0.0))
        turns.append(local if p < 0 else turns[p] @ local)
        places.append(shift if p < 0 else places[p] + apply(turns[p], shift))
    return names, np.array(rest), np.stack(turns, 1), np.stack(places, 1), rate


# --- The soldier ---------------------------------------------------------------------

class Body:
    """The skeleton of the soldiers: bones with parents first."""

    def __init__(self, path):
        g = Gltf(path)
        joints = set(g.tree["skins"][0]["joints"])
        order = [i for i in g.order if i in joints]
        self.names = [g.names[i] for i in order]
        self.id = {n: i for i, n in enumerate(self.names)}
        self.parent = [order.index(g.parent[i]) if g.parent[i] in joints else -1 for i in order]
        turns, places = g.rest()
        self.rest_turn, self.rest_place = turns[order], places[order]
        self.t, self.r = g.t[order], g.r[order]
        if self.parent[0] < 0:
            self.t[0], self.r[0] = self.rest_place[0], quaternion(self.rest_turn[0])

    def rest(self, count):
        return Pose(self, np.repeat(self.rest_place[None, self.id["Pelvis"]], count, 0),
                    np.repeat(matrix(self.r)[None], count, 0))


class Pose:
    """A move: where the pelvis is, and the rotation of each bone in its parent."""

    def __init__(self, body, hips, local):
        self.body, self.hips, self.local = body, hips.copy(), local.copy()

    def __len__(self):
        return len(self.hips)

    def copy(self):
        return Pose(self.body, self.hips, self.local)

    def world(self):
        b = self.body
        turns, places = np.zeros(self.local.shape), np.zeros(self.local.shape[:2] + (3,))
        for i, p in enumerate(b.parent):
            if p < 0:
                turns[:, i], places[:, i] = self.local[:, i], b.t[i]
            else:
                turns[:, i] = turns[:, p] @ self.local[:, i]
                places[:, i] = places[:, p] + apply(turns[:, p], b.t[i])
            if b.names[i] == "Pelvis":
                places[:, i] = self.hips
        return turns, places

    def turn(self, bone, new, keep=()):
        """Sets the world rotation of a bone; its children follow, except those in keep."""
        i = self.body.id[bone]
        turns, _ = self.world()
        old = {k: turns[:, self.body.id[k]].copy() for k in keep}
        p = self.body.parent[i]
        self.local[:, i] = new if p < 0 else np.swapaxes(turns[:, p], 1, 2) @ new
        for k in keep:
            self.turn(k, old[k])

    def add(self, bone, turn, keep=()):
        """Turns a bone further, in the space of the world."""
        self.turn(bone, turn @ self.world()[0][:, self.body.id[bone]], keep)

    def limb(self, upper, lower, end, goal, hint, end_turn=None):
        """Two bones reach for a place; the joint between them points to the hint."""
        b = self.body
        u, l, e = b.id[upper], b.id[lower], b.id[end]
        turns, places = self.world()
        first, second = np.linalg.norm(b.t[l]), np.linalg.norm(b.t[e])
        foot = turns[:, e] if end_turn is None else end_turn
        root = places[:, u]
        way = goal - root
        far = np.linalg.norm(way, axis=1)
        reach = np.clip(far, abs(first - second) + 0.02, (first + second) * 0.998)
        way = unit(way)
        hint = np.broadcast_to(hint, way.shape)
        bend = unit(hint - way * (hint * way).sum(1, keepdims=True))
        near = (first ** 2 - second ** 2 + reach ** 2) / (2 * reach)
        middle = root + way * near[:, None] + bend * np.sqrt(np.maximum(first ** 2 - near ** 2, 0))[:, None]
        stop = root + way * reach[:, None]
        axis = unit(b.t[l])
        self.turn(upper, between(apply(turns[:, u], axis), middle - root) @ turns[:, u])
        turns, _ = self.world()
        axis = unit(b.t[e])
        self.turn(lower, between(apply(turns[:, l], axis), stop - middle) @ turns[:, l])
        self.turn(end, foot)
        return far - reach

    def mirrored(self):
        """Left becomes right."""
        b = self.body
        turns, _ = self.world()
        flip = np.diag([-1.0, 1.0, 1.0])
        new = self.copy()
        new.hips = self.hips * [-1.0, 1.0, 1.0]
        for i, name in enumerate(b.names):
            other = {"L": "R", "R": "L"}.get(name[0]) if name[1:2] == "_" else None
            j = b.id[other + name[1:]] if other else i
            change = turns[:, j] @ b.rest_turn[j].T
            new.turn(name, flip @ change @ flip @ b.rest_turn[i])
        return new


def write(path, body, moves, rate=30.0):
    """moves: name -> Pose. Bones that never move from their rest are left out."""
    blob, views, accessors, animations = bytearray(), [], [], []

    def add(values, kind, low_high=False, normal=False):
        while len(blob) % 4:
            blob.append(0)
        raw = np.asarray(values, kind)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": raw.nbytes})
        blob.extend(raw.tobytes())
        a = {"bufferView": len(views) - 1, "componentType": 5122 if normal else 5126, "count": len(raw),
             "type": "SCALAR" if raw.ndim == 1 else ("VEC3" if raw.shape[1] == 3 else "VEC4")}
        if normal:
            a["normalized"] = True
        if low_high:
            a["min"], a["max"] = [float(raw.min())], [float(raw.max())]
        accessors.append(a)
        return len(accessors) - 1

    clocks = {}
    for name, pose in moves.items():
        count = len(pose)
        speed = getattr(pose, "rate", rate)
        if (count, speed) not in clocks:
            clocks[count, speed] = add(np.arange(count) / speed, "<f4", True)
        clock = clocks[count, speed]
        samplers, channels = [], []
        for i, bone in enumerate(body.names):
            q = quaternion(pose.local[:, i])
            for k in range(count):
                if q[k] @ (q[k - 1] if k else body.r[i]) < 0:
                    q[k] *= -1
            if bone in getattr(pose, "skip", ()) or (bone != "Pelvis" and np.abs(q - body.r[i]).max() < 1e-3):
                continue
            samplers.append({"input": clock, "output": add(np.round(q * 32767), "<i2", normal=True),
                             "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": i, "path": "rotation"}})
            if bone == "Pelvis":
                samplers.append({"input": clock, "output": add(pose.hips, "<f4"), "interpolation": "LINEAR"})
                channels.append({"sampler": len(samplers) - 1, "target": {"node": i, "path": "translation"}})
        animations.append({"name": name, "samplers": samplers, "channels": channels})
    nodes = [{"name": n, "translation": body.t[i].tolist(), "rotation": body.r[i].tolist()}
             for i, n in enumerate(body.names)]
    roots = []
    for i, p in enumerate(body.parent):
        if p < 0:
            roots.append(i)
        else:
            nodes[p].setdefault("children", []).append(i)
    # A mesh nobody sees keeps the bones a skeleton.
    corner = add(np.zeros((3, 3)), "<f4")
    accessors[corner].update(min=[0.0] * 3, max=[0.0] * 3)
    while len(blob) % 4:
        blob.append(0)
    views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": 12})
    blob.extend(bytes(12))
    accessors.append({"bufferView": len(views) - 1, "componentType": 5121, "count": 3, "type": "VEC4"})
    weights = add(np.tile([1.0, 0.0, 0.0, 0.0], (3, 1)), "<f4")
    inverse = np.zeros((len(body.names), 4, 4))
    inverse[:, :3, :3] = np.swapaxes(body.rest_turn, 1, 2)
    inverse[:, :3, 3] = -apply(inverse[:, :3, :3], body.rest_place)
    inverse[:, 3, 3] = 1.0
    binds = add(np.swapaxes(inverse, 1, 2).reshape(-1, 4), "<f4")
    accessors[binds].update(type="MAT4", count=len(body.names))
    count = len(nodes)
    nodes.append({"name": "Nothing", "mesh": 0, "skin": 0})
    nodes.append({"name": "Rig", "children": roots + [count]})
    tree = {"asset": {"version": "2.0", "generator": "LAN Strike bake_moves.py"}, "scene": 0,
            "scenes": [{"nodes": [count + 1]}], "nodes": nodes, "animations": animations,
            "meshes": [{"primitives": [{"attributes": {"POSITION": corner, "JOINTS_0": weights - 1,
                                                       "WEIGHTS_0": weights}}]}],
            "skins": [{"joints": list(range(count)), "inverseBindMatrices": binds}],
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(tree, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += bytes(-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
