class_name WorldStyle
## The game's look in one place: photographed surfaces, a real sky, late afternoon sun.

const STORM_FOG: Color = Color("4a4d57")
const STORM_DARK: Color = Color("2b2e35")
const STORM_LIT: Color = Color("868a94")
## Lightning.
const BOLT: Color = Color("dfe6ff")
const RAIN: Color = Color(0.8, 0.85, 0.92, 0.35)
const AMBIENT: Color = Color("8f8a80")
const LAMP: Color = Color("ffe6c0")
const DUST: Color = Color("a39a89")
const STONE_DUST: Color = Color("cfc8ba")
const EARTH: Color = Color("6b5b45")
const SPARK: Color = Color("ffc46b")
const FLASH: Color = Color("ffd9a0")
const SMOKE: Color = Color("3a3734")
const FIRE: Color = Color("f07a1e")
const BLOOD: Color = Color("5a1410")
const BLOOD_MIST: Color = Color("86201a")
## The lamp on the bomb, and paint sprayed on the ground.
const BOMB_LAMP: Color = Color("ff2a1c")
const SPRAY: Color = Color(0.93, 0.9, 0.82, 0.55)
const SPLINTER: Color = Color("a08560")
## The thin line of air a bullet leaves.
const TRAIL: Color = Color("e6e2d8")
const GRASS_TINT: Color = Color(0.67, 0.74, 0.55)
## sky, colour of the sun, its strength, its direction in degrees, haze, share of light from
## the sky, and how bright the sky itself is.
const MOODS: Dictionary[StringName, Array] = {
	&"day": ["sky", Color("ffecca"), 2.3, Vector3(-40.0, 38.0, 0.0), Color("aebccb"), 0.8, 1.0],
	&"desert": ["sky_desert", Color("ffdfae"), 2.35, Vector3(-38.0, 52.0, 0.0), Color("cdbb9d"), 0.8, 1.0],
	&"city": ["sky", Color("ffedd0"), 2.15, Vector3(-46.0, 24.0, 0.0), Color("a9b4c2"), 0.85, 1.0],
	&"dusk": ["sky_dusk", Color("ff9a52"), 2.6, Vector3(-13.0, -150.0, 0.0), Color("7d7a8c"), 0.55, 0.45],
}
## The land around a map, seen from a plane: picture, tint, share of woods, and whether it is a city.
const LAND_AROUND: Dictionary[StringName, Array] = {
	&"day": ["grass", Color(0.62, 0.64, 0.42), 1.0, false], &"desert": ["sand", Color(0.9, 0.84, 0.8), 0.0, false],
	&"city": ["asphalt", Color(0.6, 0.6, 0.58), 0.0, true], &"dusk": ["asphalt", Color(0.5, 0.45, 0.45), 0.0, false],
}
const FAR_WOOD: Color = Color("2c3a20")
## Metres one picture covers.
const SURFACE_SIZE: Dictionary[StringName, float] = {
	&"grass": 3.0, &"dirt": 3.0, &"plaster": 2.5, &"brick": 2.0, &"floor": 2.2, &"roof": 2.5,
	&"concrete": 4.0, &"wall": 3.0, &"iron": 2.0, &"planks": 2.0, &"asphalt": 4.0, &"factory": 3.0,
	&"metal": 2.0, &"sand": 5.0, &"sandstone": 2.4, &"pavement": 2.5, &"cobble": 2.5,
}
const SURFACE_ROUGHNESS: Dictionary[StringName, float] = {&"iron": 0.6, &"metal": 0.55, &"floor": 0.7}

