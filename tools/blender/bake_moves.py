"""Makes assets/soldiers/moves.glb: every move of the soldiers, on their skeleton.

Usage:
  blender -b --python tools/blender/bake_moves.py -- <sources folder> <male_01.glb> <moves.glb>

The sources folder holds (licences in assets/CREDITS.md):
  rocketbox/  m_*.max.fbx of Microsoft Rocketbox: running, limping, gestures
  100style/   Swat_*.bvh of 100STYLE: a person with a rifle, in all directions
  m2m/        *.glb of Mesh2Motion: kneeling, dying
  library.glb the Universal Animation Library: falling, driving

Walking and running moves are one step left and one right in exactly one second, starting when
the left foot touches the ground, so that the game can mix them. A foot on the ground goes back
at one steady speed: STRIDES tells how many metres a second of the move is worth. The table
that is printed at the end belongs into player/soldier_moves.gd.
"""
import math
import os
import sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import motion as m
import retarget

FOLDER, TARGET, RESULT = sys.argv[-3:]
FRAMES = 30
UP = np.array([0.0, 1.0, 0.0])
SIDE = np.array([1.0, 0.0, 0.0])
AHEAD = np.array([0.0, 0.0, 1.0])
ARMS = [f"{side}_{part}" for side in "LR" for part in ["UpperArm", "Forearm", "Hand"]
        + [f"Finger{f}{j}" for f in range(5) for j in ("", "1", "2")]]
## Height of the ball of the foot on the ground, as in the rest pose of the soldiers.
BALL = 0.004
strides = {}


def box(name):
    """A move of Rocketbox, which has the skeleton of the soldiers."""
    cache = os.environ.get("MOVES_CACHE", "")
    if cache and os.path.exists(f"{cache}/{name}.npz"):
        data = np.load(f"{cache}/{name}.npz")
        names, turns, places = list(data["names"]), data["turns"], data["places"]
    else:
        import bpy
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.fbx(filepath=f"{FOLDER}/rocketbox/{name}.max.fbx")
        arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        first, end = [int(x) for x in arm.animation_data.action.frame_range]
        end = min(end, first + 150)
        turn = np.array([[1.0, 0, 0], [0, 0, 1], [0, -1, 0]])  # Blender has z up.
        names = [b.name.replace("Bip01 ", "").replace(" ", "_") for b in arm.pose.bones]
        turns, places = [], []
        for frame in range(first, end + 1):
            bpy.context.scene.frame_set(frame)
            world = [np.array(arm.matrix_world @ b.matrix) for b in arm.pose.bones]
            turns.append([turn @ (w[:3, :3] / np.linalg.norm(w[:3, :3], axis=0)) for w in world])
            places.append([turn @ w[:3, 3] for w in world])
        turns, places = np.array(turns), np.array(places)
        if cache:
            np.savez(f"{cache}/{name}.npz", names=names, turns=turns, places=places)
    pose = body.rest(len(turns))
    world = np.zeros(pose.local.shape)
    for i, bone in enumerate(body.names):
        p = body.parent[i]
        above = world[:, p] if p >= 0 else np.tile(np.eye(3), (len(turns), 1, 1))
        world[:, i] = turns[:, names.index(bone)] if bone in names else above @ pose.local[:, i]
        pose.local[:, i] = np.swapaxes(above, 1, 2) @ world[:, i]
    pose.hips = places[:, names.index("Pelvis")] * (0.895 / 0.93)
    return pose


def style(name, start, stop):
    source = retarget.from_bvh(f"{FOLDER}/100style/{name}.bvh").cut(start, stop + 1)
    gun = (source.places[:, source.id["LeftWrist"]] - source.places[:, source.id["RightWrist"]]).mean(0)
    # The front hand holds the weapon a little to the left of the line of fire.
    return turned(retarget.onto(body, source, retarget.STYLE), math.radians(18.0) - math.atan2(gun[0], gun[2]))


