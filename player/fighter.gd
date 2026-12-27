class_name Fighter
extends CharacterBody3D
## A player, bot or remote player. Whoever controls it sets wish, yaw, pitch and
## wants_jump; remote ones follow snapshots from the host instead.

signal stepped(loudness: float)
signal jumped
signal landed

enum Role { LOCAL, BOT, REMOTE }
enum Stance { STAND, CROUCH, PRONE }
## On the way down at the start of some modes, in this order; NONE is on foot. See AirDrop.
enum Drop { NONE, PLANE, FALL, GLIDE }

const PITCH_LIMIT: float = 1.3
const SNAP_DISTANCE: float = 4.0
## The same for somebody who falls.
const SNAP_FALLING: float = 14.0
## Of posture(): how far to the left Drop stands in it, and all bits.
const DROP_BITS: int = 4
const ALL_BITS: int = 63
const FALL_LIMIT: float = -12.0
const HEIGHTS: Array[float] = [1.8, 1.2, 0.7]
const EYES: Array[float] = [1.55, 1.0, 0.35]
const CHESTS: Array[float] = [1.15, 0.75, 0.25]
const STANCE_SPEED: Array[float] = [1.0, 0.5, 0.25]
const STANCE_SPREAD: Array[float] = [1.0, 0.8, 0.6]
const SPRINT_SPEED: float = 1.4
const AIM_SPEED: float = 0.6
const HEAL_SPEED: float = 0.5
const RADIUS: float = 0.35
## A jump pressed just before landing, or just after an edge, still counts.
const JUMP_GRACE: float = 0.12
const STEP_LENGTH: float = 1.6
## Walking sideways or backwards is slower.
const SIDE_SPEED: float = 0.88
const BACK_SPEED: float = 0.75
## Seconds it takes to get going again after landing, and the speed left at first.
const LANDING_TIME: float = 0.35
const LANDING_SPEED: float = 0.5
const DRIVE_RADIUS: float = 0.8
## Where to look for room beside a vehicle, best places first.
const EXITS: Array[Vector3] = [
	Vector3(-1.6, 0.0, 0.0), Vector3(1.6, 0.0, 0.0), Vector3(-1.5, 0.0, 1.5), Vector3(1.5, 0.0, 1.5),
	Vector3(-1.5, 0.0, -1.5), Vector3(1.5, 0.0, -1.5), Vector3(0.0, 0.0, 2.3), Vector3(0.0, 0.0, -2.2),
]
## Steeper ground than this cannot be walked on.
const STEEPEST: float = 0.82
## How far feet and wheels reach down to stay on a slope.
const SNAP: float = 0.4
const DRIVE_SNAP: float = 0.7
## Speed lost per metre of height gained per metre walked, and at most.
const CLIMB_COST: float = 0.4
const CLIMB_LIMIT: float = 0.3
## Seconds without moving in the air until somebody counts as wedged between rocks.
const WEDGED: float = 0.3
## Edges up to this height, such as sills, are stepped on while walking.
const STEP_UP: float = 0.36
## Metres the body moves on at that height, until it stands above the edge.
const STEP_REACH: float = 0.45
## How fast the body and the view follow a step.
const STEP_EASE: float = 14.0
## Collision layers: everything solid, and what only holds bodies back, not shots.
const BODY_MASK: int = 1 | 4
## Metres below the ground at which something has gone wrong.
const TOO_DEEP: float = 1.5

@export var move_speed: float = 4.7
@export var acceleration: float = 20.0
@export var braking: float = 26.0
@export var air_control: float = 5.0
@export var jump_speed: float = 4.6
@export var gravity: float = 13.0
@export var remote_smoothing: float = 16.0
@export var drive_speed: float = 11.0
@export var drive_acceleration: float = 9.0
@export var drive_turn: float = 2.0

var id: int = 0
var role: Role = Role.REMOTE
var spawn_point: Vector3 = Vector3.ZERO
## x is right, y is back, length 0 to 1.
var wish: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var pitch: float = 0.0
var wants_jump: bool = false
var stance: Stance = Stance.STAND
var aiming: bool = false
var healing: bool = false
## Wish to sprint; it only works while running forward upright.
var sprinting: bool = false
var driving: bool = false
## Change it with set_drop. While it is not NONE, airdrop moves the body.
var drop: Drop = Drop.NONE
var airdrop: AirDrop
var health: int = Referee.MAX_HEALTH
var alive: bool = true
var look_of: PlayerLook = PlayerLook.new()
var model: SoldierModel

