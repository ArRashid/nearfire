extends RefCounted
## Keeps the feet of a soldier on the ground: where they stand they stay, also while the body
## turns, stops or goes over uneven ground. Runs after the animation, before the hands.

## Metres and radians a standing foot may be away from its place in the move.
const SLACK: float = 0.15
const SLACK_GOING: float = 0.24
const SLACK_TURN: float = 0.55
const STEP_TIME: float = 0.26
## Metres the ground may be higher or lower under a foot.
const HIGHEST: float = 0.38
## Below this nothing is corrected.
const TOO_SMALL: float = 0.004
## Lowest place of the ball of a foot.
const SOLE: float = 0.002
## Height of a foot halfway through its step, at least.
const CLEAR: float = 0.06


class Foot:
	var thigh: int
	var calf: int
	var foot: int
	var toe: int
	var length: Vector2
	## Where the ball of the foot stands in the world.
	var spot: Vector3
	var yaw: float
	var locked: bool = false
	## Let go because it was too far away; stands again with the next step.
	var lost: bool = false
	## From the move to where the foot is shown.
	var shift: Vector3 = Vector3.ZERO
	var twist: float = 0.0
	## 0 to 1 while it goes to a new place.
	var stepping: float = 1.0
	var from: Vector3 = Vector3.ZERO
	var from_twist: float = 0.0
	## Height of the ground under it, seen from the soldier, and which way it faces.
	var ground: float = 0.0
	var normal: Vector3 = Vector3.UP

var feet: Array[Foot] = []
## Metres the hips are lower: uneven ground, landing.
var sink: float = 0.0

var _pelvis: int
var _spine: int
var _missing: float = 0.0
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(skeleton: Skeleton3D) -> void:
	_pelvis = skeleton.find_bone("Pelvis")
	_spine = skeleton.find_bone("Spine")
	_ray.collision_mask = 1
	for side: String in ["L", "R"]:
		var foot: Foot = Foot.new()
		foot.thigh = skeleton.find_bone(side + "_Thigh")
		foot.calf = skeleton.find_bone(side + "_Calf")
		foot.foot = skeleton.find_bone(side + "_Foot")
		foot.toe = skeleton.find_bone(side + "_Toe0")
		foot.length = Vector2(skeleton.get_bone_rest(foot.calf).origin.length(),
				skeleton.get_bone_rest(foot.foot).origin.length())
		feet.append(foot)


func let_go() -> void:
	for foot: Foot in feet:
		foot.locked = false
		foot.shift = Vector3.ZERO
		foot.twist = 0.0
		foot.stepping = 1.0


## Lean turns the whole body around the place it stands on; dip lowers the hips.
## Hold is how much the feet are kept, 0 in the air or lying. Swing is how far a foot is on its
## way through the air, 0 while it stands. Look is false far away.
func place(skeleton: Skeleton3D, delta: float, lean: Basis, dip: float, hold: float, going: float,
		swing_left: float, swing_right: float, look: bool) -> void:
	var to_world: Transform3D = skeleton.global_transform
	var spine: Transform3D = skeleton.get_bone_global_pose(_spine)
	var lowest: float = 0.0
	if hold > 0.5 and look:
		lowest = clampf(minf(feet[0].ground, feet[1].ground), -HIGHEST, 0.0)
	sink = lerpf(sink, lowest - _missing, 1.0 - exp(-12.0 * delta))
	var hips: Transform3D = skeleton.get_bone_pose(_pelvis)
	var moved: Transform3D = Transform3D(lean, Vector3.UP * (sink * hold - dip))
	var changed: bool = absf(moved.origin.y) > 0.002 or not lean.is_equal_approx(Basis.IDENTITY)
	if changed:
		hips = moved * hips
		skeleton.set_bone_pose_position(_pelvis, hips.origin)
		skeleton.set_bone_pose_rotation(_pelvis, hips.basis.get_rotation_quaternion())
	_missing = move_toward(_missing, 0.0, delta * 0.25)
	if hold < 0.05:
		let_go()
		return
	for i: int in 2:
		_place_foot(skeleton, feet[i], feet[1 - i], delta, to_world, spine, moved, changed, hold, going,
				swing_left if i == 0 else swing_right, look)


func _place_foot(skeleton: Skeleton3D, foot: Foot, other: Foot, delta: float, to_world: Transform3D,
		spine: Transform3D, moved: Transform3D, changed: bool, hold: float, going: float, swing: float,
		look: bool) -> void:
	var thigh: Transform3D = spine * skeleton.get_bone_pose(foot.thigh)
	var calf: Transform3D = thigh * skeleton.get_bone_pose(foot.calf)
	var end: Transform3D = calf * skeleton.get_bone_pose(foot.foot)
	var to_ball: Vector3 = skeleton.get_bone_pose_position(foot.toe)
	var ball: Vector3 = end * to_ball
	var wanted: Vector3 = to_world * ball
	var heading: Vector3 = to_world.basis * end.basis.y
	var hop: float = _hold_on(foot, other, delta, wanted, atan2(heading.x, heading.z), swing <= 0.0, going)
	if look:
		_feel(skeleton, foot, wanted + foot.shift, to_world.origin.y, delta)
	else:
		foot.ground = 0.0
		foot.normal = Vector3.UP
	# Mixed moves can put a foot below the ground, or drag it along.
	var least: float = SOLE + (sin(swing * PI) * CLEAR if swing > 0.0 else 0.0)
	var up: float = (foot.ground + hop + maxf(least - ball.y, 0.0)) * hold
	var shift: Vector3 = Vector3(foot.shift.x, up, foot.shift.z)
	if not changed and shift.length_squared() < TOO_SMALL * TOO_SMALL and absf(foot.twist) < 0.02 \
			and foot.normal.y > 0.999:
		return
	# The sole follows the ground while it is on it.
	var near: float = clampf(1.0 - (ball.y - 0.01) / 0.1, 0.0, 1.0)
	var turn: Basis = Basis(Vector3.UP, foot.twist)
	if foot.normal.y < 0.999:
		turn = Basis(Quaternion(Vector3.UP, foot.normal).slerp(Quaternion.IDENTITY, 1.0 - near * hold)) * turn
	var back: Basis = to_world.basis.transposed()
	var new_end: Basis = back * turn * to_world.basis * end.basis
	var ankle: Vector3 = ball + back * shift - new_end * to_ball
	_reach(skeleton, foot, moved * spine, moved * thigh, moved * calf, ankle, new_end, end.basis.y)