def universal(path, move=None):
    names = m.Gltf(path).moves()
    pick = move or names[0]
    source = retarget.from_gltf(path, pick)
    table = retarget.UNIVERSAL
    if "DEF-hips" in source.id:
        table = {"Pelvis": "DEF-hips", "Spine": "DEF-spine.001", "Spine1": "DEF-spine.002",
                 "Spine2": "DEF-spine.003", "Neck": "DEF-neck", "Head": "DEF-head"}
        for side in "LR":
            for ours, theirs in {"Clavicle": "shoulder", "UpperArm": "upper_arm", "Forearm": "forearm",
                                 "Hand": "hand", "Thigh": "thigh", "Calf": "shin", "Foot": "foot", "Toe0": "toe"}.items():
                table[f"{side}_{ours}"] = f"DEF-{theirs}.{side}"
    return retarget.onto(body, source, table)


# --- Changes to a pose ---------------------------------------------------------------

def turned(pose, yaw):
    pose = pose.copy()
    turn = m.about(UP, yaw)
    pose.local[:, 0] = turn @ pose.local[:, 0]
    pose.hips = m.apply(turn, pose.hips)
    return pose


def closed(pose, frames=FRAMES, split=None):
    """One cycle on the spot: the end fits the beginning. Split is the frame of the right foot's
    step, which goes to the middle. The last frame repeats the first."""
    n = len(pose) - 1
    share = np.arange(n + 1) / n
    out = pose.copy()
    for i in range(len(body.names)):
        gap = m.vector(pose.local[0, i] @ pose.local[-1, i].T)
        out.local[:, i] = m.from_vector(gap[None] * (share - 0.5)[:, None]) @ pose.local[:, i]
    drift = pose.hips[-1] - pose.hips[0]
    out.hips = pose.hips - drift * share[:, None]
    out.hips[:, [0, 2]] -= out.hips[:-1, [0, 2]].mean(0)
    phase = np.arange(frames + 1) / frames
    split = 0.5 * n if split is None else split
    places = np.interp(phase, [0.0, 0.5, 1.0], [0.0, split, n])
    return m.Pose(body, m.at(out.hips, places, False), m.turns_at(out.local, places, False))


def ball(pose, side):
    turns, places = pose.world()
    return places[:, body.id[side + "_Toe0"]], turns[:, body.id[side + "_Foot"]]


def upright(pose):
    """The capture looks at the sights with a bowed head; soldiers look where they go."""
    pose = pose.copy()
    turns, _ = pose.world()
    for bone, back in (("Spine2", 0.07), ("Neck", 0.24)):
        pose.turn(bone, m.about(SIDE, -back) @ turns[:, body.id[bone]])
    i = body.id["Head"]
    moves = m.vector(turns[:, i] @ m.mean(turns[:, i]).T) * 0.6
    pose.turn("Head", m.from_vector(moves) @ m.about(AHEAD, 0.06) @ m.about(SIDE, 0.07) @ body.rest_turn[i])
    return pose