## Materials of models that the game lays on itself; see tools/blender/build_valley.py.
const DRESSES: Array[String] = ["coat", "planks", "timber", "straw", "gravel", "brick", "plaster", "wall", "roof", "concrete"]
## Models without any shine.
const MATT: Array[String] = ["rock_a", "rock_b", "log", "stump", "cliff_a", "cliff_b", "cliff_c", "rock_c"]
const MEADOW_CELLS: int = 128
const FOREST_SQUARE: float = 20.0
const MEADOW_SHADER: String = """
shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D worn : filter_linear, repeat_disable;
uniform float half_size;
uniform vec3 tint : source_color;
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec2 uv = at / 3.0;
	vec3 green = texture(grass, uv).rgb;
	// The same picture much larger breaks up the repetition.
	float patches = texture(grass, uv * 0.13).g;
	vec3 earth = texture(dirt, uv).rgb;
	vec2 on_map = at / half_size * 0.5 + 0.5;
	float inside = step(max(abs(on_map.x - 0.5), abs(on_map.y - 0.5)), 0.5);
	float bare = texture(worn, on_map).r * inside;
	bare = smoothstep(0.35, 0.65, bare + (earth.g - green.g) * 0.7);
	ALBEDO = mix(green * tint * (0.65 + patches * 1.1), earth, bare);
	NORMAL_MAP = mix(texture(grass_normal, uv).rgb, texture(dirt_normal, uv).rgb, bare);
	ROUGHNESS = 0.96;
	SPECULAR = 0.2;
}
"""

static var _surfaces: Dictionary[StringName, StandardMaterial3D] = {}
## The mask marks the uniform. Skin, boots and gear keep their own colours.
const CLOTH_SHADER: String = """
shader_type spatial;
uniform sampler2D picture : source_color, filter_linear_mipmap;
uniform sampler2D mask : filter_linear_mipmap;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;
uniform sampler2D spots : filter_linear_mipmap, repeat_enable;
uniform vec3 cloth = vec3(1.0);
uniform vec3 dark = vec3(1.0);
uniform vec3 brown = vec3(1.0);
void fragment() {
	vec3 photo = texture(picture, UV).rgb;
	vec3 dye = cloth;
	dye = mix(dye, brown, smoothstep(0.53, 0.55, texture(spots, UV * 5.0 + 0.37).r));
	dye = mix(dye, dark, smoothstep(0.55, 0.57, texture(spots, UV * 6.5).r));
	ALBEDO = photo * mix(vec3(1.0), dye, texture(mask, UV).r);
	NORMAL_MAP = texture(bumps, UV).rgb;
	ROUGHNESS = 0.88;
	SPECULAR = 0.35;
}
"""
## Paint over the metal: the picture only gives light, wear and dirt.
const PAINT_SHADER: String = """
shader_type spatial;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough : filter_linear_mipmap, repeat_enable;
uniform vec3 coat : source_color;
uniform float worn = 0.8;
void fragment() {
	vec3 photo = texture(picture, UV).rgb;
	float light = sqrt(dot(photo, vec3(0.3, 0.6, 0.1)));
	ALBEDO = coat * (0.45 + 1.1 * light) * mix(vec3(1.0), photo / max(light * light, 0.02), 0.12);
	NORMAL_MAP = texture(bumps, UV).rgb;
	ROUGHNESS = clamp(texture(rough, UV).g * worn + 0.2, 0.45, 0.95);
	METALLIC = 0.1;
}
"""

## Painted steel of trains and sheds. The corners carry the paint and, as alpha, how much rust
## comes through; one picture gives rust, scratches and dirt to all of them.
const COAT_SHADER: String = """
shader_type spatial;
uniform sampler2D worn : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap, repeat_enable;
void fragment() {
	vec3 photo = texture(worn, UV).rgb;
	vec3 wide = texture(worn, UV * 0.29 + 0.4).rgb;
	float bare = clamp((photo.r - photo.b) * 7.0, 0.0, 1.0);
	float patches = clamp((wide.r - wide.b) * 5.0, 0.0, 1.0);
	float rust = smoothstep(0.62, 0.95, bare * 0.45 + patches * 0.4 + COLOR.a * 0.7);
	float shade = max(max(COLOR.r, COLOR.g), COLOR.b);
	vec3 paint = COLOR.rgb * (0.4 + 1.0 * dot(wide, vec3(0.33)));
	// The corner colour also holds the shade in nooks, which has to darken the rust too.
	vec3 iron = photo * vec3(1.0, 0.86, 0.75) * mix(0.35, 1.3, smoothstep(0.0, 0.22, shade));
	ALBEDO = mix(paint, iron, rust * 0.85);
	NORMAL_MAP = texture(bumps, UV).rgb;
	NORMAL_MAP_DEPTH = 0.3 + rust * 0.7;
	ROUGHNESS = mix(0.5, 0.92, rust);
	METALLIC = 0.0;
	SPECULAR = 0.4;
}
"""

