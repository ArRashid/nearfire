class_name EffectParts
## Builds the reusable nodes of Effects: tracers, marks on walls and clouds of particles.

const TRACER_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform vec3 start;
uniform vec3 end;
uniform vec3 light : source_color;
uniform vec3 haze : source_color;
// Shares of the way: where the bullet is, and how long its streak is.
uniform float head = 0.0;
uniform float streak = 0.2;
uniform float trail = 0.0;
varying float along;
varying float across;
void vertex() {
	vec3 a = (VIEW_MATRIX * vec4(start, 1.0)).xyz;
	vec3 b = (VIEW_MATRIX * vec4(end, 1.0)).xyz;
	// Only the part in front of the eye can be turned towards it.
	float first = 0.0;
	float last = 1.0;
	float border = -0.08;
	if (a.z > border && b.z < border) {
		first = (border - a.z) / (b.z - a.z);
	} else if (b.z > border && a.z < border) {
		last = (border - a.z) / (b.z - a.z);
	}
	along = mix(first, last, UV.y);
	across = UV.x * 2.0 - 1.0;
	vec3 at = mix(a, b, along);
	vec3 side = cross(b - a, at);
	side = length(side) > 0.0001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	// Never thinner than a line the eye can follow, however far away or enlarged.
	float pixel = 2.0 * max(-at.z, 0.08) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	VERTEX = at + side * across * max(0.014, pixel * 1.7);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float edge = 1.0 - across * across;
	float hot = smoothstep(head - streak, head, along) * step(along, head);
	float air = trail * step(along, head) * smoothstep(0.0, 0.04, along);
	ALBEDO = mix(haze, light * 1.5, hot);
	ALPHA = edge * max(hot, air);
}
"""
## Bullet holes and blood on walls: one drawing for all, a cell of the picture for each.
const MARK_SHADER: String = """
shader_type spatial;
render_mode depth_draw_never, shadows_disabled, specular_disabled;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
varying flat float cell;
void vertex() { cell = INSTANCE_CUSTOM.x; }
void fragment() {
	vec2 corner = vec2(mod(cell, 4.0), floor(cell / 4.0));
	vec4 paint = texture(picture, (corner + UV) * vec2(0.25, 0.5));
	ALBEDO = paint.rgb;
	ALPHA = paint.a;
	ROUGHNESS = 0.9;
}
"""
const PUFF: Texture2D = preload("res://assets/effects/puff.png")
const MIST: Texture2D = preload("res://assets/effects/mist.png")
const CHIP: Texture2D = preload("res://assets/effects/chip.png")
const MARKS: Texture2D = preload("res://assets/effects/marks.png")
## Clouds of particles that shots need. Each kind has its own nodes, set up once.
## nodes, amount, size in m, seconds, speed in m/s, spread in degrees, gravity, strength.
const CLOUDS: Dictionary[StringName, Array] = {
	&"smoke": [6, 3, 0.12, 0.5, 0.6, 30.0, -0.5, 0.16],
	&"dust": [9, 5, 0.26, 0.75, 1.5, 32.0, 0.6, 0.8],
	&"chips": [7, 8, 0.03, 0.6, 3.6, 40.0, 9.0, 1.0],
	&"sparks": [5, 9, 0.05, 0.28, 6.0, 42.0, 9.0, 1.0],
	&"mist": [9, 6, 0.3, 0.42, 1.7, 34.0, 1.5, 0.85],
	&"drops": [6, 14, 0.036, 0.55, 4.0, 40.0, 9.0, 1.0],
}

static var _soft: Texture2D
static var _star: Texture2D
static var _shaders: Dictionary[String, Shader] = {}
static var _meshes: Dictionary[StringName, Mesh] = {}


## A round spot that fades to its border.
static func soft() -> Texture2D:
	if _soft == null:
		_soft = _picture(func(_at: Vector2, far: float) -> float: return 1.0 - far)
	return _soft


## The flash of a muzzle.
static func star() -> Texture2D:
	if _star == null:
		_star = _picture(func(at: Vector2, far: float) -> float:
			var rays: float = pow(absf(cos(at.angle() * 2.5 + 0.4)), 6.0)
			return maxf(1.0 - far * 2.6, 0.0) * 1.6 + rays * pow(maxf(1.0 - far, 0.0), 1.6))
	return _star


static func beam() -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = QuadMesh.new()
	var coat: ShaderMaterial = ShaderMaterial.new()
	coat.shader = _shader(TRACER_SHADER)
	coat.set_shader_parameter(&"light", WorldStyle.FLASH)
	coat.set_shader_parameter(&"haze", WorldStyle.TRAIL)
	node.material_override = coat
	node.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0) # The shader places it.
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.hide()
	return node


## All bullet holes and stains in one node. They wait far below the world.
static func marks(count: int) -> MultiMeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	var coat: ShaderMaterial = ShaderMaterial.new()
	coat.shader = _shader(MARK_SHADER)
	coat.set_shader_parameter(&"picture", MARKS)
	quad.material = coat
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = count
	for i: int in count:
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.DOWN * 500.0))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = many
	node.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func cloud(kind: StringName) -> CPUParticles3D:
	var row: Array = CLOUDS[kind]
	var node: CPUParticles3D = CPUParticles3D.new()
	node.emitting = false
	node.one_shot = true
	node.explosiveness = 0.95
	node.amount = row[1]
	node.lifetime = row[3]
	node.initial_velocity_min = row[4] * 0.35
	node.initial_velocity_max = row[4]
	node.spread = row[5]
	node.gravity = Vector3.DOWN * float(row[6])
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, row[7]))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	node.color_ramp = ramp
	var misty: bool = kind == &"smoke" or kind == &"dust" or kind == &"mist"
	if misty:
		node.damping_min = 2.0
		node.damping_max = 4.0
		var grow: Curve = Curve.new()
		grow.max_value = 2.0
		grow.add_point(Vector2(0.0, 0.6))
		grow.add_point(Vector2(1.0, 1.8))
		node.scale_amount_curve = grow
	else:
		ramp.add_point(0.7, Color(1.0, 1.0, 1.0, row[7])) # Solid until just before the end.
	node.mesh = _cloud_mesh(kind, row[2])
	node.scale_amount_min = 0.6
	node.scale_amount_max = 1.4
	if kind == &"sparks":
		node.particle_flag_align_y = true
	else:
		node.angle_max = 360.0
	return node


## The same mesh and paint for all clouds of a kind.
static func _cloud_mesh(kind: StringName, size: float) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var coat: StandardMaterial3D = paint(Color.WHITE, kind == &"sparks")
	coat.vertex_color_use_as_albedo = true
	coat.vertex_color_is_srgb = true
	if kind == &"sparks": # Thin lines that point where they fly.
		var line: BoxMesh = BoxMesh.new()
		line.size = Vector3(0.006, size, 0.006)
		coat.albedo_texture = null
		line.material = coat
		_meshes[kind] = line
		return line
	coat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	coat.billboard_keep_scale = true
	coat.albedo_texture = {&"mist": MIST, &"chips": CHIP, &"drops": soft()}.get(kind, PUFF)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = coat
	_meshes[kind] = quad
	return quad


static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		_shaders[code] = Shader.new()
		_shaders[code].code = code
	return _shaders[code]


static func paint(color: Color, glowing: bool) -> StandardMaterial3D:
	var coat: StandardMaterial3D = StandardMaterial3D.new()
	coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	coat.albedo_color = color
	coat.albedo_texture = soft()
	if glowing:
		coat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return coat


## A small white picture whose strength is a function of place and distance from the middle.
static func _picture(strength: Callable) -> Texture2D:
	var image: Image = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for x: int in 64:
		for y: int in 64:
			var at: Vector2 = Vector2(x - 31.5, y - 31.5) / 32.0
			var far: float = at.length()
			var alpha: float = strength.call(at, far) if far < 1.0 else 0.0
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
