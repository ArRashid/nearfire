class_name SoldierModel
extends Node3D
## A soldier with a weapon. Forward is -Z, like every Godot node.
## Moves mixes recorded moves by where the soldier goes, Feet keeps the feet on the ground,
## this class turns the upper body to the view and SoldierRig puts both hands on the weapon.

enum Hold { READY, AIM, SPRINT, PRONE }

const Moves: GDScript = preload("res://player/soldier_moves.gd")
const Feet: GDScript = preload("res://player/soldier_feet.gd")
## Below this health a soldier limps.
const HURT: int = 35
## m/s from which a soldier who sprints is out of breath.
const SPRINT_FROM: float = 5.0
## Metres from the camera, and how often a second soldiers beyond them move. Phones spend
## most of their time on bones, and nobody sees the difference.
const FAR_RATES: Array[Vector2] = [Vector2(45.0, 12.0), Vector2(26.0, 20.0), Vector2(13.0, 30.0)]
const HIDDEN_RATE: float = 8.0
## Metres up to which feet feel for the ground.
const FEET_SIGHT: float = 24.0
## Standing still, the feet stay until the view has turned this far.
const TURN_IN_PLACE: float = 0.75
## Radians per second the hips turn at most.
const HIP_PACE: float = 9.0
## Seconds between standing and lying in which one goes down on a knee.
const KNEEL_TIME: float = 0.22
## Where a driver sits in the jeep.
const SEAT: Vector3 = Vector3(-0.42, 0.24, 0.52)
## Middle and half width of its steering wheel.
const WHEEL: Vector3 = Vector3(-0.42, 1.1, 0.2)
const WHEEL_GRIP: float = 0.17
## In the air: the left hand beside the head while falling, and at the lines of the parachute,
## seen from the feet with the skeleton looking along +z. The right one is its mirror image.
const SPREAD: Vector3 = Vector3(0.6, 1.72, 0.12)
const AT_LINES: Vector3 = Vector3(0.2, 1.98, 0.06)
## Radians a falling body lies forward, and how far it leans with the way it steers per m/s.
const FALL_TILT: float = 1.15
const AIR_LEAN: float = 0.035
## Metres from the feet to the middle of the body.
const MIDDLE: float = 0.95
## Weapon on the back, muzzle down; the skeleton looks along +z.
const SLUNG: Basis = Basis(Vector3(0.87, 0.5, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(-0.5, 0.87, 0.0))
const SLUNG_AT: Vector3 = Vector3(-0.02, -0.2, -0.2)
## Seconds the weapon stays up after a shot.
const RAISED_TIME: float = 1.4
## Right, up and forward (negative) of the neck; then pitch and yaw. See SoldierRig.
const HOLDS: Dictionary[Hold, Array] = {
	Hold.READY: [Vector3(0.10, -0.20, -0.25), Vector2(-0.22, 0.25)],
	Hold.AIM: [Vector3(0.07, 0.11, -0.24), Vector2.ZERO],
	Hold.SPRINT: [Vector3(0.10, -0.27, -0.24), Vector2(0.45, 0.95)],
	Hold.PRONE: [Vector3(0.06, 0.04, -0.27), Vector2.ZERO],
}
## How far the weapon goes with the chest, instead of staying on the target.
const LOOSE: Dictionary[Hold, float] = {Hold.READY: 0.6, Hold.AIM: 0.15, Hold.SPRINT: 1.0, Hold.PRONE: 0.3}
## Radians the head bends over to the stock.
const CHEEK: float = 0.17
## Bones that turn to the view, and their part of the turn sideways, up and down, and of a hit.
const BACK: Array[String] = ["Spine1", "Spine2", "Neck", "Head"]
const YAW_PART: Array[float] = [0.45, 1.0, 1.0, 1.0]
const PITCH_PART: Array[float] = [0.3, 0.6, 0.8, 0.95]
const HIT_PART: Array[float] = [0.55, 1.0, 1.15, 1.4]
## Stiffness and damping of a body that was hit.
const STIFF: float = 150.0
const DAMP: float = 17.0
const FALL_BACK: Array[StringName] = [&"DeathSit", &"DeathSit", &"DeathSit", &"DeathThrown"]
const FALL_AHEAD: Array[StringName] = [&"DeathKnees", &"DeathSpin"]
## Seconds a lost weapon lies on the ground before it is gone.
const LOST_TIME: float = 4.0

var _tree: AnimationTree = AnimationTree.new()
var _moves: Moves = Moves.new()
var _feet: Feet
var _skeleton: Skeleton3D
var _rig: SoldierRig = SoldierRig.new()
var _body: Node3D
var _weapon: Node3D
var _muzzle: Vector3
var _layer: int = 1
## What the legs do, in a word.
var _legs: StringName = &"idle"
var _alive: bool = true
var _seen: VisibleOnScreenNotifier3D = VisibleOnScreenNotifier3D.new()
## Time that the bones still have to catch up on.
var _waiting: float = randf() * 0.05
## Seconds a gesture still lasts; the hands leave the weapon for it.
var _gesture: float = 0.0
## Where the head wanders while nothing happens.
var _glance: float = 0.0
var _glance_to: float = 0.0
var _next_glance: float = randf_range(2.0, 6.0)
var _look: PlayerLook
var _driving: bool = false
var _drop: Fighter.Drop = Fighter.Drop.NONE
## How the body lies in the air.
var _air_tilt: Vector2 = Vector2.ZERO
var _aiming: bool = false
var _hurt: bool = false
var _grounded: bool = true
var _stance: Fighter.Stance = Fighter.Stance.STAND
var _pitch: float = 0.0
## In the space of the soldier: how fast it really goes, how fast the legs go, and what changes it.
var _velocity: Vector3 = Vector3.ZERO
var _going: Vector3 = Vector3.ZERO
var _push: Vector3 = Vector3.ZERO
## How far the body is turned away from the view, in radians; positive is left.
var _leg_turn: float = 0.0
## The same for somebody who falls away from a shot.
var _fall_turn: float = 0.0
var _last_yaw: float = 0.0
var _last_pitch: float = 0.0
var _hips_yaw: float = 0.0
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _turning_round: bool = false
var _kneeling: float = 0.0
var _hold: Hold = Hold.READY
var _offset: Vector3 = HOLDS[Hold.READY][0]
var _tilt: Vector2 = HOLDS[Hold.READY][1]
var _loose: float = 0.6
var _cheek: float = 0.0
## Everything heavy comes a moment later: the weapon behind the view and the steps.
var _sway: Vector2 = Vector2.ZERO
var _drag: Vector3 = Vector3.ZERO
var _chest_usual: Quaternion = Quaternion.IDENTITY
## A hit bends the body around an axis and lets the hips drop.
var _bent: Vector3 = Vector3.ZERO
var _bending: Vector3 = Vector3.ZERO
var _knock: float = 0.0
var _knocking: float = 0.0
var _limp_arm: float = 0.0
## Metres and m/s the hips go down after a jump.
var _dip: float = 0.0
var _dipping: float = 0.0
var _falling: float = 0.0
## The ground under somebody lying, seen from the soldier.
var _slope: Basis = Basis.IDENTITY
var _lying: float = 0.0
var _raised: float = 0.0
var _kick: float = 0.0
var _lowered: float = 0.0
var _clock: float = randf() * 10.0
var _back: PackedInt32Array = []
## A weapon that was let go: how fast it falls, and how long ago.
var _lost: float = -1.0
var _lost_speed: Vector3 = Vector3.ZERO
var _lost_at: Transform3D


func _init(look: PlayerLook = null) -> void:
	_look = look if look else PlayerLook.new()
	_body = _look.make_body("Body")
	_body.rotation.y = PI # The model file faces +Z.
	add_child(_body)
	_skeleton = _body.find_child("Skeleton3D", true, false)
	for bone: String in BACK:
		_back.append(_skeleton.find_bone(bone))
	_feet = Feet.new(_skeleton)
	_ray.collision_mask = 1
	_build_animation(_body)
	_rig.place_weapon = _place_weapon
	set_weapon(Weapon.Id.RIFLE)
	_skeleton.add_child(_rig)
	# The bones are moved from _process, less often when far away.
	_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_seen.aabb = AABB(Vector3(-1.2, 0.0, -1.2), Vector3(2.4, 2.2, 2.4))
	add_child(_seen)


func _ready() -> void:
	# Nobody is seen in the pose the model file has.
	_last_yaw = global_rotation.y
	_hips_yaw = _last_yaw
	for i: int in 2:
		_waiting = 1.0
		_move_bones(0.02)


func set_render_layer(layer: int) -> void:
	_layer = layer
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.layers = layer


func set_weapon(id: int, scope: int = WeaponState.EMPTY) -> void:
	if _weapon:
		_weapon.free()
	_weapon = Weapon.of(id).make_model(scope)
	_look.paint_weapon(_weapon)
	_muzzle = Weapon.of(id).muzzle
	_skeleton.add_child(_weapon)
	_rig.hold(Weapon.of(id), _weapon)
	_weapon.visible = _alive and not _driving
	_lost = -1.0
	_lowered = 0.35
	set_render_layer(_layer)


func muzzle() -> Vector3:
	return _weapon.to_global(_muzzle)


## Where empty cases fly out, and to which side.
func ejector() -> Transform3D:
	return _weapon.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.02, 0.07, -0.08))