## Trees and plants of tools/blender/build_trees.py: bark, twigs and the far picture on one sheet.
## Corner colours: red is light, green 1 on leaves, blue how far the wind moves it.
const TREE_SHADER: String = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable;
uniform float brightness = 1.3;
uniform float sway = 0.09;
// Only for many far trees in one mesh: metres from which each group shows. Its middle is in
// CUSTOM0.
uniform float seen_after = 0.0;
varying vec3 soft_normal;
void vertex() {
	if (seen_after > 0.0 && distance(CAMERA_POSITION_WORLD, CUSTOM0.xyz) < seen_after) {
		VERTEX = vec3(0.0);
	}
	vec3 world = MODEL_MATRIX[3].xyz;
	float gust = 0.6 + 0.4 * sin(TIME * 0.45 + world.x * 0.05);
	float bend = COLOR.b * sway * gust;
	VERTEX.x += (sin(TIME * 1.3 + world.x + world.z) + 0.35 * sin(TIME * 3.7 + VERTEX.y * 2.0 + VERTEX.x * 3.0)) * bend;
	VERTEX.z += (sin(TIME * 1.1 + world.x * 1.7) + 0.35 * sin(TIME * 3.1 + VERTEX.y * 2.0 + VERTEX.z * 3.0)) * bend * 0.7;
	soft_normal = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * NORMAL, 0.0)).xyz);
}
void fragment() {
	vec4 leaf = texture(picture, UV);
	// Small pictures of a leaf lose their holes and their edges; this keeps a tree as thick far away.
	vec2 dots = fwidth(UV) * vec2(textureSize(picture, 0));
	float shape = leaf.a * (1.0 + 0.22 * max(0.0, log2(max(dots.x, dots.y))));
	if (COLOR.g > 0.5) {
		vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		shape *= smoothstep(0.03, 0.3, abs(dot(face, normalize(VERTEX))));
	}
	if (shape < 0.42) {
		discard;
	}
	vec3 paint = mix(vec3(dot(leaf.rgb, vec3(0.3, 0.6, 0.1))), leaf.rgb, 0.62);
	ALBEDO = paint * brightness * COLOR.r;
	NORMAL = soft_normal;
	BACKLIGHT = paint * 0.5 * COLOR.g * COLOR.r;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = 1.0;
}
"""
## Plants of a single level; maps gather them in smaller squares than other pieces.
const LEAVES: Array[String] = ["broad#Round", "broad#Loose", "plants#Grass", "plants#Fern", "plants#Weed", "plants#Shrub"]
## Sheets of leaves: brightness and how far they sway in metres.
const LEAF_SHEETS: Dictionary[String, Vector2] = {
	"pine_leaves": Vector2(1.35, 0.05), "broad_leaves": Vector2(1.1, 0.09), "plants_leaves": Vector2(1.15, 0.07),
}

## What uniforms of the two teams are dyed with, and how much of it they take on.
const TEAM_DYES: Array[Color] = [Color(0.34, 0.52, 0.98), Color(1.0, 0.56, 0.24)]
const TEAM_SHARE: float = 0.8
## Flags and armbands of the teams, and of nobody.
const TEAM_CLOTH: Array[Color] = [Color(0.10, 0.21, 0.44), Color(0.60, 0.30, 0.13)]
const NO_TEAM_CLOTH: Color = Color(0.62, 0.62, 0.57)

static var _cloth: Dictionary[int, ShaderMaterial] = {}
static var _dressed: Dictionary[String, Material] = {}
static var _painted: Dictionary[String, ShaderMaterial] = {}
static var _spots: ImageTexture
static var _shaders: Dictionary[String, Shader] = {}


static func add_lighting(parent: Node3D, mood: StringName = &"day") -> Environment:
	var look: Array = MOODS[mood]
	var environment: Environment = Environment.new()
	var panorama: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/surfaces/%s.hdr" % look[0])
	var sky: Sky = Sky.new()
	sky.sky_material = panorama
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = AMBIENT
	environment.ambient_light_sky_contribution = 0.6
	environment.ambient_light_energy = look[5]
	environment.background_energy_multiplier = look[6]
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.fog_enabled = true
	environment.fog_light_color = look[4]
	environment.fog_density = 0.0028
	environment.fog_aerial_perspective = 0.35
	environment.fog_sky_affect = 0.4
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.05
	environment.adjustment_saturation = 0.9
	environment.adjustment_color_correction = _grading()
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = environment
	parent.add_child(world)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = look[1]
	sun.light_energy = look[2]
	sun.rotation_degrees = look[3]
	sun.shadow_blur = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_max_distance = 42.0
	_fit_quality(sun)
	# A lambda of its own: Godot takes two bound copies of one function for the same connection,
	# and during a change of maps there are two suns.
	var fit: Callable = func() -> void: _fit_quality(sun)
	Settings.changed.connect(fit)
	sun.tree_exiting.connect(func() -> void: Settings.changed.disconnect(fit), CONNECT_ONE_SHOT)
	parent.add_child(sun)
	return environment


## Graphics in the settings: Low has no shadows, High has finer and softer ones that reach further.
static func _fit_quality(sun: DirectionalLight3D) -> void:
	var high: bool = Settings.quality == Settings.Quality.HIGH
	sun.shadow_enabled = Settings.shadows_enabled()
	sun.directional_shadow_max_distance = 60.0 if high else 42.0
	RenderingServer.directional_shadow_atlas_set_size(4096 if high else 2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW if high else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	(Engine.get_main_loop() as SceneTree).root.anisotropic_filtering_level = Viewport.ANISOTROPY_4X if Settings.shadows_enabled() \
			else Viewport.ANISOTROPY_2X


## Shadows a little cold, light a little warm, as in films.
static func _grading() -> GradientTexture1D:
	var tones: Gradient = Gradient.new()
	tones.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	tones.colors = PackedColorArray([Color(0.0, 0.004, 0.012), Color(0.235, 0.25, 0.262), Color(0.505, 0.502, 0.492),
			Color(0.77, 0.752, 0.728), Color(1.0, 0.992, 0.972)])
	var picture: GradientTexture1D = GradientTexture1D.new()
	picture.gradient = tones
	return picture


## A lamp under a ceiling, without shadows.
static func add_lamp(parent: Node3D, at: Vector3) -> void:
	var light: OmniLight3D = OmniLight3D.new()
	light.position = at
	light.light_color = LAMP
	light.light_energy = 1.6
	light.omni_range = 8.0
	light.omni_attenuation = 1.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 22.0
	light.distance_fade_length = 6.0
	parent.add_child(light)
	var tube: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.3, 0.07, 0.16)
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = LAMP
	box.material = paint
	tube.mesh = box
	tube.position = at + Vector3.UP * 0.19
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(tube)


## A photographed material that fits any box, because it is laid on by world position.
## Moving is for things that turn or slide, whose picture has to come along.
static func surface(name: StringName, moving: bool = false) -> StandardMaterial3D:
	if moving:
		var own: StandardMaterial3D = surface(name).duplicate()
		own.uv1_world_triplanar = false
		return own
	if not _surfaces.has(name):
		var paint: StandardMaterial3D = StandardMaterial3D.new()
		paint.albedo_texture = load("res://assets/surfaces/%s.jpg" % name)
		paint.normal_enabled = true
		paint.normal_texture = load("res://assets/surfaces/%s_normal.jpg" % name)
		paint.roughness = SURFACE_ROUGHNESS.get(name, 0.95)
		paint.uv1_triplanar = true
		paint.uv1_world_triplanar = true
		paint.uv1_scale = Vector3.ONE / SURFACE_SIZE[name]
		paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if name == &"grass":
			paint.albedo_color = GRASS_TINT
		_surfaces[name] = paint
	return _surfaces[name]


## A soldier's skin and gear, with the uniform dyed as chosen. In a team it takes on most of
## the team's colour.
static func cloth(look: PlayerLook) -> ShaderMaterial:
	var key: int = look.body * 100 + look.uniform + (look.team + 1) * 10000
	if not _cloth.has(key):
		var paint: ShaderMaterial = ShaderMaterial.new()
		paint.shader = _shader(CLOTH_SHADER)
		paint.set_shader_parameter("picture", load(look.file() + "_color.png"))
		paint.set_shader_parameter("mask", load(look.file() + "_uniform.png"))
		paint.set_shader_parameter("bumps", load(look.file() + "_normal.png"))
		var uniform: Array = PlayerLook.UNIFORMS[look.uniform]
		paint.set_shader_parameter("spots", _spot_picture())
		for i: int in 3:
			var dye: Color = uniform[i + 1] if uniform.size() > i + 1 else uniform[1]
			if look.team >= 0:
				dye = dye.lerp(TEAM_DYES[look.team] * (0.6 + 0.4 * dye.get_luminance()), TEAM_SHARE)
			paint.set_shader_parameter(["cloth", "dark", "brown"][i], Vector3(dye.r, dye.g, dye.b))
		_cloth[key] = paint
	return _cloth[key]


## The same material under a coat of paint; finish is an index of PlayerLook.FINISHES.
static func painted(old: Material, finish: int) -> Material:
	var metal: StandardMaterial3D = old as StandardMaterial3D
	if metal == null or metal.albedo_texture == null:
		return old
	var key: String = "%d %d" % [metal.get_instance_id(), finish]
	if not _painted.has(key):
		var paint: ShaderMaterial = ShaderMaterial.new()
		paint.shader = _shader(PAINT_SHADER)
		paint.set_shader_parameter("picture", metal.albedo_texture)
		if metal.normal_texture:
			paint.set_shader_parameter("bumps", metal.normal_texture)
		if metal.roughness_texture:
			paint.set_shader_parameter("rough", metal.roughness_texture)
		paint.set_shader_parameter("coat", PlayerLook.FINISHES[finish][1])
		_painted[key] = paint
	return _painted[key]


static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		_shaders[code] = Shader.new()
		_shaders[code].code = code
	return _shaders[code]


## Blots for camouflage, the same in all directions.
static func _spot_picture() -> ImageTexture:
	if _spots == null:
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = 11
		noise.frequency = 0.02
		noise.fractal_octaves = 3
		var blots: Image = noise.get_seamless_image(256, 256)
		blots.generate_mipmaps()
		_spots = ImageTexture.create_from_image(blots)
	return _spots


## Joins many blocks of one surface into one mesh, which matters on phones.
static func add_blocks(parent: Node3D, places: Array[Transform3D], name: StringName,
		shape: Mesh = BoxMesh.new()) -> void:
	var builder: SurfaceTool = SurfaceTool.new()
	for place: Transform3D in places:
		builder.append_from(shape, 0, place)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = builder.commit()
	node.material_override = surface(name)
	parent.add_child(node)


## Two slopes of tiles with walls up to the ridge, which runs along the longer side.
static func add_roof(parent: Node3D, at: Vector3, size: Vector3, turn_degrees: float, rise: float,
		eaves: float, walls: StringName) -> void:
	var turned: Transform3D = place(at, turn_degrees + (90.0 if size.x > size.z else 0.0), Vector3.ONE)
	var long: float = maxf(size.x, size.z)
	var wide: float = minf(size.x, size.z)
	var height: float = wide / 2.0 * rise
	add_blocks(parent, [turned * place(Vector3.UP * height / 2.0, 0.0, Vector3(wide + 0.2, height, long + 0.2))],
			walls, PrismMesh.new())
	var slopes: Array[Transform3D] = []
	var angle: float = atan(rise)
	var reach: float = (wide / 2.0 + eaves) / cos(angle)
	for side: float in [-1.0, 1.0]:
		var slope: Basis = Basis(Vector3.BACK, -side * angle)
		var middle: Vector3 = Vector3(0.0, height + 0.1, 0.0) + slope * Vector3(side * reach / 2.0, 0.0, 0.0)
		slopes.append(turned * Transform3D(slope.scaled_local(Vector3(reach, 0.12, long + eaves * 2.0)), middle))
	add_blocks(parent, slopes, &"roof")
	add_blocks(parent, [turned * place(Vector3.UP * (height + 0.17), 0.0, Vector3(0.22, 0.12, long + eaves * 2.0))], &"roof")


## Grass that turns into bare earth where the given function says so, from 0 to 1.
static func add_meadow(parent: Node3D, size: float, half: float, bareness: Callable) -> void:
	var worn: Image = Image.create_empty(MEADOW_CELLS, MEADOW_CELLS, false, Image.FORMAT_L8)
	for x: int in MEADOW_CELLS:
		for y: int in MEADOW_CELLS:
			var share: float = bareness.call((Vector2(x, y) + Vector2.ONE * 0.5) / MEADOW_CELLS * half * 2.0
					- Vector2.ONE * half)
			worn.set_pixel(x, y, Color(share, share, share))
	var shader: Shader = Shader.new()
	shader.code = MEADOW_SHADER
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = shader
	for name: String in ["grass", "dirt"]:
		paint.set_shader_parameter(name, load("res://assets/surfaces/%s.jpg" % name))
		paint.set_shader_parameter(name + "_normal", load("res://assets/surfaces/%s_normal.jpg" % name))
	paint.set_shader_parameter("worn", ImageTexture.create_from_image(worn))
	paint.set_shader_parameter("half_size", half)
	paint.set_shader_parameter("tint", GRASS_TINT)
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE * size
	ground.mesh = plane
	ground.material_override = paint
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ground)


## A model; behind # stands the name of one part of a building set.
static func open_piece(piece: String) -> Node3D:
	var scene: Node3D = (load("res://assets/%s.glb" % piece.get_slice("#", 0)) as PackedScene).instantiate()
	if piece.contains("#"):
		for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			if mesh.name != piece.get_slice("#", 1):
				mesh.free()
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_dress(mesh.mesh)
	return scene


## Models without pictures of their own name a surface of the game as their material.
static func _dress(mesh: Mesh) -> void:
	for i: int in mesh.get_surface_count():
		var old: Material = mesh.surface_get_material(i)
		if old is StandardMaterial3D and (DRESSES.has(old.resource_name) or LEAF_SHEETS.has(old.resource_name)):
			mesh.surface_set_material(i, _dress_material(old.resource_name))


static func _dress_material(name: String) -> Material:
	if not _dressed.has(name):
		if name == "coat":
			var paint: ShaderMaterial = ShaderMaterial.new()
			paint.shader = _shader(COAT_SHADER)
			paint.set_shader_parameter("worn", load("res://assets/surfaces/worn.jpg"))
			paint.set_shader_parameter("bumps", load("res://assets/surfaces/worn_normal.jpg"))
			_dressed[name] = paint
		elif LEAF_SHEETS.has(name):
			var leaves: ShaderMaterial = ShaderMaterial.new()
			leaves.shader = _shader(TREE_SHADER)
			leaves.set_shader_parameter("picture", load("res://assets/surfaces/%s.png" % name))
			leaves.set_shader_parameter("brightness", LEAF_SHEETS[name].x)
			leaves.set_shader_parameter("sway", LEAF_SHEETS[name].y)
			_dressed[name] = leaves
		else:
			var plain: StandardMaterial3D = StandardMaterial3D.new()
			plain.albedo_texture = load("res://assets/surfaces/%s.jpg" % name)
			plain.normal_enabled = true
			plain.normal_texture = load("res://assets/surfaces/%s_normal.jpg" % name)
			plain.roughness = SURFACE_ROUGHNESS.get(StringName(name), 0.95)
			plain.vertex_color_use_as_albedo = true
			plain.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_dressed[name] = plain
	return _dressed[name]


## Draws many copies of a model in one call, which matters on phones.
static func scatter(parent: Node3D, piece: String, places: Array[Transform3D],
		shadows: bool = true, seen_from: float = 0.0) -> void:
	var scene: Node3D = open_piece(piece)
	for source: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var many: MultiMesh = MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = source.mesh
		many.instance_count = places.size()
		for i: int in places.size():
			many.set_instance_transform(i, places[i] * source.transform)
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = many
		node.visibility_range_end = seen_from
		node.material_override = _nature(piece.get_file(), source)
		if not shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	scene.free()


## Many trees in squares of ground: whole ones nearby, simple ones further off and two crossed
## pictures at the horizon. Piece is a name with the parts Near, Mid and Far, like world/pine# or
## world/broad#Oak.
static func add_forest(parent: Node3D, piece: String, places: Array[Transform3D],
		near: float = 34.0, mid: float = 75.0) -> void:
	var squares: Dictionary[Vector2i, Array] = {}
	for spot: Transform3D in places:
		var square: Vector2i = Vector2i((Vector2(spot.origin.x, spot.origin.z) / FOREST_SQUARE).floor())
		squares.get_or_add(square, []).append(spot)
	for square: Vector2i in squares:
		var own: Array[Transform3D] = []
		own.assign(squares[square])
		for level: Array in [["Near", 0.0, near], ["Mid", near, mid], ["Far", mid, 0.0]]:
			var first: int = parent.get_child_count()
			scatter(parent, piece + (level[0] as String), own, level[0] != "Far", level[2])
			for i: int in range(first, parent.get_child_count()):
				(parent.get_child(i) as GeometryInstance3D).visibility_range_begin = level[1]


## Far pictures of trees, all of one sheet in one mesh for a single draw call. Groups are [part of a
## model, its places, middle of the group]; each shows once the camera is far enough from its middle.
static func add_far_trees(parent: Node3D, groups: Array[Array], seen_after: float) -> void:
	var sheets: Dictionary[Material, SurfaceTool] = {}
	for group: Array in groups:
		var scene: Node3D = open_piece(group[0])
		var source: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var sheet: Material = source.mesh.surface_get_material(0)
		if not sheets.has(sheet):
			sheets[sheet] = SurfaceTool.new()
			sheets[sheet].begin(Mesh.PRIMITIVE_TRIANGLES)
			sheets[sheet].set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
		var own: Array = source.mesh.surface_get_arrays(0)
		var middle: Vector3 = group[2]
		sheets[sheet].set_custom(0, Color(middle.x, middle.y, middle.z))
		for tree: Transform3D in group[1]:
			var place_of: Transform3D = tree * source.transform
			for corner: int in own[Mesh.ARRAY_INDEX]:
				sheets[sheet].set_color(own[Mesh.ARRAY_COLOR][corner])
				sheets[sheet].set_uv(own[Mesh.ARRAY_TEX_UV][corner])
				sheets[sheet].set_normal((place_of.basis * (own[Mesh.ARRAY_NORMAL][corner] as Vector3)).normalized())
				sheets[sheet].add_vertex(place_of * (own[Mesh.ARRAY_VERTEX][corner] as Vector3))
		scene.free()
	for sheet: Material in sheets:
		var paint: ShaderMaterial = sheet.duplicate()
		paint.set_shader_parameter("seen_after", seen_after)
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = sheets[sheet].commit()
		node.material_override = paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)


## A slack wire between two insulators.
static func add_wire(parent: Node3D, from: Vector3, to: Vector3, slack: float = 0.7) -> void:
	var builder: SurfaceTool = SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side: Vector3 = (to - from).cross(Vector3.UP).normalized() * 0.012
	var before: Vector3 = from
	for i: int in range(1, 9):
		var t: float = i / 8.0
		var now: Vector3 = from.lerp(to, t) + Vector3.DOWN * slack * 4.0 * t * (1.0 - t)
		for edge: Vector3 in [side, Vector3.UP * 0.012]:
			for corner: Vector3 in [before - edge, before + edge, now + edge, before - edge, now + edge, now - edge]:
				builder.add_vertex(corner)
		before = now
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = builder.commit()
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = SMOKE
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 70.0
	parent.add_child(node)


## Stones lose their shine, and everything else stays as it is.
static func _nature(piece: String, source: MeshInstance3D) -> Material:
	var old: StandardMaterial3D = source.mesh.surface_get_material(0) as StandardMaterial3D
	if old == null: # Dressed by the game already.
		return null
	if MATT.has(piece.get_slice("#", 0)):
		var stone: StandardMaterial3D = old.duplicate()
		stone.metallic = 0.0
		stone.vertex_color_use_as_albedo = false # Marks for blending, not colours.
		stone.roughness = 1.0
		stone.roughness_texture = null
		stone.metallic_specular = 0.15
		if piece == "rock_a" or piece == "rock_b":
			stone.albedo_texture = load("res://assets/world/%s_dry.jpg" % piece)
		return stone
	if piece == "sack": # Without the print of the cement works.
		var bag: StandardMaterial3D = old.duplicate()
		bag.albedo_texture = load("res://assets/world/sack_plain.jpg")
		return bag
	return null


static func place(at: Vector3, turn_degrees: float, size: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(turn_degrees)).scaled_local(size), at)
