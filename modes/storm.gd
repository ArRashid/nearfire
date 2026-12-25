class_name Storm
extends Node3D
## What the storm looks and sounds like: a wall of cloud around the safe circle; behind it
## thick fog, rain and lightning. It only shows; the mode decides who is hurt.

const HEIGHT: float = 26.0
## Above the highest ground on maps with hills.
const HEIGHT_HILLS: float = 62.0
const WALL_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform float flash = 0.0;
uniform float around = 100.0;
uniform float tall = 1.0;
uniform float clear = 1.0;
void fragment() {
	vec2 at = vec2(UV.x * around / 14.0, UV.y * 1.6 * tall);
	float a = texture(clouds, at + vec2(TIME * 0.05, TIME * 0.03)).r;
	float b = texture(clouds, at * 1.7 - vec2(TIME * 0.08, -TIME * 0.05)).r;
	float cloud = smoothstep(0.35, 1.0, a + b * 0.5);
	ALBEDO = mix(vec3(0.13, 0.13, 0.15), vec3(0.44, 0.45, 0.49), cloud) + flash;
	ALPHA = mix(0.42, 0.85, cloud) * smoothstep(0.0, 0.35, UV.y) * clear;
}
"""
const STORM_DENSITY: float = 0.17
const STORM_LIGHT: float = 0.5
## Metres one can see in the storm on maps with clear air.
const STORM_SIGHT: float = 20.0
## How much of the sky the clouds hide.
const CALM_SKY: float = 0.15
## Metres around the edge over which calm turns into storm.
const EDGE: float = 3.0
const FLASH_FADE: float = 3.5

var mode: BattleRoyale
var arena: Arena

var _wall: MeshInstance3D = MeshInstance3D.new()
var _paint: ShaderMaterial = ShaderMaterial.new()
var _rain: CPUParticles3D = CPUParticles3D.new()
var _sound: AudioStreamPlayer = AudioStreamPlayer.new()
var _inside: float = 0.0
var _flash: float = 0.0
var _next_flash: float = 4.0
var _height: float = HEIGHT


func _ready() -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.012
	var clouds: NoiseTexture2D = NoiseTexture2D.new()
	clouds.seamless = true
	clouds.width = 256
	clouds.height = 256
	clouds.noise = noise
	var shader: Shader = Shader.new()
	shader.code = WALL_SHADER
	_paint.shader = shader
	_paint.set_shader_parameter("clouds", clouds)
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	if arena.map is HillMap:
		_height = HEIGHT_HILLS
	tube.height = _height
	_paint.set_shader_parameter("tall", _height / HEIGHT)
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 64
	tube.rings = 1
	_wall.mesh = tube
	_wall.material_override = _paint
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	_make_rain()
	var loop: AudioStreamOggVorbis = preload("res://assets/sounds/storm.ogg").duplicate()
	loop.loop = true
	_sound.stream = loop
	_sound.bus = &"Effects"
	_sound.volume_db = -60.0
	add_child(_sound)
	_sound.play()
	_show_weather()


func _make_rain() -> void:
	var drop: BoxMesh = BoxMesh.new()
	drop.size = Vector3(0.012, 0.5, 0.012)
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = WorldStyle.RAIN
	drop.material = paint
	_rain.mesh = drop
	_rain.amount = 260
	_rain.lifetime = 0.6
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(9.0, 0.5, 9.0)
	_rain.direction = Vector3(0.15, -1.0, 0.0)
	_rain.spread = 2.0
	_rain.initial_velocity_min = 16.0
	_rain.initial_velocity_max = 20.0
	_rain.emitting = false
	add_child(_rain)


func _process(delta: float) -> void:
	if arena.controller == null:
		return
	mode.show(delta)
	var eye: Vector3 = get_viewport().get_camera_3d().global_position
	var deep: float = mode.depth(eye)
	_inside = lerpf(_inside, clampf(deep / EDGE + 0.5, 0.0, 1.0), 1.0 - exp(-5.0 * delta))
	_rain.position = eye + Vector3.UP * 7.0
	_rain.emitting = _inside > 0.3
	# Audible from 15 metres away, loud inside.
	_sound.volume_db = lerpf(-34.0, -5.0, clampf((deep + 15.0) / 17.0, 0.0, 1.0))
	_next_flash -= delta
	if _next_flash <= 0.0:
		_next_flash = randf_range(3.0, 9.0)
		_flash = 1.0
	_flash = move_toward(_flash, 0.0, delta * FLASH_FADE)
	var circle: Vector3 = mode.zone()
	_wall.visible = circle.z > 0.1
	_wall.position = Vector3(circle.x, _height / 2.0 - 0.5, circle.y)
	_wall.scale = Vector3(maxf(circle.z, 0.1), 1.0, maxf(circle.z, 0.1))
	_paint.set_shader_parameter("around", TAU * circle.z)
	_paint.set_shader_parameter("flash", _flash * 0.35)
	# From deep inside, the other side of the wall is lost in the fog.
	# Outside the map there is nothing to show yet.
	_paint.set_shader_parameter("clear", (1.0 - smoothstep(EDGE, EDGE * 5.0, deep))
			* (1.0 - smoothstep(arena.map.half * 1.05, arena.map.half * 1.4, circle.z)))
	_show_weather()


func _show_weather() -> void:
	var world: Environment = arena.map.environment
	var color: Color = (WorldStyle.MOODS[arena.map.mood][4] as Color).lerp(WorldStyle.STORM_FOG, _inside).lightened(_flash * 0.5 * _inside)
	world.fog_sky_affect = lerpf(CALM_SKY, 1.0, _inside)
	world.fog_light_color = color
	var clear: Vector3 = arena.map.far_haze
	if clear.x > 0.0: # Clear air for long shots; the haze starts behind them.
		world.fog_mode = Environment.FOG_MODE_DEPTH
		world.fog_depth_curve = 1.0
		world.fog_depth_begin = lerpf(clear.x, 0.0, _inside)
		world.fog_depth_end = lerpf(clear.y, STORM_SIGHT, sqrt(_inside))
		world.fog_density = lerpf(clear.z, 1.0, _inside)
	else:
		world.fog_density = lerpf(arena.map.haze, STORM_DENSITY, _inside)
	world.ambient_light_energy = lerpf(WorldStyle.MOODS[arena.map.mood][5], STORM_LIGHT, _inside) + _flash * (0.15 + _inside)