func shoot() -> void:
	_raised = RAISED_TIME
	_kick = minf(_kick + 0.35 + _rig.weapon.kick * 12.0, 1.0)


func reload() -> void:
	_rig.reload()


## A shot or a blast hits a part of the body (see HitZone); from is where it came from.
func flinch(zone: int = HitZone.CHEST, from: Vector3 = Vector3.INF) -> void:
	var way: Vector3 = Vector3(randf_range(-0.4, 0.4), 0.0, 1.0)
	if from.is_finite() and is_inside_tree():
		way = global_transform.basis.transposed() * (global_position - from)
	way.y = 0.0
	way = way.normalized()
	# Bends the way the shot goes; a little of chance, for nobody is hit twice in the same place.
	var axis: Vector3 = Vector3.UP.cross(way)
	var spin: float = randf_range(-1.0, 1.0)
	match zone:
		HitZone.HEAD:
			_bending += axis * 15.0 + Vector3.UP * spin * 6.0
			_knocking += 0.5
		HitZone.STOMACH: # Folds over the wound.
			_bending += axis * -10.0 + Vector3.UP * spin * 3.0
			_knocking += 1.0
		HitZone.ARMS:
			_bending += axis * 5.0 + Vector3.UP * (13.0 if spin > 0.0 else -13.0)
			_limp_arm = 1.0
		HitZone.LEGS:
			_bending += axis * -5.0 + Vector3.BACK * spin * 4.0
			_knocking += 1.7
		_:
			_bending += axis * 13.0 + Vector3.UP * spin * 6.0
			_knocking += 0.5
	_bending = _bending.limit_length(17.0)
	_knocking = minf(_knocking, 2.0)