var _tag: Label3D

var _shape: CollisionShape3D = CollisionShape3D.new()
var _capsule: CapsuleShape3D = CapsuleShape3D.new()
var _target: Vector3 = Vector3.ZERO
var _remote_grounded: bool = true
var _shown_velocity: Vector3 = Vector3.ZERO
var _jump_wait: float = 0.0
var _off_ground: float = 0.0
var _was_grounded: bool = true
var _walked: float = 0.0
var _landing: float = 0.0
var _throttle: float = 0.0
var _wedged: float = 0.0
## Metres left to move on after a step up.
var _stepping: float = 0.0
## How far the visible body still is above (or below) the real one after a step.
var _lag: float = 0.0


func setup(info: PlayerInfo, new_role: Role, spawn: Transform3D) -> void:
	id = info.id
	look_of = info.look
	role = new_role
	name = "Fighter%d" % id
	spawn_point = spawn.origin
	position = spawn.origin
	_target = spawn.origin
	yaw = spawn.basis.get_euler().y
	collision_layer = 2
	collision_mask = BODY_MASK
	floor_max_angle = STEEPEST
	floor_snap_length = SNAP
	floor_constant_speed = true
	_shape.shape = _capsule
	add_child(_shape)
	_fit_shape()
	model = SoldierModel.new(info.look)
	add_child(model)
	if role != Role.LOCAL:
		_add_name_tag(info)


func look(delta_yaw: float, delta_pitch: float) -> void:
	yaw = wrapf(yaw + delta_yaw, -PI, PI)
	pitch = clampf(pitch + delta_pitch, -PITCH_LIMIT, PITCH_LIMIT)


func color() -> Color:
	return look_of.tag_color()


## Latest reported position. Remote fighters are drawn slightly behind it.
func network_position() -> Vector3:
	return _target if role == Role.REMOTE else position


# --- Body ------------------------------------------------------------------------

## Where shots start, from the feet.
func eye() -> Vector3:
	return Vector3.UP * EYES[stance]


func chest() -> Vector3:
	return Vector3.UP * CHESTS[stance]


func head() -> Vector3:
	var ahead: float = 0.8 if stance == Stance.PRONE else 0.12
	return eye() + Vector3.UP * 0.1 + Vector3.FORWARD.rotated(Vector3.UP, yaw) * ahead


## Middle line of the body for hit tests. Lying down, it follows the view direction.
func body_line(feet: Vector3) -> PackedVector3Array:
	if stance == Stance.PRONE:
		var along: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, yaw) * 0.6
		return [feet + Vector3.UP * 0.3 - along, feet + Vector3.UP * 0.3 + along]
	return [feet + Vector3.UP * Referee.HIT_RADIUS,
			feet + Vector3.UP * (HEIGHTS[stance] - Referee.HIT_RADIUS)]


## How much moving, jumping and the stance widen the spread. 1 is standing still.
func unsteadiness() -> float:
	var speed: float = Vector2(_shown_velocity.x, _shown_velocity.z).length()
	var factor: float = STANCE_SPREAD[stance] * (1.0 + 0.7 * minf(speed / move_speed, 1.0))
	return factor if _grounded() else factor * 1.8


## Returns false when something overhead is in the way.
func set_stance(wanted: Stance) -> bool:
	if HEIGHTS[wanted] > HEIGHTS[stance] and not _fits(position, HEIGHTS[wanted], RADIUS * 0.9):
		return false
	stance = wanted
	_fit_shape()
	return true


func is_sprinting() -> bool:
	return sprinting and stance == Stance.STAND and not aiming and not healing and wish.y < -0.5


func set_driving(yes: bool) -> void:
	driving = yes
	floor_snap_length = DRIVE_SNAP if yes else SNAP
	_throttle = 0.0
	stance = Stance.STAND
	aiming = false
	sprinting = false
	_fit_shape()


## Steps out beside the vehicle, on whichever side is free. Boxed in, one stands on it, or
## stays where one is.
func step_out() -> void:
	var place: Vector3 = exit_place()
	if place.is_finite():
		position = place


