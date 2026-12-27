class_name PointFlag
extends Node3D
## A pole with the flag of whoever holds the place, and a line on the ground around it. The flag
## goes down while a point is being lost, and up while it is being taken.

const POLE: String = "res://assets/world/flag_pole.glb"
const SOUND: String = "res://assets/audio/point_taken.wav"
const POLE_HEIGHT: float = 4.0
const POLE_RADIUS: float = 0.045
## Room that bots leave around the pole.
const CLEARANCE: float = 0.5
const CLOTH: Vector2 = Vector2(1.5, 0.95)
## Height of the middle of the cloth when it is up and when it is down.
const TOP: float = 3.33
const LOW: float = 1.35
## The flag follows the real state this fast.
const HOIST: float = 5.0
## The wind is the same everywhere; the pulley of the pole is on that side too.
const WIND: float = 0.6
const LINE_WIDTH: float = 0.1
## Above pavements and floors.
const LINE_HEIGHT: float = 0.075
const LINE_ALPHA: float = 0.5
## The cloth hangs from the left edge; folds run along it and get wider to the free end.
const CLOTH_SHADER: String = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform vec3 dye : source_color = vec3(0.6);
uniform float gust = 0.0;
varying float fold;
float lift(vec2 at) {
	float free = at.x * (0.35 + 0.65 * at.x);
	return free * (0.13 * sin(at.x * 7.5 - TIME * 5.2 + at.y * 1.4 + gust)
			+ 0.05 * sin(at.x * 15.0 - TIME * 8.3 - at.y * 3.0 + gust * 2.0));
}
void vertex() {
	float here = lift(UV);
	float along = (lift(UV + vec2(0.02, 0.0)) - here) / 0.03;
	float down = (lift(UV + vec2(0.0, 0.02)) - here) / 0.019;
	VERTEX.z += here;
	VERTEX.y -= UV.x * UV.x * (0.13 + 0.03 * sin(TIME * 2.1 + gust));
	NORMAL = normalize(vec3(-along, down, 1.0));
	fold = along;
}
void fragment() {
	float weave = 0.94 + 0.06 * sin(UV.x * 420.0) * sin(UV.y * 270.0);
	float hem = smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.97, UV.y) * smoothstep(1.0, 0.98, UV.x);
	ALBEDO = dye * weave * mix(0.72, 1.0, hem) * (0.86 - 0.42 * clamp(fold, -1.0, 1.0));
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	BACKLIGHT = dye * 0.3;
	EMISSION = dye * 0.22; // Thin cloth is never quite dark, also under trees.
}
"""

static var _cloth_shader: Shader

var radius: float = 4.0

var _cloth: MeshInstance3D = MeshInstance3D.new()
var _dye: ShaderMaterial = ShaderMaterial.new()
var _line: StandardMaterial3D = StandardMaterial3D.new()
var _sound: AudioStreamPlayer
var _height: float = LOW
var _wanted: float = LOW


func _ready() -> void:
	_add_pole()
	_add_cloth()
	_add_line()
	if ResourceLoader.exists(SOUND):
		_sound = AudioStreamPlayer.new()
		_sound.stream = load(SOUND)
		_sound.bus = &"Effects"
		add_child(_sound)
	show_state(-1, -1, 0.0)


func _process(delta: float) -> void:
	_height = lerpf(_height, _wanted, 1.0 - exp(-HOIST * delta))
	_cloth.position.y = _height


## Teams, or -1 for none; see Domination.Point.
func show_state(owner_team: int, taker: int, progress: float) -> void:
	var team: int = owner_team if owner_team >= 0 else taker
	var share: float = 0.0
	if owner_team >= 0:
		share = 1.0 - progress if taker >= 0 else 1.0
	elif taker >= 0:
		share = progress
	_wanted = lerpf(LOW, TOP, share)
	var color: Color = WorldStyle.TEAM_CLOTH[team] if team >= 0 else WorldStyle.NO_TEAM_CLOTH
	_dye.set_shader_parameter("dye", color)
	var paint: Color = UiTheme.TEAM_COLORS[owner_team] if owner_team >= 0 else UiTheme.NEUTRAL
	_line.albedo_color = Color(paint, LINE_ALPHA)


## Sounds the signal, lower for bad news. False while there is no such sound.
func ring(good: bool) -> bool:
	if _sound == null:
		return false
	_sound.pitch_scale = 1.0 if good else 0.75
	_sound.volume_db = -4.0
	_sound.play()
	return true


func _add_pole() -> void:
	if ResourceLoader.exists(POLE):
		var model: Node3D = (load(POLE) as PackedScene).instantiate()
		model.rotation.y = WIND
		add_child(model)
	else:
		var tube: CylinderMesh = CylinderMesh.new()
		tube.top_radius = POLE_RADIUS * 0.7
		tube.bottom_radius = POLE_RADIUS
		tube.height = POLE_HEIGHT
		tube.radial_segments = 12
		tube.material = WorldStyle.surface(&"metal", true)
		var pole: MeshInstance3D = MeshInstance3D.new()
		pole.mesh = tube
		pole.position.y = POLE_HEIGHT / 2.0
		add_child(pole)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var body: CylinderShape3D = CylinderShape3D.new()
	body.radius = POLE_RADIUS * 1.5
	body.height = POLE_HEIGHT
	shape.shape = body
	shape.position.y = POLE_HEIGHT / 2.0
	var solid: StaticBody3D = StaticBody3D.new()
	solid.set_meta(&"surface", &"metal")
	solid.add_child(shape)
	add_child(solid)


func _add_cloth() -> void:
	if _cloth_shader == null:
		_cloth_shader = Shader.new()
		_cloth_shader.code = CLOTH_SHADER
	_dye.shader = _cloth_shader
	_dye.set_shader_parameter("gust", position.x * 1.7 + position.z)
	var sheet: PlaneMesh = PlaneMesh.new()
	sheet.orientation = PlaneMesh.FACE_Z
	sheet.size = CLOTH
	sheet.subdivide_width = 18
	sheet.subdivide_depth = 6
	sheet.center_offset = Vector3(CLOTH.x / 2.0 + POLE_RADIUS, 0.0, 0.0)
	sheet.material = _dye
	_cloth.mesh = sheet
	_cloth.extra_cull_margin = 0.5
	_cloth.rotation.y = WIND
	add_child(_cloth)


func _add_line() -> void:
	const PARTS: int = 72
	var corners: PackedVector3Array = []
	for i: int in PARTS + 1:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / PARTS)
		corners.append(way * radius)
		corners.append(way * (radius - LINE_WIDTH))
	var normals: PackedVector3Array = []
	normals.resize(corners.size())
	normals.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	_line.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line.cull_mode = BaseMaterial3D.CULL_DISABLED
	_line.roughness = 0.95
	var line: MeshInstance3D = MeshInstance3D.new()
	line.mesh = mesh
	line.material_override = _line
	line.position.y = LINE_HEIGHT
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