func jump() -> void:
	_dipping = 0.0
	_dip = 0.0


## The knees take up the fall.
func land() -> void:
	_dipping = clampf(_falling * 0.32, 0.5, 1.9)
	_falling = 0.0


## The left hand reaches for something: a door, an item on the ground.
func reach_out() -> void:
	_rig.reach_out()


## Both hands leave the weapon: "Cheer", "Wave" or "LookAround".
func gesture(animation: StringName) -> void:
	_moves.gesture = animation
	_moves.begin(Moves.State.GESTURE)
	_gesture = _moves.length_of(animation) - 0.3


func throw_arm() -> void:
	_rig.throw_arm()


## Whoever is shot falls away from the shooter; from is where the shot came from.
func set_alive(alive: bool, from: Vector3 = Vector3.INF) -> void:
	if alive == _alive:
		return
	_alive = alive
	_gesture = 0.0
	_bent = Vector3.ZERO
	_bending = Vector3.ZERO
	if alive:
		_lost = -1.0
		_weapon.visible = not _driving
		_leg_turn = 0.0
		_lying = 0.0
		_kneeling = 0.0
		_rig.strength = 1.0
		_moves.jump_to(Moves.State.STAND)
		_feet.let_go()
		return
	_weapon.visible = not _driving
	if _weapon.visible and is_inside_tree():
		_lost = 0.0
		_lost_at = _weapon.global_transform
		_lost_speed = global_transform.basis * _velocity * 0.6 + Vector3(randf_range(-0.6, 0.6), 0.3, randf_range(-0.6, 0.6))
	var way: Vector3 = to_local(from) if from.is_finite() and is_inside_tree() else Vector3(0.0, 0.0, -1.0)
	var side: float = atan2(-way.x, -way.z) # Where the shooter is, 0 ahead, positive to the left.
	var turn: float = 0.0
	if _stance == Fighter.Stance.PRONE:
		_moves.death = &"DeathKnees" # Was down already: goes flat.
		_moves.begin(Moves.State.DEAD)
		_moves.skip(1.35)
	else:
		if absf(side) < 1.9:
			_moves.death = FALL_BACK.pick_random()
			turn = side
			if absf(side) < 0.6 and randf() < 0.25:
				_moves.death = &"DeathKnees" # The legs give way.
		else:
			_moves.death = FALL_AHEAD.pick_random()
			turn = wrapf(side + PI, -PI, PI)
		_moves.begin(Moves.State.DEAD)
	_fall_turn = clampf(turn, -1.3, 1.3) * 0.85 + randf_range(-0.25, 0.25)


