class_name DropLand
extends Node3D
## What lies around a map, seen from a plane: maps end a little behind their border, which
## nobody notices on the ground. Only shown from up there.

## Metres to the edge, where the land has long become one with the haze.
const FAR: float = 1500.0
## Metres below the map, so that the two never flicker.
const DEEP: float = 0.6
## Blocks of a city: metres from street to street, streets, blocks to each side, and heights.
const BLOCK: float = 27.0
const STREET: float = 8.0
const BLOCKS: int = 9
const HEIGHTS: Vector2 = Vector2(8.0, 17.0)

## Dark spots are woods. The land is lit by the plain colour of its picture.
const SHADER: String = """
shader_type spatial;
render_mode fog_disabled, shadows_disabled;
uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color;
uniform vec3 wood : source_color;
uniform vec3 haze : source_color;
uniform float wooded;
uniform vec2 reach;
varying vec3 at;
float speck(vec2 cell) { return fract(sin(dot(cell, vec2(41.3, 289.1))) * 4375.5); }
float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 part = smoothstep(vec2(0.0), vec2(1.0), p - cell);
	return mix(mix(speck(cell), speck(cell + vec2(1.0, 0.0)), part.x),
			mix(speck(cell + vec2(0.0, 1.0)), speck(cell + vec2(1.0, 1.0)), part.x), part.y);
}
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 near = texture(ground, at.xz / 9.0).rgb;
	vec3 wide = texture(ground, at.xz / 61.0 + 0.3).rgb;
	vec3 land = mix(near, wide, 0.5) * tint;
	float spots = cloud(at.xz / 130.0) * 0.6 + cloud(at.xz / 37.0) * 0.28 + cloud(at.xz / 9.0) * 0.12;
	float trees = smoothstep(0.4, 0.45, spots) * wooded;
	land = mix(land, wood * (0.45 + cloud(at.xz / 4.0) * 0.9), trees);
	float away = length(at.xz - CAMERA_POSITION_WORLD.xz);
	float mist = 1.0 - exp(-away * away / (reach.x * reach.x));
	ALBEDO = land * (1.0 - mist);
	EMISSION = haze * mist;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = 1.0 - smoothstep(reach.y * 0.45, reach.y, length(at.xz));
}
"""


func _init(map: ArenaMap) -> void:
	var look: Array = WorldStyle.LAND_AROUND[map.mood]
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = SHADER
	paint.set_shader_parameter(&"ground", load("res://assets/surfaces/%s.jpg" % look[0]))
	paint.set_shader_parameter(&"tint", look[1])
	paint.set_shader_parameter(&"wood", WorldStyle.FAR_WOOD)
	paint.set_shader_parameter(&"wooded", look[2])
	paint.set_shader_parameter(&"haze", WorldStyle.MOODS[map.mood][4])
	paint.set_shader_parameter(&"reach", Vector2(700.0, FAR))
	paint.render_priority = Material.RENDER_PRIORITY_MIN
	var disc: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE * FAR * 2.0
	disc.mesh = plane
	disc.material_override = paint
	disc.position.y = -DEEP
	add_child(disc)
	if look[3]:
		_build_city(map.half)


## Plain houses in rows, for a map between tall houses.
func _build_city(half: float) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 9
	var houses: Dictionary[StringName, Array] = {&"brick": [], &"factory": [], &"plaster": []}
	var roofs: Array[Transform3D] = []
	for x: int in range(-BLOCKS, BLOCKS + 1):
		for z: int in range(-BLOCKS, BLOCKS + 1):
			var middle: Vector2 = Vector2(x, z) * (BLOCK + STREET)
			if maxf(absf(middle.x), absf(middle.y)) < half + BLOCK * 0.5 + 2.0 or random.randf() < 0.08:
				continue
			for part: int in 2: # Two houses share a block.
				var high: float = random.randf_range(HEIGHTS.x, HEIGHTS.y)
				var size: Vector3 = Vector3(BLOCK, high, BLOCK / 2.0 - 0.2)
				var at: Vector3 = Vector3(middle.x, high / 2.0 - DEEP, middle.y + (part - 0.5) * BLOCK / 2.0)
				(houses[houses.keys()[random.randi() % 3]] as Array).append(Transform3D(Basis.from_scale(size), at))
				roofs.append(Transform3D(Basis.from_scale(Vector3(size.x - 0.8, 0.3, size.z - 0.8)), at + Vector3.UP * high / 2.0))
	for surface: StringName in houses:
		_add_boxes(houses[surface], surface)
	_add_boxes(roofs, &"concrete")


func _add_boxes(places: Array, surface: StringName) -> void:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = BoxMesh.new()
	many.instance_count = places.size()
	for i: int in places.size():
		many.set_instance_transform(i, places[i])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = WorldStyle.surface(surface)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