## Works out the shift of a foot in the world. Returns how high it is lifted for a step.
func _hold_on(foot: Foot, other: Foot, delta: float, wanted: Vector3, yaw: float, stands: bool, going: float) -> float:
	if not stands:
		foot.locked = false
		foot.lost = false
		foot.stepping = 1.0
		var fade: float = exp(-11.0 * delta)
		foot.shift *= fade
		foot.twist *= fade
		return 0.0
	if foot.lost and going > 0.35:
		foot.shift *= exp(-14.0 * delta)
		foot.twist *= exp(-14.0 * delta)
		return 0.0
	foot.lost = false
	if not foot.locked:
		foot.locked = true
		foot.spot = wanted + foot.shift
		foot.yaw = yaw + foot.twist
	if foot.stepping < 1.0:
		foot.stepping = minf(foot.stepping + delta / STEP_TIME, 1.0)
		var way: float = 1.0 - smoothstep(0.0, 1.0, foot.stepping)
		foot.shift = foot.from * way
		foot.twist = foot.from_twist * way
		foot.spot = wanted + foot.shift
		foot.yaw = yaw + foot.twist
		return sin(foot.stepping * PI) * minf(0.03 + foot.from.length() * 0.22 + absf(foot.from_twist) * 0.04, 0.11)
	foot.shift = foot.spot - wanted
	foot.shift.y = 0.0
	foot.twist = angle_difference(yaw, foot.yaw)
	var far: float = foot.shift.length()
	if far > 1.0: # Somebody was put somewhere else.
		foot.locked = false
		foot.shift = Vector3.ZERO
		foot.twist = 0.0
	elif going > 0.35:
		if far > SLACK_GOING or absf(foot.twist) > SLACK_TURN * 1.4:
			foot.lost = true
			foot.locked = false
	elif (far > SLACK or absf(foot.twist) > SLACK_TURN) and other.stepping >= 1.0:
		foot.stepping = 0.0
		foot.from = foot.shift
		foot.from_twist = foot.twist
	return 0.0


## The ground under a foot.
func _feel(skeleton: Skeleton3D, foot: Foot, at: Vector3, base: float, delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = skeleton.get_world_3d().direct_space_state
	_ray.from = Vector3(at.x, base + 0.55, at.z)
	_ray.to = Vector3(at.x, base - 0.6, at.z)
	var hit: Dictionary = space.intersect_ray(_ray)
	var height: float = 0.0
	var normal: Vector3 = Vector3.UP
	if not hit.is_empty() and absf(hit.position.y - base) < HIGHEST and hit.normal.y > 0.6:
		height = hit.position.y - base
		normal = hit.normal
	var ease: float = 1.0 - exp(-20.0 * delta)
	foot.ground = lerpf(foot.ground, height, ease)
	foot.normal = foot.normal.lerp(normal, ease).normalized()


func _reach(skeleton: Skeleton3D, foot: Foot, spine: Transform3D, thigh: Transform3D, calf: Transform3D,
		goal: Vector3, end: Basis, ahead: Vector3) -> void:
	var root: Vector3 = thigh.origin
	var way: Vector3 = goal - root
	var far: float = way.length()
	var longest: float = (foot.length.x + foot.length.y) * 0.998
	if far > longest:
		_missing = minf(_missing + (far - longest) * 0.5, 0.14)
		far = longest
	far = maxf(far, absf(foot.length.x - foot.length.y) + 0.03)
	way = way.normalized()
	var bend: Vector3 = calf.origin - root + ahead * 0.06
	bend = (bend - way * bend.dot(way)).normalized()
	var near: float = (foot.length.x * foot.length.x - foot.length.y * foot.length.y + far * far) / (2.0 * far)
	var knee: Vector3 = root + way * near + bend * sqrt(maxf(foot.length.x * foot.length.x - near * near, 0.0))
	var first: Basis = Basis(Quaternion(thigh.basis.x.normalized(), root.direction_to(knee))) * thigh.basis
	var second: Basis = first * thigh.basis.transposed() * calf.basis
	second = Basis(Quaternion(second.x.normalized(), knee.direction_to(root + way * far))) * second
	skeleton.set_bone_pose_rotation(foot.thigh, (spine.basis.transposed() * first).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(foot.calf, (first.transposed() * second).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(foot.foot, (second.transposed() * end).get_rotation_quaternion())
