class_name StormParts
## Builds what the storm is made of: the front, the clouds overhead, rain, dust and lightning.

## The front: rolling clouds, lit from the side of the sun and from inside by lightning.
const FRONT_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 dark : source_color;
uniform vec3 light : source_color;
uniform vec3 haze : source_color;
uniform vec3 glow : source_color;
uniform vec3 sun;
// Metres: how high it is, and its radius.
uniform float tall = 26.0;
uniform float radius = 50.0;
// How often the picture goes around: a whole number, so its ends meet.
uniform float turns = 10.0;
uniform float roll = 0.0;
uniform float flash = 0.0;
uniform float strike = 0.0;
uniform float clear = 1.0;
varying float high;
varying vec3 place;
varying float facing;
void vertex() {
	high = VERTEX.y / tall + 0.5;
	// Exact on the ground, where it counts; above, it leans over the circle and bulges.
	float bulge = textureLod(clouds, vec2(UV.x * turns * 0.5 + roll * 0.01, high * 0.6 - roll * 0.012), 2.0).r - 0.5;
	float up = smoothstep(0.04, 0.6, high);
	float inward = up * (tall * 0.07 + bulge * tall * 0.32);
	facing = dot(normalize(vec3(VERTEX.x, 0.0, VERTEX.z)), sun);
	VERTEX.xz *= max(radius - inward, radius * 0.4) / max(radius, 0.1);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float around = UV.x * turns;
	vec2 at = vec2(around, -high * tall / 48.0);
	float warp = texture(clouds, at * vec2(1.0, 0.7) + vec2(roll * 0.012, roll * 0.02)).r - 0.5;
	vec2 big = at + vec2(roll * 0.022 + warp * 0.12, roll * 0.03 + warp * 0.08);
	float body = texture(clouds, big).r;
	float fine = texture(clouds, big * 3.0 + vec2(roll * 0.05, roll * 0.04)).r;
	// Brighter where the cloud gets thinner towards the light: that makes it round.
	float slope = body - texture(clouds, big + vec2(0.035, -0.06)).r;
	float thick = body * 0.7 + fine * 0.3;
	float lit = clamp(0.4 + slope * 2.0 + (fine - 0.5) * 0.45 + facing * 0.14, 0.0, 1.0);
	lit *= mix(0.45, 1.0, smoothstep(0.0, 0.7, high));
	vec3 paint = mix(dark, light, lit);
	float away = distance(place, CAMERA_POSITION_WORLD);
	paint = mix(paint, haze, smoothstep(30.0, 190.0, away) * 0.45);
	float vein = exp(-abs(UV.x - strike) * turns * 1.1);
	ALBEDO = paint + glow * flash * (0.05 + vein * 0.75) * smoothstep(0.25, 0.75, thick);
	// The top is torn; close to the eye it opens like fog does.
	float top = smoothstep(0.0, 0.22, thick * 0.75 + 0.42 - high * 0.92);
	float near = smoothstep(0.5, 6.0, away);
	ALPHA = top * mix(0.93, 0.99, smoothstep(0.35, 0.6, thick)) * near * clear;
}
"""
## Dark clouds instead of the sky for whoever is inside. Lies behind everything.
const SKY_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 dark : source_color;
uniform vec3 fog : source_color;
uniform vec3 glow : source_color;
uniform float roll = 0.0;
uniform float flash = 0.0;
uniform float cover = 0.0;
varying vec3 way;
void vertex() {
	way = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = POSITION.w * 0.000002;
}
void fragment() {
	vec3 to = normalize(way);
	vec2 at = to.xz / (max(to.y, 0.0) + 0.25) * 0.35;
	float body = texture(clouds, at + vec2(roll * 0.012, roll * 0.004)).r;
	float fine = texture(clouds, at * 2.6 + vec2(roll * 0.03, -roll * 0.01) + body * 0.2).r;
	float thick = body * 0.65 + fine * 0.35;
	vec3 paint = mix(dark, fog, smoothstep(0.3, 0.72, thick));
	paint = mix(fog, paint, smoothstep(0.22, 0.75, to.y));
	ALBEDO = paint + glow * flash * smoothstep(0.35, 0.8, thick) * 0.7 * smoothstep(0.05, 0.35, to.y);
	ALPHA = cover;
}
"""
## Streaks on a tube around the eye: many more drops than particles could show.
const RAIN_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec4 paint : source_color;
uniform float columns = 90.0;
uniform float drop = 0.35;
uniform float speed = 2.2;
uniform float slant = 0.05;
uniform float strength = 0.0;
varying float high;
float chance(float n) { return fract(sin(n * 91.17) * 4375.85); }
void vertex() { high = VERTEX.y / 14.0 + 0.5; }
void fragment() {
	float x = (UV.x + high * slant) * columns;
	float column = mod(floor(x), columns);
	float luck = chance(column);
	float fall = high * 3.0 + TIME * speed * (0.85 + luck * 0.4) + luck * 23.0;
	float part = fract(fall);
	float here = step(0.45, chance(column + floor(fall) * 7.0));
	float line = 1.0 - abs(fract(x) * 2.0 - 1.0);
	float streak = smoothstep(0.0, 0.03, part) * smoothstep(drop, 0.0, part);
	ALBEDO = paint.rgb;
	ALPHA = paint.a * strength * here * streak * smoothstep(0.62, 1.0, line) * smoothstep(0.02, 0.25, high) * smoothstep(0.98, 0.75, high);
}
"""
const PUFF: Texture2D = preload("res://assets/effects/puff.png")
const CHIP: Texture2D = preload("res://assets/effects/chip.png")
const FRONT_SIDES: int = 96
const FRONT_RINGS: int = 10
## Metres between two bends of a bolt.
const BOLT_STEP: float = 2.6

static var _clouds: NoiseTexture2D


## One picture of clouds for everything here.
static func clouds() -> NoiseTexture2D:
	if _clouds == null:
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.frequency = 0.011
		noise.fractal_octaves = 5
		_clouds = NoiseTexture2D.new()
		_clouds.seamless = true
		_clouds.generate_mipmaps = true
		_clouds.width = 256
		_clouds.height = 256
		_clouds.noise = noise
	return _clouds


static func front(tall: float) -> MeshInstance3D:
	var node: MeshInstance3D = _tube(tall, 1.0, FRONT_SIDES, FRONT_RINGS, FRONT_SHADER)
	var coat: ShaderMaterial = node.material_override
	coat.set_shader_parameter(&"clouds", clouds())
	coat.set_shader_parameter(&"tall", tall)
	coat.set_shader_parameter(&"glow", WorldStyle.BOLT)
	return node


static func sky() -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var ball: SphereMesh = SphereMesh.new()
	ball.radial_segments = 24
	ball.rings = 12
	node.mesh = ball
	var coat: ShaderMaterial = _coat(SKY_SHADER)
	coat.set_shader_parameter(&"clouds", clouds())
	coat.set_shader_parameter(&"glow", WorldStyle.BOLT)
	coat.render_priority = -20 # Before every other transparent thing.
	_finish(node, coat)
	return node


## Near drops are few, long and quick; far ones many and fine.
static func rain(radius: float, columns: float, drop: float, speed: float) -> MeshInstance3D:
	var node: MeshInstance3D = _tube(14.0, radius, 24, 1, RAIN_SHADER)
	var coat: ShaderMaterial = node.material_override
	coat.set_shader_parameter(&"paint", WorldStyle.RAIN)
	coat.set_shader_parameter(&"columns", columns)
	coat.set_shader_parameter(&"drop", drop)
	coat.set_shader_parameter(&"speed", speed)
	coat.render_priority = 10
	return node


## Dust the front pushes along the ground. The storm says where.
static func dust(amount: int) -> CPUParticles3D:
	var node: CPUParticles3D = _loose(amount, 2.6, PUFF, 4.6)
	node.direction = Vector3.UP
	node.spread = 60.0
	node.initial_velocity_min = 0.6
	node.initial_velocity_max = 2.2
	node.gravity = Vector3.UP * 0.35
	node.angle_max = 360.0
	node.angular_velocity_min = -25.0
	node.angular_velocity_max = 25.0
	node.scale_amount_min = 0.6
	node.scale_amount_max = 1.5
	var grow: Curve = Curve.new()
	grow.max_value = 1.5
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(1.0, 1.4))
	node.scale_amount_curve = grow
	node.color_ramp = _fade(0.45)
	return node


## Leaves and bits of earth that fly past.
static func debris(amount: int) -> CPUParticles3D:
	var node: CPUParticles3D = _loose(amount, 1.4, CHIP, 0.09)
	node.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	node.emission_box_extents = Vector3(8.0, 2.2, 8.0)
	node.spread = 14.0
	node.initial_velocity_min = 6.0
	node.initial_velocity_max = 12.0
	node.gravity = Vector3.DOWN * 0.8
	node.angle_max = 360.0
	node.angular_velocity_min = -500.0
	node.angular_velocity_max = 500.0
	node.scale_amount_min = 0.5
	node.scale_amount_max = 1.6
	node.color = WorldStyle.EARTH.darkened(0.45)
	node.color_ramp = _fade(1.0)
	return node


static func bolt() -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var coat: StandardMaterial3D = StandardMaterial3D.new()
	coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	coat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	coat.cull_mode = BaseMaterial3D.CULL_DISABLED
	coat.vertex_color_use_as_albedo = true
	coat.disable_fog = true
	coat.render_priority = 5 # Shines through the clouds of the front.
	node.material_override = coat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.hide()
	return node


## A new crooked line from a cloud to the ground, with branches, seen from the eye.
static func bolt_mesh(top: Vector3, ground: Vector3, eye: Vector3) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line: PackedVector3Array = _crooked(top, ground)
	var wide: float = clampf(eye.distance_to(ground) * 0.0035, 0.08, 0.4)
	_ribbon(tool, line, eye, wide, 1.0)
	_ribbon(tool, line, eye, wide * 7.0, 0.16)
	for i: int in randi_range(2, 4):
		var from: Vector3 = line[randi_range(line.size() / 6, line.size() * 3 / 4)]
		var side: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(-0.9, -0.3), randf_range(-1.0, 1.0))
		_ribbon(tool, _crooked(from, from + side * (top.y - ground.y) * randf_range(0.15, 0.35)), eye, wide * 0.45, 0.6)
	return tool.commit()


static func _crooked(from: Vector3, to: Vector3) -> PackedVector3Array:
	var steps: int = maxi(3, int(from.distance_to(to) / BOLT_STEP))
	var line: PackedVector3Array = [from]
	var off: Vector3 = Vector3.ZERO
	for i: int in range(1, steps):
		off = off * 0.8 + Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 0.4), randf_range(-1.0, 1.0)) * BOLT_STEP * 0.6
		var share: float = float(i) / steps
		line.append(from.lerp(to, share) + off * minf(1.0, (1.0 - share) * 4.0))
	line.append(to)
	return line


## Bright in the middle, nothing at its borders.
static func _ribbon(tool: SurfaceTool, line: PackedVector3Array, eye: Vector3, wide: float, light: float) -> void:
	var middle: Color = Color(WorldStyle.BOLT, light)
	var border: Color = Color(WorldStyle.BOLT, 0.0)
	var sides: PackedVector3Array = []
	for i: int in line.size():
		var way: Vector3 = line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		sides.append(way.cross(line[i] - eye).normalized() * wide * lerpf(1.0, 0.5, float(i) / line.size()))
	for i: int in line.size() - 1:
		for turn: float in [-1.0, 1.0]:
			var a: Vector3 = line[i]
			var b: Vector3 = line[i + 1]
			for corner: Array in [[a, middle], [a + sides[i] * turn, border], [b + sides[i + 1] * turn, border],
					[a, middle], [b + sides[i + 1] * turn, border], [b, middle]]:
				tool.set_color(corner[1])
				tool.add_vertex(corner[0])


static func _tube(tall: float, radius: float, sides: int, rings: int, code: String) -> MeshInstance3D:
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = tall
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = sides
	tube.rings = rings
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = tube
	_finish(node, _coat(code))
	return node


static func _coat(code: String) -> ShaderMaterial:
	var shader: Shader = Shader.new()
	shader.code = code
	var coat: ShaderMaterial = ShaderMaterial.new()
	coat.shader = shader
	return coat


static func _finish(node: MeshInstance3D, coat: ShaderMaterial) -> void:
	node.material_override = coat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 16.0


static func _loose(amount: int, seconds: float, picture: Texture2D, size: float) -> CPUParticles3D:
	var node: CPUParticles3D = CPUParticles3D.new()
	node.amount = amount
	node.lifetime = seconds
	node.emitting = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * size
	var coat: StandardMaterial3D = StandardMaterial3D.new()
	coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	coat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	coat.albedo_texture = picture
	coat.vertex_color_use_as_albedo = true
	coat.vertex_color_is_srgb = true
	coat.disable_fog = true
	coat.render_priority = 2 # In front of the front.
	quad.material = coat
	node.mesh = quad
	return node


static func _fade(strength: float) -> Gradient:
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	ramp.add_point(0.25, Color(1.0, 1.0, 1.0, strength))
	ramp.add_point(0.6, Color(1.0, 1.0, 1.0, strength * 0.8))
	return ramp