def planted(pose, toward, speed, period, duty, *, height=None, spread=0.0, ahead=0.0, lift=1.0, knees=0.0,
            name="", clearance=0.06):
    """Moves the feet so that they stand still on the ground at this speed.

    toward: direction in radians, 0 ahead, positive to the left. duty: share of the cycle on the ground.
    height: of the pelvis; spread: metres the feet are further apart; ahead: metres further in front."""
    pose = pose.copy()
    n = len(pose) - 1
    stride = speed * period
    strides[name] = (toward, stride, duty)
    way = np.array([math.sin(toward), 0.0, math.cos(toward)])
    phase = np.arange(n + 1) / n
    turns, places = pose.world()
    pelvis = places[:, body.id["Pelvis"]].copy()
    knees_out = {s: turns[:, body.id[s + "_Calf"]] for s in "LR"}
    goals = {}
    for side, begin in (("L", 0.0), ("R", 0.5)):
        toe, foot = places[:, body.id[side + "_Toe0"]].copy(), turns[:, body.id[side + "_Foot"]]
        at_ground = (phase - begin) % 1.0
        stands = at_ground <= duty + 1e-6
        middle = np.abs(at_ground - duty * 0.45) < duty * 0.2
        # Shoes of the source are flat when ours are.
        change = foot @ body.rest_turn[body.id[side + "_Foot"]].T
        flat = m.mean(change[middle])
        level = m.between(m.apply(flat, UP), UP)
        foot = level @ foot
        toe[:, 1] = BALL + np.maximum(toe[:, 1] - np.percentile(toe[:, 1], 10), 0.0) * lift
        flat_yaw = m.about(UP, m.yaw_of(level @ flat))
        toe[stands, 1] = BALL
        # Where the foot should be while it stands, and how far off it is.
        centre = toe[stands].mean(0) * [1, 0, 1] + way * ahead + SIDE * (spread if side == "L" else -spread)
        line = centre + way * (stride * (duty / 2.0 - at_ground))[:, None]
        gap = (line - toe) * [1.0, 0.0, 1.0]
        first = (line - toe)[np.argmin(np.where(stands, at_ground, 9.0))] * [1, 0, 1]
        order = np.argsort(at_ground[:-1])
        lifted = order[np.searchsorted(at_ground[order], duty + 1e-6) - 1]
        last = gap[lifted]
        swing = np.clip((at_ground - at_ground[lifted]) / (1.0 - at_ground[lifted]), 0.0, 1.0)
        ease = (swing * swing * (3.0 - 2.0 * swing))[:, None]
        shift = np.where(stands[:, None], gap, last * (1.0 - ease) + first * ease)
        toe = toe + shift
        clear = np.sin(np.clip((at_ground - duty) / (1.0 - duty), 0.0, 1.0) * math.pi) ** 0.45
        toe[:, 1] = np.maximum(toe[:, 1], BALL + clearance * clear)
        # Toes leave the ground a little later than the capture shows after stretching it.
        soft = m.smooth(toe[:-1], 0.6)
        free = (at_ground[:-1] > duty + 1.5 / n) & (at_ground[:-1] < 1.0 - 1.5 / n)
        toe[:-1][free] = soft[free]
        toe[-1] = toe[0]
        # While it stands the foot only tips over its ball, and never below the ground.
        tip = m.vector(m.about(UP, -m.yaw_of(level @ change)) @ level @ change)
        pitch = tip[:, 0]
        early = np.clip(at_ground / (duty * 0.25), 0.0, 1.0)
        limit = np.where(stands, np.where(at_ground < duty * 0.5, -0.30 * (1.0 - early), 0.0), -9.0)
        pitch = np.maximum(pitch, limit)
        tip[:, 0] = pitch
        tip[stands, 2] = 0.0
        yaw = m.yaw_of(level @ change)
        steady = m.yaw_of(flat_yaw[None])[0]
        yaw = steady + np.where(stands, 0.15, 0.8) * np.angle(np.exp(1j * (yaw - steady)))
        turn = m.about(UP, yaw) @ m.from_vector(tip)
        foot = turn @ body.rest_turn[body.id[side + "_Foot"]]
        foot[-1] = foot[0]
        goals[side] = (toe, foot, turn, stands, yaw)
    if height is not None:
        pelvis[:, 1] += height - pelvis[:-1, 1].mean()
    long = 0.988 * sum(np.linalg.norm(body.t[body.id[f"L_{b}"]]) for b in ("Calf", "Foot"))
    pose.hips = pelvis
    for _ in range(3):  # Hips come down as far as the legs need.
        turns, places = pose.world()
        need = np.zeros(n + 1)
        for side, (toe, foot, *_rest) in goals.items():
            ankle = toe - m.apply(foot, body.t[body.id[side + "_Toe0"]])
            hip = places[:, body.id[side + "_Thigh"]]
            flat_way = np.linalg.norm((ankle - hip)[:, [0, 2]], axis=1)
            top = ankle[:, 1] + np.sqrt(np.maximum(long ** 2 - flat_way ** 2, 0.01))
            need = np.maximum(need, hip[:, 1] - top)
        need[:-1] = np.maximum(m.smooth(need[:-1], 1.5), 0.0)
        need[-1] = need[0]
        pose.hips[:, 1] -= need
    for side, (toe, foot, turn, stands, yaw) in goals.items():
        calf = knees_out[side]
        old_bend = turns[:, body.id[side + "_Thigh"]] @ np.array([0.0, 1.0, 0.0])  # y of the thigh is its front.
        out = SIDE * (knees if side == "L" else -knees)
        ankle = toe - m.apply(foot, body.t[body.id[side + "_Toe0"]])
        pose.limb(side + "_Thigh", side + "_Calf", side + "_Foot", ankle, old_bend + out, foot)
        # The toes stay on the ground when the heel goes up.
        tip = np.maximum(m.vector(m.about(UP, -yaw) @ turn)[:, 0], 0.0) * np.where(stands, 1.0, 0.35)
        rest_toe = body.rest_turn[body.id[side + "_Toe0"]]
        pose.turn(side + "_Toe0", m.about(UP, yaw) @ m.about(SIDE, m.vector(m.about(UP, -yaw) @ turn)[:, 0] - tip) @ rest_toe)
    pose.skip = ARMS
    return pose


