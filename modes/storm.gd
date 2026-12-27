class_name Storm
extends Node3D
## What the storm looks and sounds like: a front of dark clouds around the safe circle with dust
## at its foot; behind it no sun, thick fog, rain and lightning. It only shows; the mode
## decides who is hurt.

const HEIGHT: float = 34.0
## Above the highest ground on maps with hills.
const HEIGHT_HILLS: float = 74.0
const STORM_DENSITY: float = 0.17
const STORM_LIGHT: float = 0.5
## Part of the sunlight that comes through the clouds.
const STORM_SUN: float = 0.12
## Metres one can see in the storm on maps with clear air.
const STORM_SIGHT: float = 20.0
## How much of the sky the clouds hide.
const CALM_SKY: float = 0.15
## Metres around the edge over which calm turns into storm.
const EDGE: float = 3.0
## Metres one picture of clouds covers along the front.
const CLOUD_SIZE: float = 48.0
## How fast the clouds roll while the front stands, and while it moves.
const ROLL_CALM: float = 1.0
const ROLL_MOVING: float = 2.4
## Metres from the front within which its dust is drawn, and along how much of it.
const DUST_NEAR: float = 45.0
const DUST_WIDE: float = 26.0
const DUST_SPOTS: int = 26
const BOLT_WAIT: Vector2 = Vector2(4.0, 11.0)
const BOLT_AWAY: Vector2 = Vector2(35.0, 80.0)
const BOLT_TIME: float = 0.7
const THUNDERS: int = 2
const ROOF_HEIGHT: float = 12.0
## Metres above the ground from which the air gets clearer, up to thrice at the second one: from
## a plane one wants to see the land.
const CLEAR_FROM: Vector2 = Vector2(18.0, 70.0)
const ABOVE_IT: float = 60.0
const WIND: Vector3 = Vector3(0.94, -0.05, 0.34)

var mode: BattleRoyale
var arena: Arena

var _front: MeshInstance3D
var _paint: ShaderMaterial
var _sky: MeshInstance3D = StormParts.sky()
var _rain: Array[MeshInstance3D] = [StormParts.rain(2.2, 170.0, 0.3, 5.5), StormParts.rain(6.0, 520.0, 0.2, 4.2)]
var _dust: CPUParticles3D
var _debris: CPUParticles3D
var _bolt: MeshInstance3D = StormParts.bolt()
var _sound: AudioStreamPlayer = AudioStreamPlayer.new()
var _thunder: Array[AudioStreamPlayer] = []
var _sun: DirectionalLight3D
var _sunlight: float = 1.0
var _inside: float = 0.0
var _roll: float = 0.0
var _hurry: float = ROLL_CALM
var _flash: float = 0.0
## Seconds since the last bolt.
var _bolt_age: float = BOLT_TIME
var _next_bolt: float = 5.0
var _dust_clock: float = 0.0
## 1 under the open sky, 0 under a roof.
var _open: float = 1.0
var _roof: bool = false
var _roof_clock: float = 0.0
var _height: float = HEIGHT


func _ready() -> void:
	if arena.map is HillMap:
		_height = HEIGHT_HILLS
	_front = StormParts.front(_height)
	_paint = _front.material_override
	var plain: bool = Settings.quality == Settings.Quality.LOW
	_dust = StormParts.dust(16 if plain else 44)
	_debris = StormParts.debris(8 if plain else 22)
	_debris.direction = WIND
	for part: Node3D in [_front, _sky, _rain[0], _rain[1], _dust, _debris, _bolt]:
		add_child(part)
	for light: DirectionalLight3D in arena.map.find_children("*", "DirectionalLight3D", true, false):
		_sun = light
		_sunlight = light.light_energy
	_dress()
	_sound.stream = _loop(preload("res://assets/audio/rain.ogg"))
	_sound.volume_db = -60.0
	_sound.bus = &"Effects"
	add_child(_sound)
	_sound.play()
	for i: int in THUNDERS:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.stream = preload("res://assets/audio/thunder.ogg")
		player.bus = &"Effects"
		add_child(player)
		_thunder.append(player)
	_show_weather()


## The storm carries a little of the colour of the land: brown over the desert.
func _dress() -> void:
	var land: Color = WorldStyle.MOODS[arena.map.mood][4]
	_paint.set_shader_parameter(&"dark", WorldStyle.STORM_DARK.lerp(land.darkened(0.7), 0.35))
	_paint.set_shader_parameter(&"light", WorldStyle.STORM_LIT.lerp(land, 0.3))
	_paint.set_shader_parameter(&"haze", land)
	_paint.set_shader_parameter(&"sun", _sun.global_basis.z if _sun else Vector3.UP)
	_dust.color = WorldStyle.DUST.lerp(WorldStyle.STORM_LIT, 0.45).lerp(land, 0.2)
	var coat: ShaderMaterial = _sky.material_override
	coat.set_shader_parameter(&"dark", WorldStyle.STORM_DARK)