## Where step_out leads, INF when there is no room.
func exit_place() -> Vector3:
	for side: Vector3 in EXITS:
		var place: Vector3 = position + side.rotated(Vector3.UP, yaw)
		if map():
			place.y = maxf(map().floor_at(place), position.y - 1.0) + 0.05
		if _fits(place, HEIGHTS[0], RADIUS) and _is_way_free(position, place):
			return place
	var top: Vector3 = position + Vector3.UP * 1.25
	return top if _fits(top, HEIGHTS[0], RADIUS) and _is_way_free(position, top) else Vector3.INF


## No wall, fence or railing stands between two places, at the height of the chest.
func _is_way_free(from: Vector3, to: Vector3) -> bool:
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 0.15
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = BODY_MASK
	query.exclude = _parked_around(from)
	query.transform.origin = from + Vector3.UP * CHESTS[0]
	query.motion = to - from
	return get_world_3d().direct_space_state.cast_motion(query)[0] >= 1.0


## The vehicle one sits in may already be solid again.
func _parked_around(at: Vector3) -> Array[RID]:
	var found: Array[RID] = []
	var arena: Arena = get_parent() as Arena
	for vehicle: Vehicle in arena.vehicles if arena else ([] as Array[Vehicle]):
		if vehicle.position.distance_to(at) < 0.5:
			found.append(vehicle.solid())
	return found


## One number for the network: stance, plus 4 while aiming, 8 while driving and 16 times drop.
func posture() -> float:
	return float(stance + (4 if aiming else 0) + (8 if driving else 0) + (drop << DROP_BITS))


## What a posture from another device says about the way down.
static func drop_in(sent: float) -> Drop:
	return (clampi(int(sent), 0, ALL_BITS) >> DROP_BITS) as Drop


func is_dropping() -> bool:
	return drop != Drop.NONE


func set_drop(new_drop: Drop) -> void:
	if new_drop == drop:
		return
	drop = new_drop
	wants_jump = false
	_jump_wait = 0.0
	if drop != Drop.NONE:
		set_stance(Stance.STAND)
		aiming = false
		sprinting = false
	model.set_drop(drop)


## The host puts somebody on the ground who did not come down by themselves.
func put_down(at: Vector3) -> void:
	position = at
	_target = at
	velocity = Vector3.ZERO
	set_drop(Drop.NONE)


func _fits(feet: Vector3, height: float, radius: float) -> bool:
	var body: CapsuleShape3D = CapsuleShape3D.new()
	body.radius = radius
	body.height = height - 0.1
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = BODY_MASK
	query.transform.origin = feet + Vector3.UP * (height / 2.0 + 0.05)
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _fit_shape() -> void:
	_capsule.radius = DRIVE_RADIUS if driving else RADIUS
	_capsule.height = HEIGHTS[stance]
	_shape.position.y = HEIGHTS[stance] / 2.0


# --- Life ------------------------------------------------------------------------

## From is where the last shot came from.
func die(from: Vector3 = Vector3.INF) -> void:
	alive = false
	health = 0
	wish = Vector2.ZERO
	aiming = false
	healing = false
	sprinting = false
	if driving:
		set_driving(false)
	set_drop(Drop.NONE)
	model.set_alive(false, from)


func respawn(at: Transform3D) -> void:
	alive = true
	health = Referee.MAX_HEALTH
	set_driving(false)
	set_drop(Drop.NONE)
	spawn_point = at.origin
	position = at.origin
	_target = at.origin
	velocity = Vector3.ZERO
	yaw = at.basis.get_euler().y
	pitch = 0.0
	model.set_alive(true)


func apply_snapshot(values: PackedFloat32Array) -> void:
	_target = Vector3(values[0], values[1], values[2])
	yaw = values[3]
	pitch = values[4]
	_remote_grounded = values[5] > 0.5
	var bits: int = clampi(int(values[6]), 0, ALL_BITS)
	set_drop(drop_in(values[6]))
	aiming = bits & 4 != 0
	var seen: Stance = mini(bits & 3, Stance.PRONE) as Stance
	if seen != stance or driving != (bits & 8 != 0):
		stance = seen
		driving = bits & 8 != 0
		_fit_shape()


