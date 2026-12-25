class_name TerrainStyle
## How hills look: four photographed grounds in one material, and running water.

const GROUND_SHADER: String = """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ground : filter_linear_mipmap, repeat_disable;
uniform float side;
uniform vec3 tint : source_color;
varying vec3 at;
varying vec3 way;
void vertex() { at = VERTEX; way = abs(NORMAL); }
void fragment() {
	vec4 share = texture(ground, at.xz / side + 0.5);
	vec2 uv = at.xz / 3.0;
	vec3 green = texture(grass, uv).rgb;
	// The same picture much larger breaks up the repetition, and much smaller it gives grain
	// to the ground in front of the feet.
	float patches = texture(grass, uv * 0.11).g;
	float close = smoothstep(16.0, 3.0, -VERTEX.z);
	float grain = mix(1.0, 0.5 + texture(grass, uv.yx * 4.7).g * 3.2, close * 0.8);
	vec3 earth = texture(dirt, uv).rgb;
	vec3 stones = texture(gravel, uv * 1.15).rgb;
	// Nothing grows on steep faces, where pictures laid on from above would be stretched.
	float steep = share.g + smoothstep(0.78, 0.64, way.y);
	vec3 rock = vec3(0.12);
	vec3 rock_bumps = vec3(0.5, 0.5, 1.0);
	// Rock is laid on from every side that it faces. Few places need more than one of them.
	vec3 dx = dFdx(at) / 5.0;
	vec3 dy = dFdy(at) / 5.0;
	if (steep > 0.15) {
		vec3 faces = pow(way, vec3(5.0));
		faces = max(faces / (faces.x + faces.y + faces.z) - 0.08, 0.0);
		faces /= faces.x + faces.y + faces.z;
		vec3 spot = at / 5.0;
		rock = vec3(0.0);
		rock_bumps = vec3(0.0);
		if (faces.x > 0.0) {
			rock += textureGrad(cliff, spot.zy * vec2(1.0, -1.0), dx.zy, dy.zy).rgb * faces.x;
			rock_bumps += textureGrad(cliff_normal, spot.zy * vec2(1.0, -1.0), dx.zy, dy.zy).rgb * faces.x;
		}
		if (faces.y > 0.0) {
			rock += textureGrad(cliff, spot.xz, dx.xz, dy.xz).rgb * faces.y;
			rock_bumps += textureGrad(cliff_normal, spot.xz, dx.xz, dy.xz).rgb * faces.y;
		}
		if (faces.z > 0.0) {
			rock += textureGrad(cliff, spot.xy * vec2(1.0, -1.0), dx.xy, dy.xy).rgb * faces.z;
			rock_bumps += textureGrad(cliff_normal, spot.xy * vec2(1.0, -1.0), dx.xy, dy.xy).rgb * faces.z;
		}
	}
	// The higher parts of each picture reach farther into the next one.
	float bare = smoothstep(0.3, 0.7, share.r + (earth.g - green.g) * 0.8);
	float loose = smoothstep(0.3, 0.7, share.b + (stones.g - 0.3) * 0.7);
	float solid = smoothstep(0.35, 0.65, steep + (rock.g - 0.12) * 1.2);
	vec3 color = mix(green * tint * (0.6 + patches * 1.9), earth, bare);
	color = mix(color, stones, loose);
	color = mix(color, rock * (0.75 + patches * 1.2), solid);
	ALBEDO = color * grain * (0.35 + share.a * 0.76);
	NORMAL_MAP = mix(mix(texture(grass_normal, uv).rgb, texture(dirt_normal, uv).rgb, bare), rock_bumps, solid);
	NORMAL_MAP_DEPTH = 1.0 + solid * 0.5;
	ROUGHNESS = 1.0;
}
"""
const WATER_SHADER: String = """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color;
void fragment() {
	vec3 a = texture(ripples, UV * vec2(0.6, 0.35) + vec2(0.0, -TIME * 0.16)).rgb;
	vec3 b = texture(ripples, UV * vec2(0.9, 0.5) + vec2(0.31, -TIME * 0.1)).rgb;
	NORMAL_MAP = mix(a, b, 0.5);
	NORMAL_MAP_DEPTH = 0.7;
	float edge = smoothstep(1.0, 0.72, abs(UV.x * 2.0 - 1.0));
	ALBEDO = deep;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	ALPHA = edge * 0.78;
}
"""
## Beyond the border the ground is only looked at, so it has fewer corners.
const COARSE: int = 4
## Metres to the middle of a tile from which half as many corners do.
const FINE_UNTIL: float = 80.0
## Tiles that are simpler than their neighbours reach down this far, so that no gap shows.
const SKIRT: float = 1.2


