class_name Vehicle
extends Node3D
## An open jeep. While driven it simply follows its driver, whose movement is already
## shared over the network; parked, it is a solid object.

## Radius that bots keep clear of a parked jeep.
const CLEARANCE: float = 2.0
const WHEEL_RADIUS: float = 0.36
## Between the front and the rear axle.
const WHEELBASE: float = 2.0
const MAX_STEER: float = 0.55
## Radians the body leans per m/s² while braking, speeding up and cornering.
const LEAN: float = 0.006
const MAX_LEAN: float = 0.05
## Half the distance between the left and the right wheels.
const HALF_TRACK: float = 0.75
## On large maps.
const FAR_DETAIL: float = 0.4
const SEEN_FROM: float = 140.0

var driver: Fighter
var speed: float = 0.0

var _model: Node3D = (preload("res://assets/world/jeep.glb") as PackedScene).instantiate()
var _wheels: Array[Node3D] = []
var _shape: CollisionShape3D = CollisionShape3D.new()
var _engine: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
var _starter: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
var _rolled: float = 0.0
var _steer: float = 0.0
var _lean: Vector2 = Vector2.ZERO

@onready var _body: Node3D = _model.find_child("Body", true, false)


func _ready() -> void:
	add_child(_model)
	for wheel: String in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		_wheels.append(_model.find_child(wheel, true, false))
	var body: StaticBody3D = StaticBody3D.new()
	body.set_meta(&"surface", &"metal")
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.6, 1.2, 3.2)
	_shape.shape = box
	_shape.position = Vector3(0.0, 0.6, 0.2)
	body.add_child(_shape)
	add_child(body)
	var sound: AudioStreamOggVorbis = preload("res://assets/audio/engine.ogg").duplicate()
	sound.loop = true
	_engine.stream = sound
	_starter.stream = preload("res://assets/audio/engine_start.ogg")
	for player: AudioStreamPlayer3D in [_engine, _starter]:
		player.bus = &"Effects"
		player.volume_db = -9.0
		player.unit_size = 9.0
		add_child(player)
	_lie_on_ground(1.0)
	if _map() and not is_inf(_map().patch):
		for mesh: GeometryInstance3D in _model.find_children("*", "GeometryInstance3D", true, false):
			mesh.lod_bias = FAR_DETAIL
			mesh.visibility_range_end = SEEN_FROM
			if mesh.name.begins_with("Wheel"): # The body above throws the shadow.
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## What bodies bump into while it is parked.
func solid() -> RID:
	return (_shape.get_parent() as StaticBody3D).get_rid()


func set_driver(fighter: Fighter, at: Vector3, yaw: float) -> void:
	if fighter and driver == null:
		_starter.play()
	if is_instance_valid(driver) and driver != fighter:
		driver.model.rotation = Vector3.ZERO
	driver = fighter
	position = at
	rotation.y = yaw
	if fighter == null and _map():
		position.y = _map().floor_at(at)
	_lie_on_ground(1.0)
	speed = 0.0
	_shape.set_deferred(&"disabled", fighter != null)
	_engine.playing = fighter != null


func _map() -> ArenaMap:
	var arena: Arena = get_parent() as Arena
	return arena.map if arena else null


## All wheels follow the ground. Weight is how much of the way there, from 0 to 1.
func _lie_on_ground(weight: float) -> void:
	var map: ArenaMap = _map()
	if map == null:
		return
	var turned: Basis = Basis(Vector3.UP, rotation.y)
	var height: Callable = func(offset: Vector3) -> float:
		var at: Vector3 = position + turned * offset
		return map.floor_at(at)
	var along: float = height.call(Vector3.FORWARD * WHEELBASE / 2.0) - height.call(Vector3.BACK * WHEELBASE / 2.0)
	var across: float = height.call(Vector3.RIGHT * HALF_TRACK) - height.call(Vector3.LEFT * HALF_TRACK)
	rotation.x = lerp_angle(rotation.x, atan2(along, WHEELBASE), weight)
	rotation.z = lerp_angle(rotation.z, atan2(across, HALF_TRACK * 2.0), weight)
	if driver: # The seat takes its passenger along.
		driver.model.basis = turned.inverse() * basis


func _physics_process(delta: float) -> void:
	var pull: float = 0.0
	var turned: float = 0.0
	if driver:
		var moved: Vector3 = driver.position - position
		var before: float = speed
		speed = lerpf(speed, -moved.dot(global_basis.z) / delta, 0.3)
		pull = (speed - before) / delta
		turned = angle_difference(rotation.y, driver.rotation.y) / delta
		position = driver.position
		rotation.y = driver.rotation.y
		_lie_on_ground(1.0 - exp(-10.0 * delta))
		_engine.pitch_scale = 0.75 + clampf(absf(speed) / 12.0, 0.0, 1.0) * 0.75
	else:
		speed = 0.0
	_rolled = wrapf(_rolled - speed * delta / WHEEL_RADIUS, -PI, PI)
	var steer: float = atan(turned * WHEELBASE / speed) if absf(speed) > 0.5 else 0.0
	_steer = lerpf(_steer, clampf(steer, -MAX_STEER, MAX_STEER), 1.0 - exp(-10.0 * delta))
	for i: int in 4:
		_wheels[i].rotation = Vector3(_rolled, _steer if i < 2 else 0.0, 0.0)
	var lean: Vector2 = Vector2(pull, turned * speed) * LEAN
	_lean = _lean.lerp(lean.clampf(-MAX_LEAN, MAX_LEAN), 1.0 - exp(-6.0 * delta))
	_body.rotation = Vector3(_lean.x, 0.0, -_lean.y)