func _physics_process(delta: float) -> void:
	if role == Role.REMOTE:
		_follow_snapshot(delta)
	else:
		if is_dropping():
			airdrop.move(self, delta)
		elif driving:
			_drive(delta)
		else:
			_simulate(delta)
		_stay_in_the_world()
		_shown_velocity = velocity
		if drop != Drop.PLANE or airdrop.ready:
			Net.publish_state(id, PackedFloat32Array([
			position.x, position.y, position.z, yaw, pitch, float(_grounded()), posture()]))
	model.animate(_shown_velocity.rotated(Vector3.UP, -rotation.y), _grounded(), stance, driving, aiming, pitch,
			health)
	_make_noise(delta)


func _process(delta: float) -> void:
	_lag = 0.0 if driving or absf(_lag) < 0.002 else _lag * exp(-STEP_EASE * delta)
	model.position.y = _lag


## Metres to add to the height of the view, so that it glides over steps.
func step_lag() -> float:
	return _lag


## The map this fighter stands on; null outside a match.
func map() -> ArenaMap:
	var arena: Arena = get_parent() as Arena
	return arena.map if arena else null


func _stay_in_the_world() -> void:
	if position.y < FALL_LIMIT:
		position = spawn_point
		velocity = Vector3.ZERO
	elif map() and position.y < map().soil_at(position.x, position.z) - TOO_DEEP:
		position.y = map().soil_at(position.x, position.z) + 0.1
		velocity = Vector3.ZERO


## Metres the ground rises per metre in a direction.
func _climb(direction: Vector2) -> float:
	if not is_on_floor() or direction.is_zero_approx():
		return 0.0
	var normal: Vector3 = get_floor_normal()
	return -direction.normalized().dot(Vector2(normal.x, normal.z)) / normal.y


func _grounded() -> bool:
	if is_dropping():
		return false
	return _remote_grounded if role == Role.REMOTE else is_on_floor() or _stepping > 0.0


## Walking against a low edge lifts the body onto it. Only from the ground, never higher than
## STEP_UP, and only where one can stand.
func _step_up(wanted: Vector2) -> void:
	if stance == Stance.PRONE or not is_on_floor() or wanted.length() < 0.2:
		return
	var way: Vector3 = Vector3(wanted.x, 0.0, wanted.y).normalized()
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	if not test_move(global_transform, way * 0.08, hit) or hit.get_normal().y > cos(STEEPEST):
		return
	var into: Vector3 = Vector3(-hit.get_normal().x, 0.0, -hit.get_normal().z).normalized()
	if into.dot(way) < 0.2:
		return
	var probe: Vector3 = hit.get_position() + into * 0.06
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(probe.x, position.y + STEP_UP, probe.z), Vector3(probe.x, position.y, probe.z), BODY_MASK)
	var edge: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if edge.is_empty() or (edge["normal"] as Vector3).y < cos(STEEPEST):
		return
	var rise: Vector3 = Vector3.UP * ((edge["position"] as Vector3).y - position.y + 0.02)
	if rise.y < 0.04 or test_move(global_transform, rise) \
			or test_move(global_transform.translated(rise), into * STEP_REACH * 0.5):
		return
	position += rise
	_lag -= rise.y
	_stepping = STEP_REACH