## Draws the ground in tiles. Inside half metres, its triangles are exactly those of a
## HeightMapShape3D with the same heights.
static func add_ground(parent: Node3D, shape: TerrainShape, half: float, tile: int) -> void:
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = GROUND_SHADER
	for name: String in ["grass", "dirt", "gravel", "cliff", "grass_normal", "dirt_normal", "cliff_normal"]:
		paint.set_shader_parameter(name, load("res://assets/surfaces/%s.jpg" % name))
	paint.set_shader_parameter("ground", ImageTexture.create_from_image(shape.ground))
	paint.set_shader_parameter("side", float(shape.side))
	paint.set_shader_parameter("tint", WorldStyle.GRASS_TINT)
	var middle: int = shape.side / 2
	var around: SurfaceTool = SurfaceTool.new()
	for z: int in range(0, shape.side, tile):
		for x: int in range(0, shape.side, tile):
			var inner: bool = maxi(absi(x + tile / 2 - middle), absi(z + tile / 2 - middle)) - tile / 2 < half
			if not inner: # So few corners that all of them are one mesh.
				around.append_from(_tile(shape, x, z, tile, COARSE), 0, Transform3D.IDENTITY)
				continue
			for near: bool in [true, false]:
				var node: MeshInstance3D = MeshInstance3D.new()
				node.mesh = _tile(shape, x, z, tile, 1 if near else 2)
				node.material_override = paint
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if near:
					node.visibility_range_end = FINE_UNTIL
				else:
					node.visibility_range_begin = FINE_UNTIL
				parent.add_child(node)
	var rest: MeshInstance3D = MeshInstance3D.new()
	rest.mesh = around.commit()
	if rest.mesh.get_surface_count() == 0: # A small shape lies inside the border completely.
		rest.free()
		return
	rest.material_override = paint
	rest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(rest)


static func _tile(shape: TerrainShape, from_x: int, from_z: int, tile: int, step: int) -> ArrayMesh:
	var count: int = tile / step
	var points: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var corners: PackedInt32Array = []
	var middle: float = shape.side / 2.0
	for z: int in range(from_z, from_z + tile + 1, step):
		for x: int in range(from_x, from_x + tile + 1, step):
			points.append(Vector3(x - middle, shape.point(x, z), z - middle))
			normals.append(Vector3(shape.point(x - 1, z) - shape.point(x + 1, z), 2.0,
					shape.point(x, z - 1) - shape.point(x, z + 1)).normalized())
	for z: int in count:
		for x: int in count:
			var at: int = z * (count + 1) + x
			corners.append_array([at, at + 1, at + count + 1, at + 1, at + count + 2, at + count + 1])
	if step > 1:
		var rim: PackedInt32Array = []
		for i: int in count:
			rim.append(i)
		for i: int in count:
			rim.append(i * (count + 1) + count)
		for i: int in count:
			rim.append(count * (count + 1) + count - i)
		for i: int in count:
			rim.append((count - i) * (count + 1))
		var below: int = points.size()
		for i: int in rim:
			points.append(points[i] + Vector3.DOWN * SKIRT)
			normals.append(normals[i])
		for i: int in rim.size():
			var next: int = (i + 1) % rim.size()
			corners.append_array([rim[i], below + i, rim[next], rim[next], below + i, below + next])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = _tangents(normals)
	arrays[Mesh.ARRAY_INDEX] = corners
	# The shader works out its own coordinates, but normal maps need some.
	var uvs: PackedVector2Array = []
	uvs.resize(points.size())
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _tangents(normals: PackedVector3Array) -> PackedFloat32Array:
	var tangents: PackedFloat32Array = []
	for normal: Vector3 in normals:
		var along: Vector3 = Vector3(normal.y, -normal.x, 0.0).normalized()
		tangents.append_array([along.x, along.y, along.z, 1.0])
	return tangents


## A band of water along a line; every point carries its own height.
static func add_water(parent: Node3D, line: PackedVector3Array, width: float) -> void:
	var builder: SurfaceTool = SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var gone: float = 0.0
	for i: int in line.size():
		var along: Vector3 = line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		var across: Vector3 = Vector3(-along.z, 0.0, along.x).normalized() * width / 2.0
		if i > 0:
			gone += line[i].distance_to(line[i - 1])
		for edge: float in [0.0, 1.0]:
			builder.set_normal(Vector3.UP)
			builder.set_tangent(Plane(across.normalized(), 1.0))
			builder.set_uv(Vector2(edge, gone / width))
			builder.add_vertex(line[i] + across * (edge * 2.0 - 1.0))
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = WATER_SHADER
	paint.set_shader_parameter("ripples", load("res://assets/surfaces/sand_normal.jpg"))
	paint.set_shader_parameter("deep", WorldStyle.EARTH.darkened(0.72))
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = builder.commit()
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