def torso(pose, like, *, share=1.0, lean=0.0, twist=0.0, hips=1.0, roll=1.0):
    """The upper body keeps its own movement (a share of it) around the posture of another move."""
    pose = pose.copy()
    turns, _ = pose.world()
    theirs, _ = like.world()
    # Hips turn less when the hands hold something heavy.
    pelvis = turns[:, body.id["Pelvis"]]
    centre = m.mean(pelvis[:-1])
    pose.turn("Pelvis", m.from_vector(m.vector(pelvis @ centre.T) * [1.0, hips, roll]) @ centre)
    for bone in ("Spine1", "Spine2", "Neck", "Head"):
        i = body.id[bone]
        own, wanted = m.mean(turns[:-1, i]), m.mean(theirs[:-1, i])
        moves = m.vector(turns[:, i] @ own.T) * share
        if bone == "Head":
            moves *= 0.5
        part = {"Spine1": 0.6, "Spine2": 1.0, "Neck": 1.0, "Head": 0.0}[bone]
        pose.turn(bone, m.from_vector(moves) @ m.about(UP, twist * part) @ m.about(SIDE, lean * part) @ wanted)
    for side in "LR":  # Shoulders of somebody who holds a weapon.
        i = body.id[side + "_Clavicle"]
        pose.local[:, i] = m.mean(like.local[:-1, i])
    return pose


def grounded(pose, thick=0.09):
    """A body never sinks into the ground."""
    pose = pose.copy()
    _, places = pose.world()
    size = {"Pelvis": 0.115, "Spine2": 0.13, "Neck": 0.09, "Head": 0.10, "Calf": 0.055, "Foot": 0.05,
            "Toe0": 0.02, "Forearm": 0.045, "Hand": 0.03, "Spine1": 0.12}
    low = np.full(len(pose), 9.0)
    for name, i in body.id.items():
        part = name.split("_")[-1]
        if part in size:
            low = np.minimum(low, places[:, i, 1] - size[part])
    up = np.maximum(-low, 0.0)
    k = np.exp(-0.5 * (np.arange(-6, 7) / 2.0) ** 2)
    pose.hips[:, 1] += np.maximum(up, np.convolve(np.pad(up, 6, "edge"), k / k.sum(), "valid"))
    return pose


# --- The moves -----------------------------------------------------------------------

def make_idle():
    pose = style("Swat_ID", 700, 955)
    pose = m.Pose(body, pose.hips[::2], pose.local[::2])
    n, fade = 113, 15
    share = np.clip((np.arange(n) - (n - fade)) / fade, 0.0, 1.0)
    # The last half second goes over into the time before the start.
    out = m.Pose(body, pose.hips[fade:fade + n], pose.local[fade:fade + n])
    before = m.Pose(body, pose.hips[:fade], pose.local[:fade])
    for k in range(n - fade, n):
        j = k - (n - fade)
        s = (j + 1) / fade
        out.local[k] = m.mix(out.local[k], before.local[j], np.full(len(body.names), s))
        out.hips[k] = out.hips[k] * (1 - s) + before.hips[j] * s
    out = m.Pose(body, np.concatenate([out.hips, out.hips[:1]]), np.concatenate([out.local, out.local[:1]]))
    out.hips[:, [0, 2]] -= out.hips[:, [0, 2]].mean(0)
    return out


def straight(pose, share=0.8, lean=0.15):
    """Takes away most of a steady lean to the side: over the feet, from behind, a back is upright.
    The chest leans ahead, into the weapon."""
    pose = pose.copy()
    chain = ("Pelvis", "Spine1", "Spine2", "Neck")
    for bone, above in zip(chain, ("Spine1", "Spine2", "Neck", "Head")):
        turns, places = pose.world()
        way = (places[:, body.id[above]] - places[:, body.id[bone]]).mean(0)
        ahead = lean if bone.startswith("Spine") else 0.0
        pose.turn(bone, m.about(SIDE, ahead) @ m.about(AHEAD, share * math.atan2(way[0], way[1])) @ turns[:, body.id[bone]])
        for later in chain[chain.index(bone) + 1:] + ("Head",):  # The rest keeps its direction.
            pose.turn(later, turns[:, body.id[later]])
    return pose


