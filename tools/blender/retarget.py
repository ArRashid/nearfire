"""Puts moves of other skeletons on the soldiers' one. See bake_moves.py."""
import numpy as np
import motion as m

STYLE = {"Pelvis": "Hips", "Spine": "Hips", "Spine1": "Chest2", "Spine2": "Chest4", "Neck": "Neck", "Head": "Head"}
UNIVERSAL = {"Pelvis": "pelvis", "Spine": "spine_01", "Spine1": "spine_02", "Spine2": "spine_03",
             "Neck": "neck_01", "Head": "head"}
OLD_CAPTURE = {"Pelvis": "Hips", "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Neck", "Head": "Head"}
for ours, one, two in (("L", "Left", "l"), ("R", "Right", "r")):
    for bone, a, b, c in (("Clavicle", "Collar", "clavicle", "Shoulder"), ("UpperArm", "Shoulder", "upperarm", "Arm"),
                          ("Forearm", "Elbow", "lowerarm", "ForeArm"), ("Hand", "Wrist", "hand", "Hand"),
                          ("Thigh", "Hip", "thigh", "UpLeg"), ("Calf", "Knee", "calf", "Leg"),
                          ("Foot", "Ankle", "foot", "Foot"), ("Toe0", "Toe", "ball", "ToeBase")):
        STYLE[f"{ours}_{bone}"] = one + a
        UNIVERSAL[f"{ours}_{bone}"] = f"{b}_{two}"
        OLD_CAPTURE[f"{ours}_{bone}"] = one + c
NEXT = {"UpperArm": "Forearm", "Forearm": "Hand", "Thigh": "Calf", "Calf": "Foot", "Foot": "Toe0"}


class Source:
    """A move of any skeleton: names, rest pose, and rotations and places in the world."""

    def __init__(self, names, rest_turn, rest_place, turns, places, rate):
        self.id = {n: i for i, n in enumerate(names)}
        self.rest_turn, self.rest_place = rest_turn, rest_place
        self.turns, self.places, self.rate = turns, places, rate

    def cut(self, start, stop):
        return Source(self.id, self.rest_turn, self.rest_place, self.turns[start:stop], self.places[start:stop], self.rate)


def from_bvh(path, scale=0.01):
    names, rest, turns, places, rate = m.bvh(path, scale)
    return Source(names, np.tile(np.eye(3), (len(names), 1, 1)), rest, turns, places, rate)


def from_gltf(path, move, rest_path=None):
    g = m.Gltf(path)
    turns, places = g.play(move)
    rest_turn, rest_place = (m.Gltf(rest_path) if rest_path else g).rest()
    return Source(g.names, rest_turn, rest_place, turns, places, 30.0)


def onto(body, source, names):
    """The change from the rest pose is copied; limbs are lined up first, as rest poses differ."""
    names = {k: v for k, v in names.items() if v in source.id}
    line = {}
    for ours in names:
        side, _, part = ours.partition("_")
        line[ours] = np.eye(3)
        tip = f"{side}_{NEXT[part]}" if part in NEXT else None
        if tip in names:
            a = body.rest_place[body.id[tip]] - body.rest_place[body.id[ours]]
            b = source.rest_place[source.id[names[tip]]] - source.rest_place[source.id[names[ours]]]
            line[ours] = m.between(a, b)
        elif part in ("Hand", "Toe0"):
            line[ours] = line[f"{side}_{'Forearm' if part == 'Hand' else 'Foot'}"]
    count = len(source.turns)
    size = body.rest_place[body.id["Pelvis"], 1] / _hip_height(source, names)
    pose = body.rest(count)
    hips = source.id[names["Pelvis"]]
    pose.hips = (source.places[:, hips] - source.rest_place[hips]) * size + body.rest_place[body.id["Pelvis"]]
    if source.rest_place[hips][1] < 0.1:  # Captures rest with the hips in the origin.
        pose.hips = source.places[:, hips] * size
    turns = np.zeros(pose.local.shape)
    for i, ours in enumerate(body.names):
        p = body.parent[i]
        above = turns[:, p] if p >= 0 else np.eye(3)
        if ours in names:
            j = source.id[names[ours]]
            turns[:, i] = source.turns[:, j] @ source.rest_turn[j].T @ line[ours] @ body.rest_turn[i]
        else:
            turns[:, i] = above @ pose.local[:, i]
        pose.local[:, i] = np.swapaxes(above, -1, -2) @ turns[:, i] if p >= 0 else turns[:, i]
    return pose


def _hip_height(source, names):
    """From the hip to the ground, in the rest pose."""
    legs = [source.rest_place[source.id[names[b]], 1] for b in ("L_Thigh", "L_Foot")]
    ours = 0.895 / (0.895 - 0.102)
    return (legs[0] - legs[1]) * ours