func _simulate(delta: float) -> void:
	rotation.y = yaw
	var speed: float = move_speed * STANCE_SPEED[stance]
	if aiming:
		speed *= AIM_SPEED
	elif is_sprinting():
		speed *= SPRINT_SPEED
	if healing:
		speed *= HEAL_SPEED
	if wish.y > 0.3:
		speed *= BACK_SPEED
	elif absf(wish.x) > absf(wish.y):
		speed *= SIDE_SPEED
	_landing = move_toward(_landing, 0.0, delta)
	speed *= lerpf(1.0, LANDING_SPEED, _landing / LANDING_TIME)
	var wanted: Vector2 = wish.limit_length().rotated(-yaw) * speed
	wanted *= 1.0 - clampf(_climb(wanted) * CLIMB_COST, 0.0, CLIMB_LIMIT)
	var flat: Vector2 = Vector2(velocity.x, velocity.z)
	var change: float = air_control
	if is_on_floor():
		change = acceleration if wanted else braking
	flat = flat.move_toward(wanted, change * delta)
	velocity.x = flat.x
	velocity.z = flat.y
	_off_ground = 0.0 if is_on_floor() else _off_ground + delta
	_jump_wait = JUMP_GRACE if wants_jump else _jump_wait - delta
	wants_jump = false
	if _jump_wait <= 0.0:
		_step_up(wanted)
	if _jump_wait > 0.0 and _off_ground < JUMP_GRACE:
		_stepping = 0.0
		velocity.y = jump_speed
		_jump_wait = 0.0
		_off_ground = JUMP_GRACE
		jumped.emit()
	elif is_on_floor() or _stepping > 0.0:
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	var before: Vector3 = position
	var stood: bool = is_on_floor()
	move_and_slide()
	var moved: float = Vector2(position.x - before.x, position.z - before.z).length()
	if _stepping > 0.0:
		_off_ground = 0.0
		_stepping = _stepping - moved if moved > 0.2 * delta else 0.0
		apply_floor_snap()
		if is_on_floor():
			_stepping = 0.0
	elif stood and is_on_floor() and before.y - position.y > moved + 0.05:
		_lag += before.y - position.y # Down a step.
	# Caught between steep rocks: neither standing nor falling. A jump gets out.
	_wedged = _wedged + delta if not is_on_floor() and get_real_velocity().length() < 0.4 else 0.0
	if _wedged > WEDGED:
		velocity.y = 0.0
		_off_ground = 0.0


func _drive(delta: float) -> void:
	var wanted: float = -wish.y * drive_speed * (1.0 if wish.y < 0.0 else 0.5)
	wanted *= 1.0 - clampf(_climb(Vector2(0.0, signf(wish.y)).rotated(-yaw)), 0.0, CLIMB_LIMIT * 1.5)
	_throttle = move_toward(_throttle, wanted, drive_acceleration * delta)
	yaw = wrapf(yaw - wish.x * drive_turn * delta * clampf(_throttle / 4.0, -1.0, 1.0), -PI, PI)
	rotation.y = yaw
	var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, yaw)
	velocity = ahead * _throttle + Vector3.UP * (0.0 if is_on_floor() else velocity.y - gravity * delta)
	move_and_slide()
	_throttle = velocity.dot(ahead) # A wall takes the speed away.


func _follow_snapshot(delta: float) -> void:
	# Frame-rate independent easing hides the gap between snapshots.
	var weight: float = 1.0 - exp(-remote_smoothing * delta)
	if position.distance_to(_target) > (SNAP_FALLING if is_dropping() else SNAP_DISTANCE):
		position = _target # A respawn, not a walk.
	var before: Vector3 = position
	position = position.lerp(_target, weight)
	rotation.y = lerp_angle(rotation.y, yaw, weight)
	_shown_velocity = _shown_velocity.lerp((position - before) / delta, 0.3)


## Works from what is visible, so remote players and bots are heard as well.
func _make_noise(delta: float) -> void:
	var grounded: bool = _grounded()
	if grounded and not _was_grounded and alive:
		_landing = LANDING_TIME
		landed.emit()
	_was_grounded = grounded
	if not grounded or not alive or driving or stance == Stance.PRONE:
		return
	var speed: float = Vector2(_shown_velocity.x, _shown_velocity.z).length()
	_walked += speed * delta
	if speed > 0.8 and _walked > STEP_LENGTH * (0.7 if stance == Stance.CROUCH else 1.0):
		_walked = 0.0
		stepped.emit(0.25 if stance == Stance.CROUCH else clampf(speed / move_speed, 0.4, 1.4))


func _add_name_tag(info: PlayerInfo) -> void:
	var tag: Label3D = Label3D.new()
	tag.text = info.name
	tag.font_size = 32
	tag.outline_size = 9
	# The same size on the screen from near and far, so it never covers its owner.
	tag.fixed_size = true
	tag.pixel_size = 0.0009
	tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = info.look.tag_color()
	tag.position.y = 2.0
	tag.hide()
	add_child(tag)
	_tag = tag


func set_tag_color(tint: Color) -> void:
	if _tag:
		_tag.modulate = tint


## Nobody carries a name around when lying dead, or on this device's own body.
func show_name(yes: bool) -> void:
	if _tag:
		_tag.visible = yes and alive