def standing(pose, stance):
    """Feet nailed to the ground. Stance: for each side where the ball of the foot is, to the left
    and ahead of the hips, and how far it points to the left."""
    pose = pose.copy()
    turns, _ = pose.world()
    for side, (beside, ahead, yaw) in stance.items():
        change = np.tile(m.about(UP, yaw), (len(pose), 1, 1))
        foot = change @ body.rest_turn[body.id[side + "_Foot"]]
        toe = np.tile(np.array([beside, BALL, ahead]), (len(pose), 1))
        ankle = toe - m.apply(foot, body.t[body.id[side + "_Toe0"]])
        # Knees point where the feet point.
        hint = np.array([math.sin(yaw), 0.0, math.cos(yaw)])
        pose.limb(side + "_Thigh", side + "_Calf", side + "_Foot", ankle, hint, foot)
        pose.turn(side + "_Toe0", change @ body.rest_turn[body.id[side + "_Toe0"]])
    pose.skip = ARMS
    return pose


def make_kneel(idle):
    """The right knee on the ground, the upper body as in the idle move."""
    down = turned(universal(f"{FOLDER}/m2m/kneel.glb"), math.radians(-28.0))
    pose = idle.copy()
    turns, places = down.world()
    pose.hips = np.tile(places[-1, body.id["Pelvis"]], (len(idle), 1)) + (idle.hips - idle.hips.mean(0)) * [0.4, 0.3, 0.4]
    pose.hips[:, [0, 2]] -= pose.hips[:, [0, 2]].mean(0)
    offset = pose.hips.mean(0) - places[-1, body.id["Pelvis"]]
    old, _ = idle.world()
    pose.turn("Pelvis", np.tile(turns[-1, body.id["Pelvis"]], (len(idle), 1, 1)))
    pose.turn("Spine", np.tile(turns[-1, body.id["Spine"]], (len(idle), 1, 1)))
    for bone in ("Spine1", "Spine2", "Neck", "Head"):
        pose.turn(bone, m.about(SIDE, {"Spine1": 0.12, "Spine2": 0.10}.get(bone, 0.0)) @ old[:, body.id[bone]])
    for side in "LR":
        for bone in ("Thigh", "Calf", "Foot", "Toe0"):
            pose.turn(f"{side}_{bone}", np.tile(turns[-1, body.id[f"{side}_{bone}"]], (len(idle), 1, 1)))
    for side in "LR":
        i = body.id[side + "_Foot"]
        ankle = np.tile(places[-1, i] + offset, (len(idle), 1))
        pose.limb(side + "_Thigh", side + "_Calf", side + "_Foot", ankle,
                  turns[-1, body.id[side + "_Thigh"]] @ np.array([0.0, 1.0, 0.0]), np.tile(turns[-1, i], (len(idle), 1, 1)))
    pose.skip = ARMS
    return pose


