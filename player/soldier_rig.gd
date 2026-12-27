class_name SoldierRig
extends SkeletonModifier3D
## Puts both hands of a soldier on the weapon, after the animation has moved the body.
## The owner says where the weapon is; reloading and throwing move the hands from there.
## Bones: x points along the bone, and of a hand y points out of the palm.

const RELOAD_SHARE: Array[float] = [0.0, 0.18, 0.42, 0.66, 0.8, 1.0]
const THROW_TIME: float = 0.75
const GRAB_TIME: float = 0.55
## Radians every finger joint bends around a grip.
const CURL: Array[float] = [0.85, 0.95, 0.6]
## Wrist to the middle of the palm: along the fingers, and out of the palm.
const PALM: Vector2 = Vector2(0.085, 0.03)

## Where an outstretched left hand ends, seen from the weapon.
const GRAB_AT: Vector3 = Vector3(-0.16, 0.02, -0.5)

## Square of the metres up to which fingers are bent.
const FINGER_SIGHT: float = 120.0
## From the hip of a driver to the ankle; the skeleton looks along +z.
const PEDALS: Vector3 = Vector3(0.0, -0.24, 0.62)

## Moves the body first and returns the weapon in the space of the skeleton.
var place_weapon: Callable
## Where the right elbow points, seen from the weapon.
var right_elbow: Vector3 = Vector3(0.75, -1.0, 0.3)
## Places for the left and the right hand, such as a steering wheel, instead of the weapon.
var grips: Array[Vector3] = []
## Not at a wheel but in the air: hands up, no pedals.
var hanging: bool = false
## 0 leaves the arms to the animation.
var strength: float = 1.0
var weapon: Weapon
## The weapon's node, a child of the skeleton.
var gun: Node3D

var _magazine: Node3D
var _magazine_rest: Transform3D
var _reload: float = 1.0
var _reload_time: float = 1.0
var _throw: float = 1.0
var _grab: float = 1.0
var _bones: Dictionary[String, int] = {}
var _lengths: Dictionary[String, Vector2] = {}
## The y axis of the forearm, seen from a hand at rest.
var _hand_rest_y: Dictionary[String, Vector3] = {}
## Finger bones of each hand, and their rotation around a grip.
var _fingers: Dictionary[String, PackedInt32Array] = {}
var _closed: Dictionary[String, Array] = {}


func hold(new_weapon: Weapon, node: Node3D) -> void:
	weapon = new_weapon
	gun = node
	_magazine = gun.find_child("Magazine", true, false)
	if _magazine:
		_magazine_rest = _magazine.transform
	_reload = 1.0


func reload() -> void:
	_reload = 0.0
	_reload_time = weapon.reload


func throw_arm() -> void:
	_throw = 0.0


## The left hand goes out to a door handle or an item, and back to the weapon.
func reach_out() -> void:
	if _reload >= 1.0:
		_grab = 0.0


func is_busy() -> bool:
	return _reload < 1.0 or _throw < 1.0 or _grab < 1.0


func reloading() -> float:
	return sin(_reload * PI) if _reload < 1.0 else 0.0