## In the plane nobody is seen; falling and hanging have their own poses.
func set_drop(drop: Fighter.Drop) -> void:
	_drop = drop
	visible = drop != Fighter.Drop.PLANE
	_falling = 0.0
	_rig.hanging = drop != Fighter.Drop.NONE
	if not _rig.hanging:
		_rig.grips.clear()
	elif _rig.grips.is_empty():
		_rig.grips = [SPREAD, SPREAD * Vector3(-1.0, 1.0, 1.0)]


## Pick the legs from how the character really moves, so it works for local, bot
## and remote characters without sending animation over the network.
func animate(local_velocity: Vector3, grounded: bool, stance: Fighter.Stance = Fighter.Stance.STAND,
		driving: bool = false, aiming: bool = false, pitch: float = 0.0, health: int = 100) -> void:
	_velocity = local_velocity
	if grounded and not _grounded and _alive:
		land()
	_grounded = grounded
	if not grounded:
		_falling = maxf(_falling, -local_velocity.y)
	if stance != _stance and (stance == Fighter.Stance.PRONE or _stance == Fighter.Stance.PRONE):
		if stance != Fighter.Stance.CROUCH and _stance != Fighter.Stance.CROUCH:
			_kneeling = KNEEL_TIME
	_stance = stance
	_aiming = aiming
	_pitch = pitch
	_hurt = health < HURT and not aiming
	if driving != _driving:
		_driving = driving
		_weapon.visible = _alive and not driving
		_rig.grips.clear()
		if driving:
			for side: float in [-WHEEL_GRIP, WHEEL_GRIP]:
				_rig.grips.append((WHEEL + Vector3.RIGHT * side - SEAT) * Vector3(-1.0, 1.0, -1.0))
	_legs = _name_legs(Vector2(local_velocity.x, local_velocity.z).length())


func _name_legs(speed: float) -> StringName:
	if _driving:
		return &"drive"
	if _stance == Fighter.Stance.PRONE:
		return &"prone"
	if not _grounded:
		return &"fall"
	if _stance == Fighter.Stance.CROUCH:
		return &"creep" if speed > 0.35 else &"crouch"
	if speed <= 0.35:
		return &"idle"
	if speed >= SPRINT_FROM:
		return &"sprint"
	if speed < 3.0:
		return &"walk"
	return &"limp" if _hurt else &"run"