def make_prone(speed=0.0, period=1.0, toward=0.0, name=""):
    """Lying behind the weapon; crawling draws up one knee after the other."""
    n = FRAMES if speed else 60
    phase = np.arange(n + 1) / n
    pose = body.rest(n + 1)
    wave = np.sin(phase * math.tau) if speed else np.zeros(n + 1)
    late = np.sin(phase * math.tau - 0.6) if speed else np.zeros(n + 1)
    breath = np.sin(phase * math.tau) * 0.012 * (0.0 if speed else 1.0)
    pose.hips = np.column_stack([-0.02 * wave, 0.135 + 0.018 * np.cos(2 * phase * math.tau) * (speed > 0),
                                 0.02 * np.cos(2 * phase * math.tau) * (speed > 0)])
    # From standing to lying on the belly, head ahead; positive turns about x look down.
    rest = body.rest_turn

    def lay(bone, pitch, yaw=0.0, roll=0.0):
        pose.turn(bone, m.about(UP, yaw + np.zeros(n + 1)) @ m.about(SIDE, pitch + np.zeros(n + 1))
                  @ m.about(UP, roll + np.zeros(n + 1)) @ rest[body.id[bone]])
    flat = math.pi / 2
    lay("Pelvis", flat - 0.03, 0.10 * wave, 0.16 * wave)
    lay("Spine", flat - 0.05, 0.10 * wave, 0.16 * wave)
    lay("Spine1", flat - 0.24 - breath, -0.02 * wave, 0.04 * late)
    lay("Spine2", flat - 0.42 - breath, -0.10 * late, -0.10 * late)
    lay("Neck", flat - 0.72, -0.05 * late)
    lay("Head", 0.02, 0.0)
    duty = 0.55
    if speed:
        strides[name] = (toward, speed * period, duty)
    way = np.array([math.sin(toward), 0.0, math.cos(toward)])
    for side, begin, sign in (("L", 0.0, 1.0), ("R", 0.5, -1.0)):
        ankle = np.zeros((n + 1, 3)) + [sign * 0.22, 0.075, -0.82]
        if speed:
            at_ground = (phase - begin) % 1.0
            reach = speed * period * duty
            swing = np.clip((at_ground - duty) / (1.0 - duty), 0.0, 1.0)
            ease = swing * swing * (3.0 - 2.0 * swing)
            along = np.where(at_ground <= duty, 0.5 - at_ground / duty, ease - 0.5) * reach
            centre = np.array([sign * 0.20, 0.075, -0.80 + reach / 2.0 * abs(math.cos(toward))])
            ankle = centre + way * along[:, None] + UP * (np.sin(swing * math.pi) * 0.03)[:, None]
        foot = m.about(UP, sign * 0.55) @ m.about(SIDE, math.pi - 0.35 - 0.25) @ rest[body.id[side + "_Foot"]]
        pose.limb(side + "_Thigh", side + "_Calf", side + "_Foot", ankle,
                  np.array([sign * 1.0, -0.6, 0.25]), np.tile(foot, (n + 1, 1, 1)))
        pose.turn(side + "_Toe0", np.tile(m.about(UP, sign * 0.55) @ m.about(SIDE, math.pi - 0.5)
                                          @ rest[body.id[side + "_Toe0"]], (n + 1, 1, 1)))
    pose.skip = ARMS
    return pose


def cut(pose, first, last, seconds):
    """Part of a move, played in this time."""
    places = np.linspace(first, last, int(round(seconds * 30)) + 1)
    return m.Pose(body, m.at(pose.hips, places, False), m.turns_at(pose.local, places, False))