func _process_modification_with_delta(delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if _bones.is_empty():
		_read_bones(skeleton)
	_reload = minf(_reload + delta / _reload_time, 1.0)
	_throw = minf(_throw + delta / THROW_TIME, 1.0)
	_grab = minf(_grab + delta / GRAB_TIME, 1.0)
	var held: Transform3D = place_weapon.call(skeleton, delta)
	gun.transform = held
	if strength <= 0.01:
		return
	if not grips.is_empty():
		for side: int in 2: # Thumbs up around the rim, the skeleton looks along +z.
			var inward: float = -1.0 if side == 0 else 1.0
			if hanging:
				_solve(skeleton, "LR"[side], _hand(grips[side], Vector3(inward * -0.15, 1.0, 0.1).normalized(),
						Vector3(inward * 0.4, 0.0, 0.9).normalized()), Vector3(-inward, -0.7, -0.3))
				continue
			_solve(skeleton, "LR"[side], _hand(grips[side], Vector3(inward * 0.35, 0.55, 0.75).normalized(),
					Vector3(inward * 0.6, -0.5, 0.6)), Vector3(-inward, -1.0, -0.2))
		if not hanging:
			_sit(skeleton)
		return
	_right_hand(skeleton, held)
	_left_hand(skeleton, held)


func _right_hand(skeleton: Skeleton3D, held: Transform3D) -> void:
	var along: Vector3 = held.basis * Vector3(0.0, -0.32, -1.0).normalized()
	var palm: Vector3 = held.basis * Vector3.LEFT
	var target: Transform3D = _hand(held.origin, along, palm)
	if _throw < 1.0:
		# Back beside the head, then forward and down.
		var shoulder: Vector3 = skeleton.get_bone_global_pose(_bones["R_UpperArm"]).origin
		var ahead: Vector3 = -held.basis.z
		ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
		var side: Vector3 = ahead.cross(Vector3.UP)
		var back: Vector3 = shoulder - ahead * 0.22 + Vector3.UP * 0.28 + side * 0.12
		var front: Vector3 = shoulder + ahead * 0.5 + Vector3.UP * 0.12
		var swing: float = smoothstep(0.35, 0.6, _throw)
		var at: Vector3 = back.lerp(front, swing) + Vector3.UP * sin(swing * PI) * 0.18
		var throwing: Transform3D = Transform3D(_axes((ahead * swing + Vector3.UP).normalized(), ahead), at)
		var share: float = smoothstep(0.0, 0.25, _throw) * (1.0 - smoothstep(0.7, 1.0, _throw))
		target = target.interpolate_with(throwing, share)
	elif weapon.bolt != Vector3.ZERO and _reload < 1.0:
		var share: float = smoothstep(0.7, 0.8, _reload) * (1.0 - smoothstep(0.92, 1.0, _reload))
		target = target.interpolate_with(_hand(held * weapon.bolt, along, palm), share)
	_solve(skeleton, "R", target, held.basis * right_elbow)


func _left_hand(skeleton: Skeleton3D, held: Transform3D) -> void:
	var along: Vector3 = held.basis * Vector3(0.55, 0.15, -0.85).normalized()
	var palm: Vector3 = held.basis * Vector3(-0.1, 1.0, 0.1).normalized()
	if weapon.one_hand: # Around the other hand.
		along = held.basis * Vector3(0.35, -0.3, -0.9).normalized()
		palm = held.basis * Vector3(1.0, 0.1, 0.1).normalized()
	var target: Transform3D = _hand(held * weapon.fore, along, palm)
	if _reload < 1.0:
		target = _reloading_hand(skeleton, held, target)
	elif _magazine:
		_magazine.transform = _magazine_rest
		_magazine.visible = true
	if _grab < 1.0:
		var out: Transform3D = _hand(held * GRAB_AT, held.basis * Vector3(0.1, 0.15, -1.0).normalized(),
				held.basis * Vector3(0.9, -0.4, 0.0).normalized())
		target = target.interpolate_with(out, sin(_grab * PI))
	_solve(skeleton, "L", target, held.basis * Vector3(-0.55, -1.0, 0.1))


## To the magazine, down to the belt with it, back up with a full one, and to the front grip.
func _reloading_hand(skeleton: Skeleton3D, held: Transform3D, grip: Transform3D) -> Transform3D:
	var at_magazine: Transform3D = _hand(held * weapon.loading, held.basis * Vector3(0.5, 0.75, -0.5).normalized(),
			held.basis * Vector3(0.85, -0.2, 0.3).normalized())
	var hips: Transform3D = skeleton.get_bone_global_pose(_bones["Spine"])
	var belt: Transform3D = Transform3D(at_magazine.basis, hips.origin + held.basis * Vector3(-0.2, 0.0, -0.16))
	belt.origin.y = minf(belt.origin.y, held.origin.y - 0.22)
	var stops: Array[Transform3D] = [grip, at_magazine, belt, at_magazine, at_magazine, grip]
	var step: int = 0
	while step < 4 and _reload > RELOAD_SHARE[step + 1]:
		step += 1
	var part: float = smoothstep(RELOAD_SHARE[step], RELOAD_SHARE[step + 1], _reload)
	var hand: Transform3D = stops[step].interpolate_with(stops[step + 1], part)
	if _magazine:
		var carried: bool = step == 1 or step == 2
		_magazine.transform = _magazine_rest
		if carried:
			var moved: Transform3D = held.affine_inverse() * hand * at_magazine.affine_inverse() * held
			_magazine.transform = moved * _magazine_rest
		_magazine.visible = not (carried and absf(_reload - RELOAD_SHARE[2]) < 0.05)
	return hand


## A hand that touches a point: which way its fingers and its palm look.
func _hand(point: Vector3, along: Vector3, palm: Vector3) -> Transform3D:
	var axes: Basis = _axes(along, palm)
	return Transform3D(axes, point - axes.x * PALM.x - axes.y * PALM.y)


func _axes(along: Vector3, palm: Vector3) -> Basis:
	var out: Vector3 = (palm - along * palm.dot(along)).normalized()
	return Basis(along, out, along.cross(out))


## Two bones reach for a point; the elbow points towards the hint. Works on the bones' own
## poses, because asking the skeleton for places after every change is slow on phones.
func _solve(skeleton: Skeleton3D, side: String, target: Transform3D, hint: Vector3) -> void:
	var upper: int = _bones[side + "_UpperArm"]
	var lower: int = _bones[side + "_Forearm"]
	var hand: int = _bones[side + "_Hand"]
	var length: Vector2 = _lengths[side]
	var first: Transform3D = skeleton.get_bone_global_pose(skeleton.get_bone_parent(upper))
	var shoulder: Basis = first.basis
	first = first * skeleton.get_bone_pose(upper)
	var second: Transform3D = skeleton.get_bone_pose(lower)
	if strength < 1.0:
		var animated: Transform3D = first * second * skeleton.get_bone_pose(hand)
		target = animated.orthonormalized().interpolate_with(target.orthonormalized(), strength)
	var way: Vector3 = target.origin - first.origin
	var distance: float = clampf(way.length(), absf(length.x - length.y) + 0.02, (length.x + length.y) * 0.995)
	way = way.normalized()
	var bend: Vector3 = (hint - way * hint.dot(way)).normalized()
	var near: float = (length.x * length.x - length.y * length.y + distance * distance) / (2.0 * distance)
	var elbow: Vector3 = first.origin + way * near + bend * sqrt(maxf(length.x * length.x - near * near, 0.0))
	var arm: Basis = _point(first.basis, first.origin.direction_to(elbow))
	var forearm: Basis = _point(arm * second.basis, elbow.direction_to(first.origin + way * distance))
	# The forearm turns part of the way with the hand, or the wrist would look wrung.
	var wanted: Vector3 = target.basis * _hand_rest_y[side]
	var twist: float = forearm.y.signed_angle_to(
			(wanted - forearm.x * wanted.dot(forearm.x)).normalized(), forearm.x)
	forearm = Basis(forearm.x.normalized(), clampf(twist, -2.0, 2.0) * 0.6) * forearm
	skeleton.set_bone_pose_rotation(upper, (shoulder.transposed() * arm).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(lower, (arm.transposed() * forearm).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(hand, (forearm.transposed() * target.basis).get_rotation_quaternion())
	if not _is_near(skeleton):
		return
	var fingers: PackedInt32Array = _fingers[side]
	var closed: Array[Quaternion] = _closed[side]
	for i: int in fingers.size():
		skeleton.set_bone_pose_rotation(fingers[i], closed[i] if strength >= 1.0
				else skeleton.get_bone_pose_rotation(fingers[i]).slerp(closed[i], strength))


## Points two bones so that the second one ends at the goal, or as near as they get.
func _reach(skeleton: Skeleton3D, upper: int, lower: int, length: Vector2, goal: Vector3,
		hint: Vector3) -> Vector3:
	var root: Transform3D = skeleton.get_bone_global_pose(upper)
	var distance: float = clampf(root.origin.distance_to(goal), absf(length.x - length.y) + 0.02,
			(length.x + length.y) * 0.995)
	var way: Vector3 = root.origin.direction_to(goal)
	var bend: Vector3 = (hint - way * hint.dot(way)).normalized()
	var near: float = (length.x * length.x - length.y * length.y + distance * distance) / (2.0 * distance)
	var middle: Vector3 = root.origin + way * near + bend * sqrt(maxf(length.x * length.x - near * near, 0.0))
	var end: Vector3 = root.origin + way * distance
	root.basis = _point(root.basis, root.origin.direction_to(middle))
	skeleton.set_bone_global_pose(upper, root)
	var second: Transform3D = skeleton.get_bone_global_pose(lower)
	second.basis = _point(second.basis, middle.direction_to(end))
	skeleton.set_bone_global_pose(lower, second)
	return end


## Knees up, feet flat on the pedals.
func _sit(skeleton: Skeleton3D) -> void:
	for side: String in ["L", "R"]:
		var foot: int = _bones[side + "_Foot"]
		var hip: Vector3 = skeleton.get_bone_global_pose(_bones[side + "_Thigh"]).origin
		var end: Vector3 = _reach(skeleton, _bones[side + "_Thigh"], _bones[side + "_Calf"],
				_lengths[side + "_leg"], hip + PEDALS, Vector3(0.0, 1.0, 0.4))
		skeleton.set_bone_global_pose(foot, Transform3D(
				skeleton.get_bone_global_rest(foot).basis.orthonormalized(), end))


## Nobody sees the fingers of soldiers far away.
func _is_near(skeleton: Skeleton3D) -> bool:
	var camera: Camera3D = skeleton.get_viewport().get_camera_3d()
	return camera == null or camera.global_position.distance_squared_to(skeleton.global_position) < FINGER_SIGHT


## The smallest turn that makes a bone look somewhere.
func _point(axes: Basis, way: Vector3) -> Basis:
	return Basis(Quaternion(axes.x.normalized(), way)) * axes


func _read_bones(skeleton: Skeleton3D) -> void:
	for bone: int in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(bone)] = bone
	for side: String in ["L", "R"]:
		_lengths[side] = Vector2(skeleton.get_bone_rest(_bones[side + "_Forearm"]).origin.length(),
				skeleton.get_bone_rest(_bones[side + "_Hand"]).origin.length())
		_lengths[side + "_leg"] = Vector2(skeleton.get_bone_rest(_bones[side + "_Calf"]).origin.length(),
				skeleton.get_bone_rest(_bones[side + "_Foot"]).origin.length())
		_hand_rest_y[side] = skeleton.get_bone_rest(_bones[side + "_Hand"]).basis.orthonormalized().inverse().y
		var fingers: PackedInt32Array = []
		var closed: Array[Quaternion] = []
		for finger: int in 5:
			for joint: int in 3:
				var bone: int = _bones["%s_Finger%d%s" % [side, finger, "" if joint == 0 else str(joint)]]
				fingers.append(bone)
				closed.append(skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
						* Quaternion(Vector3.BACK, CURL[joint] if finger > 0 else 0.25))
		_fingers[side] = fingers
		_closed[side] = closed