func _process(delta: float) -> void:
	_clock += delta
	_raised = maxf(_raised - delta, 0.0)
	_kick = move_toward(_kick, 0.0, delta * 7.0)
	_lowered = move_toward(_lowered, 0.0, delta * 1.2)
	_limp_arm = move_toward(_limp_arm, 0.0, delta * 2.2)
	_kneeling = maxf(_kneeling - delta, 0.0)
	if _gesture > 0.0:
		_gesture = maxf(_gesture - delta, 0.0)
	_rig.strength = move_toward(_rig.strength, 1.0 if _alive and _gesture == 0.0 else 0.0,
			delta * (6.0 if _alive else 9.0))
	_wander(delta)
	_move_bones(delta)


## Soldiers who stand around look left and right now and then.
func _wander(delta: float) -> void:
	_next_glance -= delta
	if _next_glance <= 0.0:
		_next_glance = randf_range(1.5, 5.0)
		_glance_to = 0.0 if absf(_glance_to) > 0.1 else randf_range(-0.75, 0.75)
	var calm: bool = _legs == &"idle" and not _aiming and _raised == 0.0
	_glance = lerpf(_glance, _glance_to if calm else 0.0, 1.0 - exp(-(3.0 if calm else 14.0) * delta))


## Animation, then feet, back and hands.
func _move_bones(delta: float) -> void:
	_waiting += delta
	if _waiting < 1.0 / _rate():
		return
	var step: float = minf(_waiting, 0.2)
	_waiting = 0.0
	_feel_movement(step)
	_moves.state = _state()
	_moves.advance(step, Vector2(_going.x, -_going.z), _hurt)
	_turn_hips(step)
	_lie(step)
	_body.basis = _slope * Basis(Vector3.UP, PI + _leg_turn)
	_body.position = SEAT * _moves.shares[Moves.State.DRIVE]
	_hang(step)
	_tree.advance(step)
	_skeleton.advance(step)
	if _lost >= 0.0:
		_drop_weapon(step)


func _state() -> Moves.State:
	if not _alive:
		return Moves.State.DEAD
	if _driving:
		return Moves.State.DRIVE
	if _gesture > 0.0:
		return Moves.State.GESTURE
	if _kneeling > 0.0:
		return Moves.State.CROUCH
	if _stance == Fighter.Stance.PRONE:
		return Moves.State.PRONE
	if not _grounded:
		return Moves.State.AIR
	return Moves.State.CROUCH if _stance == Fighter.Stance.CROUCH else Moves.State.STAND


## Speed, push and the springs of a body that has weight.
func _feel_movement(delta: float) -> void:
	var before: Vector3 = _going
	_going = _going.lerp(_velocity, 1.0 - exp(-14.0 * delta))
	var yaw: float = global_rotation.y if is_inside_tree() else 0.0
	var turned: float = angle_difference(_last_yaw, yaw) / delta
	_last_yaw = yaw
	var nodded: float = (_pitch - _last_pitch) / delta
	_last_pitch = _pitch
	# Running a curve pushes to the side as well.
	var push: Vector3 = (_going - before) / delta + Vector3(_going.z, 0.0, -_going.x) * turned
	push.y = 0.0
	_push = _push.lerp(push.limit_length(14.0), 1.0 - exp(-9.0 * delta))
	_drag = _drag.lerp(Vector3(_push.x, 0.0, _push.z) * -0.003, 1.0 - exp(-10.0 * delta))
	var sway: Vector2 = Vector2(clampf(-nodded * 0.02, -0.1, 0.1), clampf(-turned * 0.028, -0.16, 0.16))
	_sway = _sway.lerp(sway, 1.0 - exp(-9.0 * delta))
	# Springs, in steps small enough to stay stable for soldiers far away.
	var count: int = ceili(delta / 0.02)
	var part: float = delta / count
	for i: int in count:
		_bending += (-_bent * STIFF - _bending * DAMP) * part
		_bent += _bending * part
		_knocking += (-_knock * 120.0 - _knocking * 14.0) * part
		_knock += _knocking * part
		_dipping += (-_dip * 90.0 - _dipping * 15.0) * part
		_dip += _dipping * part