def make_moves():
    out = {}
    idle = upright(straight(make_idle()))
    ready = upright(closed(style("Swat_FR", 624, 672), split=0.52 * 48))
    left = upright(closed(style("Swat_SR", 2564, 2609), split=0.56 * 45))
    right = upright(closed(style("Swat_SR", 2428, 2475), split=0.46 * 47))
    back = upright(closed(style("Swat_BR", 679, 717), split=0.47 * 38))
    turn = math.radians
    out["Idle"] = standing(idle, {"L": (0.15, 0.24, 0.10), "R": (-0.15, -0.02, -0.50)})
    out["WalkF"] = planted(ready, 0.0, 2.8, 0.70, 0.45, name="WalkF")
    out["WalkL"] = planted(left, turn(90), 2.5, 0.53, 0.43, name="WalkL")
    out["WalkR"] = planted(right, turn(-90), 2.5, 0.53, 0.43, name="WalkR")
    out["WalkB"] = planted(back, turn(180), 2.1, 0.62, 0.46, name="WalkB")

    run, sprint = box("m_run_neutral"), box("m_run_fast_01")
    run, sprint = begun(run), begun(sprint)
    tidy = torso(run, ready, share=0.6, lean=turn(4), twist=turn(3), hips=0.8)
    out["RunF"] = planted(tidy, 0.0, 4.7, 0.64, 0.33, name="RunF", ahead=-0.08)
    out["RunL"] = planted(tidy, turn(30), 4.1, 0.60, 0.34, name="RunL", ahead=-0.05)
    out["RunR"] = planted(tidy, turn(-30), 4.1, 0.60, 0.34, name="RunR", ahead=-0.05)
    out["RunB"] = planted(back, turn(180), 3.5, 0.52, 0.38, name="RunB", lift=1.2)
    fast = torso(sprint, ready, share=0.75, lean=turn(10), twist=turn(14), hips=0.9)
    out["Sprint"] = planted(fast, 0.0, 6.58, 0.56, 0.26, name="Sprint", ahead=-0.08)
    hurt = begun(box("m_run_injured"))
    out["Limp"] = planted(torso(hurt, ready, share=0.9, lean=turn(8)), 0.0, 4.7, 0.60, 0.34, name="Limp", ahead=-0.06)

    out["Kneel"] = make_kneel(idle)
    for name, source, way, speed, period in (("CrouchF", ready, 0, 2.35, 0.66), ("CrouchL", left, 90, 2.07, 0.54),
                                             ("CrouchR", right, -90, 2.07, 0.54), ("CrouchB", back, 180, 1.76, 0.60)):
        low = torso(source, source, lean=turn(12))
        out[name] = planted(low, turn(way), speed, period, 0.50, name=name, height=0.60, knees=0.10, lift=0.8, spread=0.02)
    out["Prone"] = make_prone()
    out["CrawlF"] = make_prone(1.17, 0.72, 0.0, "CrawlF")
    out["CrawlL"] = make_prone(1.03, 0.60, turn(90), "CrawlL")

    library = f"{FOLDER}/library.glb"
    out["Fall"] = universal(library, "Jump_Loop")
    out["Drive"] = universal(library, "Driving_Loop")
    out["Fall"].skip = ARMS
    for name, file in (("LookAround", "m_idle_look_around_01"), ("Cheer", "m_cheer_01"), ("Wave", "m_wave_01")):
        out[name] = box(file)
        out[name].hips[:, [0, 2]] -= out[name].hips[:, [0, 2]].mean(0)

    a, b, d = (universal(f"{FOLDER}/m2m/death-{x}.glb") for x in "abd")
    # Nobody flies away from a bullet: the hips go down from the start.
    b.hips[:, 1] = np.minimum(b.hips[:, 1], np.interp(np.arange(len(b)), [0, 8, 34], [0.90, 0.80, 0.12]))
    out["DeathKnees"] = grounded(cut(a, 54, 126, 1.7))
    out["DeathThrown"] = grounded(cut(b, 2, 58, 1.35))
    out["DeathSit"] = grounded(cut(d, 3, 62, 1.5))
    out["DeathSpin"] = grounded(cut(universal(f"{FOLDER}/m2m/death-spin-rm.glb"), 8, 100, 1.9))
    return out


def begun(pose):
    """A whole cycle of Rocketbox, from the step of the left foot on."""
    n = len(pose) - 1
    drift = (pose.hips[-1] - pose.hips[0]) / n
    pose = pose.copy()
    pose.hips = pose.hips - drift * [1, 0, 1] * np.arange(n + 1)[:, None]
    _, places = pose.world()
    speed = np.linalg.norm(drift[[0, 2]])
    steps = []
    for side in "LR":
        toe = places[:-1, body.id[side + "_Toe0"]]
        heel = places[:-1, body.id[side + "_Foot"], 1] - 0.102
        low = np.minimum(toe[:, 1], heel)
        low = low - low.min()
        back = np.roll(toe[:, 2], -1) - np.roll(toe[:, 2], 1)
        down = (low < 0.05) & (back < -0.8 * speed)
        first = [i for i in range(n) if down[i] and not down[i - 1]]
        steps.append(max(first, key=lambda i: sum(down[(i + k) % n] for k in range(6))))
        print(f"@ step {side} {steps[-1]} of {n}, on the ground {down.mean():.2f}")
    order = (np.arange(n + 1) + steps[0]) % n
    pose = m.Pose(body, pose.hips[order], pose.local[order])
    return closed(pose, split=(steps[1] - steps[0]) % n)


body = m.Body(TARGET)
if __name__ == "__main__":
    moves = make_moves()
    LOOPS = {n for n in moves if n in strides or n in ("Idle", "Kneel", "Prone", "Fall", "Drive")}
    m.write(RESULT, body, {n + ("-loop" if n in LOOPS else ""): p for n, p in moves.items()})
    for name, (toward, stride, duty) in strides.items():
        print(f"@ \t&\"{name}\": Vector3({round(math.degrees(toward))}.0, {stride:.3f}, {duty:.2f}),")
    print("@ size", os.path.getsize(RESULT))