static func _loop(sound: AudioStreamOggVorbis) -> AudioStreamOggVorbis:
	var loop: AudioStreamOggVorbis = sound.duplicate()
	loop.loop = true
	return loop


func _process(delta: float) -> void:
	if arena.controller == null:
		return
	mode.show(delta)
	var eye: Vector3 = get_viewport().get_camera_3d().global_position
	var deep: float = mode.depth(eye)
	if arena.controller.viewed.is_dropping(): # The plane comes from outside, above all weather.
		deep = minf(deep, -ABOVE_IT)
	_inside = lerpf(_inside, clampf(deep / EDGE + 0.5, 0.0, 1.0), 1.0 - exp(-5.0 * delta))
	_hurry = lerpf(_hurry, ROLL_MOVING if mode.is_closing() else ROLL_CALM, 1.0 - exp(-1.5 * delta))
	_roll += delta * _hurry
	# Audible from 25 metres away, loud inside.
	_sound.volume_db = lerpf(-38.0, -7.0, sqrt(clampf((deep + 25.0) / 27.0, 0.0, 1.0)))
	_show_bolt(delta, eye, deep)
	_show_front(deep)
	_show_dust(delta, eye, deep)
	_look_for_roof(delta, eye)
	var wet: float = _inside * _open
	for tube: MeshInstance3D in _rain:
		tube.visible = wet > 0.02 and (tube == _rain[0] or Settings.quality != Settings.Quality.LOW)
		tube.position = eye
		(tube.material_override as ShaderMaterial).set_shader_parameter(&"strength", wet)
	((_dust.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color.WHITE.darkened(_inside * 0.6)
	_debris.emitting = deep > -8.0 and not _roof
	_debris.position = eye - WIND * 5.0
	_show_weather()


func _show_front(deep: float) -> void:
	var circle: Vector3 = mode.zone()
	_front.visible = circle.z > 0.1
	if not _front.visible:
		return
	_front.position = Vector3(circle.x, _height / 2.0 - 1.0, circle.y)
	_front.scale = Vector3(circle.z, 1.0, circle.z)
	_paint.set_shader_parameter(&"radius", circle.z)
	_paint.set_shader_parameter(&"turns", maxf(roundf(TAU * minf(mode.from_zone.z, 400.0) / CLOUD_SIZE), 3.0))
	_paint.set_shader_parameter(&"roll", _roll)
	_paint.set_shader_parameter(&"flash", _flash)
	# From deep inside, the other side of the front is lost in the fog.
	# Outside the map there is nothing to show yet.
	_paint.set_shader_parameter(&"clear", (1.0 - smoothstep(EDGE, EDGE * 5.0, deep))
			* (1.0 - smoothstep(arena.map.half * 1.05, arena.map.half * 1.4, circle.z)))


## No rain inside houses.
func _look_for_roof(delta: float, eye: Vector3) -> void:
	_roof_clock -= delta
	if _roof_clock <= 0.0:
		_roof_clock = 0.2
		var up: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye + Vector3.UP * ROOF_HEIGHT, 1)
		_roof = _inside > 0.02 and not get_world_3d().direct_space_state.intersect_ray(up).is_empty()
	_open = move_toward(_open, 0.0 if _roof else 1.0, delta * 4.0)


## Puffs along the part of the edge that is closest to the eye.
func _show_dust(delta: float, eye: Vector3, deep: float) -> void:
	var circle: Vector3 = mode.zone()
	_dust.emitting = absf(deep) < DUST_NEAR and circle.z > 1.0 and circle.z < arena.map.half * 1.3
	_dust.speed_scale = 0.8 + 0.3 * _hurry
	_dust_clock -= delta
	if not _dust.emitting or _dust_clock > 0.0:
		return
	_dust_clock = 0.4
	var middle: float = Vector2(eye.x - circle.x, eye.z - circle.y).angle()
	var reach: float = minf(DUST_WIDE / circle.z, PI)
	var spots: PackedVector3Array = []
	for i: int in DUST_SPOTS:
		var side: Vector2 = Vector2.from_angle(middle + randf_range(-reach, reach)) * (circle.z + randf_range(-0.5, 2.5))
		spots.append(arena.map.on_ground(Vector3(circle.x + side.x, 0.0, circle.y + side.y)) + Vector3.UP * 0.9)
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_dust.emission_points = spots


# --- Lightning ---------------------------------------------------------------------

func _show_bolt(delta: float, eye: Vector3, deep: float) -> void:
	_next_bolt -= delta
	_bolt_age += delta
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(BOLT_WAIT.x, BOLT_WAIT.y)
		_strike(eye, deep)
	# One strike flickers three times.
	var beat: float = 0.35 + 0.65 * absf(cos(_bolt_age * 21.0))
	_flash = beat * exp(-_bolt_age * 4.5) if _bolt_age < BOLT_TIME else 0.0
	_bolt.visible = _flash > 0.02
	(_bolt.material_override as StandardMaterial3D).albedo_color = Color(1.0, 1.0, 1.0, minf(_flash * 1.6, 1.0))


## Somewhere in the storm, rather in front of the eye than behind it.
func _strike(eye: Vector3, deep: float) -> void:
	var circle: Vector3 = mode.zone()
	if circle.z > arena.map.half * 1.3:
		return
	var ahead: Vector3 = -get_viewport().get_camera_3d().global_basis.z
	var way: Vector2 = Vector2(ahead.x, ahead.z).normalized().rotated(randf_range(-0.9, 0.9))
	var at: Vector2 = Vector2(eye.x, eye.z) + way * randf_range(BOLT_AWAY.x, BOLT_AWAY.y)
	var out: Vector2 = at - Vector2(circle.x, circle.y)
	if out.length() < circle.z + 4.0: # Never inside the safe circle.
		out = (out.normalized() if out.length() > 0.1 else way) * (circle.z + randf_range(4.0, 20.0))
		at = Vector2(circle.x, circle.y) + out
	var ground: Vector3 = arena.map.on_ground(Vector3(at.x, 0.0, at.y))
	var top: Vector3 = Vector3(at.x + randf_range(-9.0, 9.0), _height * 0.9, at.y + randf_range(-9.0, 9.0))
	_bolt.mesh = StormParts.bolt_mesh(top, ground, eye)
	_bolt_age = 0.0
	# As the tube counts: from +z towards +x.
	_paint.set_shader_parameter(&"strike", fposmod(atan2(out.x, out.y) / TAU, 1.0))
	var far: float = eye.distance_to(ground)
	var player: AudioStreamPlayer = _thunder.pop_front()
	_thunder.append(player)
	player.volume_db = -5.0 - far * 0.09 - clampf(-deep, 0.0, 60.0) * 0.12
	player.pitch_scale = randf_range(0.85, 1.12)
	get_tree().create_timer(far / 340.0 * 2.0).timeout.connect(func() -> void:
		if is_instance_valid(player) and player.is_inside_tree():
			player.play())


func _show_weather() -> void:
	var world: Environment = arena.map.environment
	var look: Array = WorldStyle.MOODS[arena.map.mood]
	var calm: Color = look[4]
	var fog: Color = WorldStyle.STORM_FOG.lerp(calm.darkened(0.55), 0.3)
	var color: Color = calm.lerp(fog, _inside).lightened(_flash * 0.3 * _inside)
	world.fog_sky_affect = lerpf(CALM_SKY, 1.0, _inside)
	world.fog_light_color = color
	var clear: Vector3 = arena.map.far_haze
	var eye: Vector3 = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else Vector3.ZERO
	var above: float = 1.0 + 2.0 * smoothstep(CLEAR_FROM.x, CLEAR_FROM.y, eye.y - arena.map.soil_at(eye.x, eye.z))
	if clear.x > 0.0: # Clear air for long shots; the haze starts behind them.
		world.fog_mode = Environment.FOG_MODE_DEPTH
		world.fog_depth_curve = 1.0
		world.fog_depth_begin = lerpf(clear.x * above, 0.0, _inside)
		world.fog_depth_end = lerpf(clear.y * above, STORM_SIGHT, sqrt(_inside))
		world.fog_density = lerpf(clear.z, 1.0, _inside)
	else:
		world.fog_density = lerpf(arena.map.haze / above, STORM_DENSITY, _inside)
	world.ambient_light_energy = lerpf(look[5], STORM_LIGHT, _inside) + _flash * (0.1 + _inside * 0.9)
	if _sun:
		_sun.light_energy = _sunlight * lerpf(1.0, STORM_SUN, _inside)
	var coat: ShaderMaterial = _sky.material_override
	_sky.visible = _inside > 0.01
	coat.set_shader_parameter(&"cover", _inside)
	coat.set_shader_parameter(&"fog", color)
	coat.set_shader_parameter(&"roll", _roll)
	coat.set_shader_parameter(&"flash", _flash)