## Turns the hips to where the legs go, or after the view while standing.
func _turn_hips(delta: float) -> void:
	if not _alive:
		_leg_turn = lerpf(_leg_turn, _fall_turn, 1.0 - exp(-9.0 * delta))
		return
	var wanted: float = _moves.hip_turn
	if _driving or _drop or _stance == Fighter.Stance.PRONE:
		wanted = 0.0
		_turning_round = false
	elif _moves.going < 0.3:
		_leg_turn = clampf(_leg_turn - angle_difference(_hips_yaw, _last_yaw), -1.5, 1.5)
		if absf(_leg_turn) > TURN_IN_PLACE:
			_turning_round = true
		elif absf(_leg_turn) < 0.05:
			_turning_round = false
		wanted = 0.0 if _turning_round or not _grounded else _leg_turn
	else:
		_turning_round = false
	_hips_yaw = _last_yaw
	var turn: float = lerpf(_leg_turn, wanted, 1.0 - exp(-(7.0 if _turning_round else 11.0) * delta))
	_leg_turn = move_toward(_leg_turn, turn, HIP_PACE * delta)


## Falling on the belly, then upright below the parachute.
func _hang(delta: float) -> void:
	var wanted: Vector2 = Vector2.ZERO
	if _drop != Fighter.Drop.NONE:
		wanted = Vector2(_going.z, -_going.x) * AIR_LEAN
		var hand: Vector3 = AT_LINES
		if _drop == Fighter.Drop.FALL:
			wanted.x -= FALL_TILT
			hand = SPREAD
		hand = _rig.grips[0].lerp(hand, 1.0 - exp(-6.0 * delta))
		_rig.grips = [hand, hand * Vector3(-1.0, 1.0, 1.0)]
	_air_tilt = _air_tilt.lerp(wanted, 1.0 - exp(-(5.0 if _drop else 12.0) * delta))
	if _air_tilt.length_squared() < 0.0001:
		return
	var lie: Basis = Basis(Vector3.RIGHT, _air_tilt.x) * Basis(Vector3.BACK, _air_tilt.y)
	_body.basis = lie * _body.basis
	_body.position += (Vector3.UP - lie.y) * MIDDLE


## How the body hangs, for the parachute above it.
func air_tilt() -> Vector2:
	return _air_tilt


## Somebody lying follows the ground from head to feet.
func _lie(delta: float) -> void:
	var flat: bool = _stance == Fighter.Stance.PRONE or not _alive
	_lying = lerpf(_lying, 1.0 if flat else 0.0, 1.0 - exp(-7.0 * delta))
	var wanted: Quaternion = Quaternion.IDENTITY
	if flat and is_inside_tree() and _near():
		var ahead: float = _height(Vector3(0.0, 0.0, -0.75))
		var behind: float = _height(Vector3(0.0, 0.0, 0.75))
		var left: float = _height(Vector3(-0.4, 0.0, 0.0))
		var right: float = _height(Vector3(0.4, 0.0, 0.0))
		wanted = Quaternion(Vector3.RIGHT, clampf(atan2(ahead - behind, 1.5), -0.6, 0.6)) \
				* Quaternion(Vector3.BACK, clampf(atan2(right - left, 0.8), -0.5, 0.5))
	if wanted.is_equal_approx(Quaternion.IDENTITY) and _slope.is_equal_approx(Basis.IDENTITY):
		_slope = Basis.IDENTITY
		return
	_slope = Basis(_slope.get_rotation_quaternion().slerp(wanted, 1.0 - exp(-8.0 * delta)))


## Height of the ground beside the soldier, 0 where there is none near.
func _height(beside: Vector3) -> float:
	var at: Vector3 = global_transform * beside
	_ray.from = at + Vector3.UP * 0.7
	_ray.to = at - Vector3.UP * 0.7
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray)
	return 0.0 if hit.is_empty() or hit.normal.y < 0.6 else hit.position.y - at.y


## Updates per second that this soldier is worth.
func _rate() -> float:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or _layer != 1:
		return 1000.0
	if not _seen.is_on_screen():
		return HIDDEN_RATE
	# Through a scope, far soldiers are close.
	var far: float = camera.global_position.distance_to(global_position) * camera.fov / 70.0
	for step: Vector2 in FAR_RATES:
		if far > step.x:
			return step.y
	return 1000.0


func _near() -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return camera == null or camera.global_position.distance_squared_to(global_position) < FEET_SIGHT * FEET_SIGHT


# --- Whole body --------------------------------------------------------------------

## Feet on the ground, torso and head to the view; returns the weapon's place.
func _place_weapon(skeleton: Skeleton3D, delta: float) -> Transform3D:
	var upright: float = _moves.shares[Moves.State.STAND] + _moves.shares[Moves.State.CROUCH]
	var to_body: Basis = Basis(Vector3.UP, PI + _leg_turn).transposed()
	# Leans into what pushes it, like everything that does not want to fall over.
	var tip: Vector3 = to_body * Vector3.UP.cross(_push) * 0.011 * upright
	var lean: Basis = Basis(tip.normalized(), minf(tip.length(), 0.16)) if tip.length_squared() > 0.00002 else Basis.IDENTITY
	var dip: float = clampf(_dip, -0.05, 0.3) + clampf(_knock, 0.0, 0.2) * upright
	_feet.place(skeleton, delta, lean, dip, upright, _moves.going, _moves.swing(true), _moves.swing(false), _near())
	return _place_upper_body(skeleton, delta, to_body)


func _place_upper_body(skeleton: Skeleton3D, delta: float, to_body: Basis) -> Transform3D:
	_hold = _pick_hold()
	var one_hand: bool = _rig.weapon.one_hand
	var wanted: Vector3 = HOLDS[_hold][0]
	var tilt: Vector2 = HOLDS[_hold][1]
	if _hold == Hold.AIM or _hold == Hold.PRONE:
		wanted.y -= _rig.weapon.sight
	if one_hand:
		wanted.z -= 0.2 if _hold == Hold.AIM or _hold == Hold.PRONE else 0.06
		tilt *= 0.5
	var ease: float = 1.0 - exp(-(16.0 if _hold == Hold.AIM else 9.0) * delta)
	_offset = _offset.lerp(wanted, ease)
	_tilt = _tilt.lerp(tilt, ease)
	_loose = lerpf(_loose, LOOSE[_hold], ease)
	var on_stock: bool = not one_hand and (_hold == Hold.AIM or _hold == Hold.PRONE)
	_cheek = lerpf(_cheek, CHEEK if on_stock else 0.0, ease)
	var weight: float = 0.0 if _driving or _drop else _rig.strength
	var aim_yaw: float = -_leg_turn # In the space of the skeleton.
	var bent: Vector3 = to_body * _bent
	var chest: Basis = Basis.IDENTITY
	if weight > 0.01 or bent.length_squared() > 0.0001:
		var poses: Array[Transform3D] = []
		for bone: int in _back:
			poses.append(skeleton.get_bone_global_pose(bone))
		chest = poses[1].basis
		for i: int in 4:
			var turn: Basis = Basis(Vector3.UP, (aim_yaw * YAW_PART[i] + (_glance if i == 3 else 0.0)) * weight) \
					* Basis(Vector3.RIGHT, -_pitch * PITCH_PART[i] * weight)
			if i == 3 and _cheek > 0.01:
				turn = turn * Basis(Vector3.BACK, _cheek * weight)
			var hit: Vector3 = bent * HIT_PART[i]
			if hit.length_squared() > 0.0001:
				turn = Basis(hit.normalized(), hit.length()) * turn
			var bone: int = _back[i]
			var above: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis
			skeleton.set_bone_pose_rotation(bone, (above.transposed() * turn * poses[i].basis).get_rotation_quaternion())
	var neck: Vector3 = skeleton.get_bone_global_pose(_back[2]).origin
	# The weapon is in the hands of a body that moves: it goes along with the chest a little.
	var usual: Quaternion = chest.get_rotation_quaternion()
	_chest_usual = _chest_usual.slerp(usual, 1.0 - exp(-3.0 * delta))
	var along: Quaternion = Quaternion.IDENTITY.slerp(usual * _chest_usual.inverse(), _loose * minf(weight, 1.0))
	var breath: float = sin(_clock * 1.7) * 0.004
	var frame: Basis = (_slope * Basis(Vector3.UP, PI + _leg_turn)).transposed() * Basis(Vector3.RIGHT, _pitch)
	frame = Basis(along) * frame
	var dip: float = _rig.reloading()
	var heavy: float = lerpf(0.35, 1.0, _loose)
	var turned: Basis = frame * Basis.from_euler(Vector3(
			_tilt.x + _kick * 0.05 - _lowered * 1.6 + dip * 0.25 + _sway.x * heavy - _limp_arm * 0.35,
			_tilt.y + _sway.y * heavy, -dip * 0.35 - _sway.y * heavy * 0.5))
	var step: float = _moves.phase * TAU
	var bounce: Vector3 = Vector3(sin(step) * 0.010, cos(step * 2.0 - 0.9) * -0.012, 0.0) * _moves.going \
			* (0.4 + _moves.run) * heavy
	if _hold == Hold.PRONE:
		bounce = Vector3(sin(step) * 0.05, 0.0, cos(step) * 0.05) * _moves.going
	var held: Transform3D = Transform3D(turned, neck + frame * (_offset + bounce + _drag * heavy
			+ Vector3(0.0, breath - _lowered * 0.5 - dip * 0.05 - _limp_arm * 0.05, _kick * 0.045)))
	if _lost >= 0.0:
		return _weapon.transform
	if _drop:
		return Transform3D(SLUNG, neck + SLUNG_AT)
	if not _alive or _driving or _rig.strength >= 1.0:
		return held
	# The hands are busy with something else, so the weapon hangs on the back.
	return Transform3D(SLUNG, neck + SLUNG_AT).interpolate_with(held, _rig.strength)


func _pick_hold() -> Hold:
	if _stance == Fighter.Stance.PRONE:
		return Hold.PRONE
	if _aiming or _raised > 0.0:
		return Hold.AIM
	return Hold.SPRINT if _moves.sprint > 0.5 and _grounded and not _rig.is_busy() else Hold.READY


## Slips out of the hands and falls beside the soldier.
func _drop_weapon(delta: float) -> void:
	_lost += delta
	if _lost > LOST_TIME:
		_weapon.hide()
		return
	var at: Transform3D = _lost_at
	var floor_at: float = global_position.y + 0.05
	if at.origin.y > floor_at:
		_lost_speed.y -= 9.8 * delta
		at.origin += _lost_speed * delta
		at.origin.y = maxf(at.origin.y, floor_at)
		# Lies on its side in the end.
		var ahead: Vector3 = at.basis.z
		ahead.y = 0.0
		if ahead.length_squared() > 0.01:
			ahead = ahead.normalized()
			var flat: Basis = Basis(Vector3.UP, ahead.cross(Vector3.UP), ahead).orthonormalized()
			at.basis = Basis(at.basis.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), 1.0 - exp(-6.0 * delta)))
		_lost_at = at
	_weapon.global_transform = at


# --- Animation ---------------------------------------------------------------------

func _build_animation(body: Node3D) -> void:
	var animator: AnimationPlayer = AnimationPlayer.new()
	body.add_child(animator)
	animator.add_animation_library(&"", Moves.LIBRARY)
	_tree.tree_root = _moves
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(animator)
	_tree.root_node = _tree.get_path_to(animator.get_node(animator.root_node))
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true
