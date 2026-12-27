class_name ArenaMap
extends Node3D
## Base of all maps: bot paths, walls, doors, barrels. A map fills the lists below in
## _init, and builds itself in _build.

const HEALTH_PAD: int = -1
const BARREL_SCALE: float = 1.15
## What bullets and boots hit, by model or surface; everything else is stone.
const SURFACES: Dictionary[Variant, StringName] = {
	"container": &"metal", "container_red": &"metal", "covered_car": &"metal", "generator": &"metal",
	"crate": &"wood", "army_crate": &"wood", "army_box": &"wood", "log": &"wood", "stump": &"wood",
	"cannon": &"metal", "lamp": &"metal", "power_box": &"metal", "trash_can": &"metal", "hydrant": &"metal",
	"compressor": &"metal", "bench": &"wood", "quiver_tree": &"wood",
	"sack": &"sand", "trash_bag": &"sand", &"sand": &"sand",
	&"iron": &"metal", &"metal": &"metal", &"planks": &"wood", &"floor": &"wood",
}
const GRID_CELL: float = 0.5
const BOT_CLEARANCE: float = 0.5
const WAYPOINT_STEP: int = 4
## Metres from which a thing is worth showing on the small map.
const SHOWN_FROM: float = 1.7
## Higher edges than this stop a bot between two cells.
const BOT_STEP: float = 0.45
## Cells to look around for a free one.
const SEARCH_RINGS: int = 16
## Only bodies collide with this; see Fighter.BODY_MASK.
const BARRIER_LAYER: int = 4
## Metres below a bridge from which somebody counts as being under it.
const UNDER: float = 0.5
## Boxes that reach less than this above the ground can be stepped on.
const BOT_CLIMB_ON: float = 0.3
## Seconds a cell stays closed after a bot got stuck there.
const AVOID_TIME: float = 20.0
## Large maps: surfaces whose shadow nobody misses, and the squares for plants, which change
## to simpler models far away.
const NO_SHADOW: Array[StringName] = [&"floor", &"concrete", &"wall"]
const PLANT_PATCH: float = 27.0
## Rocks have few corners, so they are drawn in larger squares.
const ROCKS: Array[String] = ["rock_c", "cliff_"]
const ROCK_PATCH: float = 80.0

## The map goes from -half to +half on both axes.
var half: float = 20.0
## item (a Weapon.Id or HEALTH_PAD), position
var pads: Array[Array] = []
## Bots only use the first pads: weapons and health.
var bot_pads: int = 0
## How many of the last pads lie where only people get to.
var hidden_pads: int = 0
var vehicles: Array[Vector3] = []
## Outlines of buildings, x and z, for the small map.
var plans: Array[Rect2] = []
## The same for large things to hide behind.
var covers: Array[Rect2] = []
var environment: Environment
## Sky, sun and haze, by name; see WorldStyle.
var mood: StringName = &"day"
## How far the camera draws, in metres.
var view_distance: float = 120.0
## Things are drawn together in squares of this side, so that a large map only draws what
## is in view. INF draws all copies of a thing at once, which is best for small maps.
var patch: float = INF
## How thick the haze is in calm weather.
var haze: float = 0.005
## Large maps: metres at which haze begins and where it is thickest, and how much it hides
## there. Closer than that the air is clear. With x = 0 haze is used instead.
var far_haze: Vector3 = Vector3.ZERO
## Radii of the safe circle in Battle Royale: the first covers the corners of the map.
var circles: Array[float] = [34.0, 17.0, 11.0, 6.5, 3.0, 0.0]
## How much farther than on a small map bots look and walk.
var bot_reach: float = 1.0
## Metres at which bots with a real gun notice others in Battle Royale from the start on.
var bot_notice: float = 0.0
## Names of places, shown to players: where, how far it goes, name.
var places: Array[Array] = []
## The ground from above for the small map; null is a plain one.
var picture: Texture2D
## The loop that is always heard, a file in assets/audio.
var air: String = "outdoors"
var spawns: Array[Transform3D] = []
## Modes with objectives: the middles of the points A, B and C of Domination, and of the two
## places for the bomb, A and B. Open ground that bots reach; empty where no such mode is played.
var points: Array[Vector3] = []
var bomb_sites: Array[Vector3] = []
var waypoints: Array[Vector3] = []
var doors: Array[Door] = []
var barrels: Array[StaticBody3D] = []
## Places of everything to draw, by model and by surface.
var pieces: Dictionary[String, Array] = {}
var parts: Dictionary[StringName, Array] = {}

var _solids: Dictionary[String, ConcavePolygonShape3D] = {}
var _sizes: Dictionary[String, AABB] = {}
## What a model consists of: mesh, material, place in the model.
var _models: Dictionary[String, Array] = {}

## Walkable cells for bots. No place has two floors, so a 2D grid is enough.
var _grid: AStarGrid2D = AStarGrid2D.new()
## Cells closed by parked vehicles.
var _parked: Dictionary[Vector2i, bool] = {}
## Cells where a bot got stuck; see avoid.
var _avoided: Dictionary[Vector2i, bool] = {}


func _ready() -> void:
	environment = WorldStyle.add_lighting(self, mood)
	_add_air()
	_start_grid()
	_build()
	_draw_all()
	var edge: int = int(half) - WAYPOINT_STEP
	for x: int in range(-edge, edge + 1, WAYPOINT_STEP):
		for z: int in range(-edge, edge + 1, WAYPOINT_STEP):
			if _is_clear(Vector3(x, 0.0, z)) and not _grid.is_point_solid(
					Vector2i(roundi(x / GRID_CELL), roundi(z / GRID_CELL))):
				waypoints.append(on_ground(Vector3(x, 0.0, z)))


## Wind, birds or traffic, everywhere the same.
func _add_air() -> void:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	var loop: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % air).duplicate()
	loop.loop = true
	player.stream = loop
	player.volume_db = -16.0
	player.bus = &"Effects"
	player.autoplay = true
	add_child(player)


## Adds everything solid and visible, and the spawns.
func _build() -> void:
	pass


## False keeps patrolling bots away from a place.
func _is_clear(_point: Vector3) -> bool:
	return true


## Height of the ground at a place; flat maps stay at 0.
func height_at(_x: float, _z: float) -> float:
	return 0.0


## The bare ground, without bridges and platforms.
func soil_at(x: float, z: float) -> float:
	return height_at(x, z)


## What somebody at a point stands on: below a bridge that is the ground, not the bridge.
func floor_at(point: Vector3) -> float:
	var height: float = height_at(point.x, point.z)
	return height if point.y > height - UNDER else soil_at(point.x, point.z)


func on_ground(point: Vector3) -> Vector3:
	return Vector3(point.x, height_at(point.x, point.z), point.z)


## Which way the ground faces, over the size of a thing that stands on it.
func ground_normal(x: float, z: float, size: float = 0.5) -> Vector3:
	return Vector3(height_at(x - size, z) - height_at(x + size, z), size * 2.0,
			height_at(x, z - size) - height_at(x, z + size)).normalized()


## Name of the place around a point, or nothing.
func place_name(at: Vector3) -> String:
	for place: Array in places:
		if Vector2(at.x, at.z).distance_to(place[0]) < place[1]:
			return place[2]
	return ""


## What the ground is made of, for steps: grass, dirt, sand, wood, metal or stone.
func ground_at(_point: Vector3) -> StringName:
	return &"stone"


func path_between(from: Vector3, to: Vector3) -> PackedVector3Array:
	var start: Vector2i = _free_cell(from)
	var path: PackedVector3Array = []
	for point: Vector2 in _grid.get_point_path(start, _free_cell(to), true):
		path.append(Vector3(point.x, height_at(point.x, point.y), point.y))
	return path


## A random waypoint close to a place, or the place itself.
func path_end_near(place: Vector3, distance: float) -> Vector3:
	var near: Array[Vector3] = waypoints.filter(func(point: Vector3) -> bool:
		return point.distance_to(place) < distance)
	return place if near.is_empty() else near.pick_random()


## The squares of the paths of bots: all of them, the one around a place, and whether bots walk there.
func cells() -> Rect2i:
	return _grid.region


func cell_of(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x / GRID_CELL), roundi(at.z / GRID_CELL))


func is_free(cell: Vector2i) -> bool:
	return _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell)


func _start_grid() -> void:
	var cells: int = int(half / GRID_CELL)
	_grid.region = Rect2i(-cells, -cells, cells * 2 + 1, cells * 2 + 1)
	_grid.cell_size = Vector2.ONE * GRID_CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()


## Mark every cell a bot's body would touch.
func _block(box: Transform3D, size: Vector3) -> void:
	var to_box: Transform3D = box.affine_inverse()
	var reach: Vector3 = size / 2.0 + Vector3.ONE * BOT_CLEARANCE
	var wide: Vector2 = Vector2(absf(box.basis.x.x) * reach.x + absf(box.basis.z.x) * reach.z,
			absf(box.basis.x.z) * reach.x + absf(box.basis.z.z) * reach.z)
	var middle: Vector2 = Vector2(box.origin.x, box.origin.z)
	var from: Vector2i = Vector2i(((middle - wide) / GRID_CELL).floor())
	var to: Vector2i = Vector2i(((middle + wide) / GRID_CELL).ceil()) + Vector2i.ONE
	var cells: Rect2i = Rect2i(from, to - from).intersection(_grid.region)
	for x: int in range(cells.position.x, cells.end.x):
		for y: int in range(cells.position.y, cells.end.y):
			var local: Vector3 = to_box * Vector3(x * GRID_CELL, box.origin.y, y * GRID_CELL)
			if absf(local.x) < reach.x and absf(local.z) < reach.z:
				_grid.set_point_solid(Vector2i(x, y))


## Bots go around a place for a while.
func avoid(at: Vector3) -> void:
	var middle: Vector2i = Vector2i(roundi(at.x / GRID_CELL), roundi(at.z / GRID_CELL))
	var closed: Array[Vector2i] = []
	var cells: Array[Vector2i] = [middle, middle + Vector2i.UP, middle + Vector2i.DOWN,
			middle + Vector2i.LEFT, middle + Vector2i.RIGHT]
	for cell: Vector2i in cells:
		if _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell):
			_grid.set_point_solid(cell)
			_avoided[cell] = true
			closed.append(cell)
	await get_tree().create_timer(AVOID_TIME, false, true).timeout
	for cell: Vector2i in closed:
		if _avoided.erase(cell): # Otherwise somebody parked there.
			_grid.set_point_solid(cell, false)


func _is_deck(cell: Vector2i) -> bool:
	var at: Vector2 = Vector2(cell) * GRID_CELL
	return height_at(at.x, at.y) > soil_at(at.x, at.y) + UNDER


func _free_cell(at: Vector3) -> Vector2i:
	var under: bool = at.y < height_at(at.x, at.z) - UNDER
	var cell: Vector2i = Vector2i(roundi(at.x / GRID_CELL), roundi(at.z / GRID_CELL))
	var end: Vector2i = _grid.region.end - Vector2i.ONE
	cell = cell.clamp(_grid.region.position, end)
	for ring: int in SEARCH_RINGS:
		for x: int in range(-ring, ring + 1):
			for y: int in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) < ring:
					continue # Already seen.
				var near: Vector2i = (cell + Vector2i(x, y)).clamp(_grid.region.position, end)
				# The grid knows bridges, not what is below them.
				if not _grid.is_point_solid(near) and not (under and _is_deck(near)):
					return near
	return cell


## Four invisible walls around the map.
func _add_bounds(height: float) -> void:
	for side: int in 4:
		var turned: Basis = Basis(Vector3.UP, side * PI / 2.0)
		_add_box(turned * Vector3(0.0, height / 2.0, -half), Vector3(half * 2.0, height, 1.2),
				side * 90.0)


func _add_barrel(at: Vector3) -> void:
	var model: Node3D = (preload("res://assets/world/barrel.glb") as PackedScene).instantiate()
	model.scale = Vector3.ONE * BARREL_SCALE
	model.rotation.y = at.x
	var size: Vector3 = Vector3(0.56, 0.88, 0.56) * BARREL_SCALE
	var body: StaticBody3D = StaticBody3D.new()
	body.position = at
	body.set_meta(&"surface", &"metal")
	body.add_child(model)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var tube: CylinderShape3D = CylinderShape3D.new()
	tube.radius = size.z / 2.0
	tube.height = size.y
	shape.shape = tube
	shape.position.y = size.y / 2.0
	body.add_child(shape)
	add_child(body)
	barrels.append(body)
	_block(body.transform, size)


## Fills a box with copies of a real thing, side by side and on top of each other, and makes
## the box solid. Count is how many go along x, y and z.
func _stack(piece: String, at: Vector3, turn: float, size: Vector3, count: Vector3i = Vector3i.ONE) -> void:
	var bounds: AABB = _piece_bounds(piece)
	var part: Vector3 = size / Vector3(count)
	var fit: Vector3 = part / bounds.size
	var place: Transform3D = WorldStyle.place(at, turn, Vector3.ONE)
	for i: int in count.x * count.y * count.z:
		var cell: Vector3 = Vector3(i % count.x, i / count.x % count.y, i / (count.x * count.y))
		var middle: Vector3 = (cell + Vector3(0.5, 0.0, 0.5)) * part - Vector3(size.x, 0.0, size.z) / 2.0
		var base: Vector3 = Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
		# Every other one stands the other way round, so that they do not look like copies.
		var turned: Basis = Basis(Vector3.UP, PI * ((i + pieces.size()) % 2))
		_put(piece, place * Transform3D(turned.scaled(fit), middle - turned * (base * fit)))
	_add_box(at + Vector3.UP * size.y / 2.0, size, turn, true, SURFACES.get(piece, &"stone"))
	if maxf(size.x, size.z) > SHOWN_FROM:
		var across: bool = absf(sin(deg_to_rad(turn))) > 0.7
		var area: Vector2 = Vector2(size.z, size.x) if across else Vector2(size.x, size.z)
		covers.append(Rect2(Vector2(at.x, at.z) - area / 2.0, area))


## One part of a building set, such as "fort#Wall", solid as it looks. A set is made of
## walls with arches, so its own shape is used; bots go around the given sizes, which are
## boxes [x, width, depth] along the part.
func _set_up(piece: String, at: Vector3, turn: float, blocks: Array[Vector3], stretch: Vector3 = Vector3.ONE) -> void:
	var place: Transform3D = WorldStyle.place(at, turn, stretch)
	_put(piece, place)
	var body: StaticBody3D = StaticBody3D.new()
	body.set_meta(&"surface", &"stone")
	if not _solids.has(piece):
		var scene: Node3D = WorldStyle.open_piece("world/" + piece)
		_solids[piece] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.create_trimesh_shape()
		scene.free()
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = _solids[piece]
	shape.transform = place
	body.add_child(shape)
	add_child(body)
	for block: Vector3 in blocks:
		_block(WorldStyle.place(place * Vector3(block.x, 1.0, 0.0), turn, Vector3.ONE),
				Vector3(block.y * stretch.x, 2.0, block.z))


## Something behind @ puts the same model into another group, which is hidden on its own
## when out of view and throws no shadow.
func _put(piece: String, place: Transform3D) -> void:
	pieces.get_or_add(piece, []).append(place)


## Part of a building: seen and solid.
func _add_part(center: Vector3, size: Vector3, turn: float, surface: StringName,
		blocks_bots: bool = true) -> void:
	_add_box(center, size, turn, blocks_bots, SURFACES.get(surface, &"stone"))
	_show_part(center, size, turn, surface)


## Only seen.
func _show_part(center: Vector3, size: Vector3, turn: float, surface: StringName) -> void:
	parts.get_or_add(surface, []).append(WorldStyle.place(center, turn, size))


## Draws everything collected with _put, _stack and _show_part.
func _draw_all() -> void:
	for piece: String in pieces:
		var seen_from: float = 0.0 if is_inf(patch) else clampf(_piece_bounds(piece).size.length() * 32.0, 45.0, 400.0)
		var side: float = PLANT_PATCH if WorldStyle.LEAVES.has(piece) else patch
		if ROCKS.any(func(rock: String) -> bool: return piece.begins_with(rock)):
			side = ROCK_PATCH
		for places_of: Array in _by_patch(pieces[piece], side):
			var group: Array[Transform3D] = []
			group.assign(places_of)
			# Fronts of houses hang on solid blocks, which throw the shadow for them.
			_scatter(piece.get_slice("@", 0), group, not piece.contains("@"), seen_from)
	for surface: StringName in parts:
		for places_of: Array in _by_patch(parts[surface], patch):
			var group: Array[Transform3D] = []
			group.assign(places_of)
			_draw_boxes(group, surface)
	if not is_inf(patch):
		_join_meshes()


## Draws copies like WorldStyle.scatter, but opens every model only once. Large maps draw the
## same trees and grass in hundreds of squares.
func _scatter(piece: String, places_of: Array[Transform3D], shadows: bool, seen_from: float,
		seen_after: float = 0.0) -> void:
	if not _models.has(piece):
		var first: int = get_child_count()
		var one: Array[Transform3D] = [Transform3D.IDENTITY]
		WorldStyle.scatter(self, "world/" + piece, one)
		var found: Array[Array] = []
		while get_child_count() > first:
			var node: MultiMeshInstance3D = get_child(first)
			found.append([node.multimesh.mesh, node.material_override, node.multimesh.get_instance_transform(0)])
			node.free()
		_models[piece] = found
	for part: Array in _models[piece]:
		var many: MultiMesh = MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = part[0]
		many.instance_count = places_of.size()
		for i: int in places_of.size():
			many.set_instance_transform(i, places_of[i] * (part[2] as Transform3D))
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = part[1]
		node.visibility_range_begin = seen_after
		node.visibility_range_end = seen_from
		if not shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## Joins what is made of the same surface and lies in the same square, so that a view of a
## village takes tens of draw calls instead of hundreds.
func _join_meshes() -> void:
	var groups: Dictionary[Array, Array] = {}
	for node: Node in get_children():
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh and mesh.material_override is StandardMaterial3D and mesh.mesh.get_surface_count() == 1 \
				and mesh.visibility_range_end == 0.0: # Wires go their own way.
			var middle: Vector3 = (mesh.transform * mesh.get_aabb()).get_center()
			groups.get_or_add([mesh.material_override, floori(middle.x / patch), floori(middle.z / patch)], []).append(mesh)
	for key: Array in groups:
		var points: PackedVector3Array = []
		var normals: PackedVector3Array = []
		var corners: PackedInt32Array = []
		for mesh: MeshInstance3D in groups[key]:
			var own: Array = mesh.mesh.surface_get_arrays(0)
			var first: int = points.size()
			points.append_array(mesh.transform * (own[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			normals.append_array(Transform3D(mesh.basis, Vector3.ZERO) * (own[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			for corner: int in own[Mesh.ARRAY_INDEX]:
				corners.append(first + corner)
			mesh.free()
		var joined: MeshInstance3D = _make_mesh(points, normals, corners, key[0])
		if NO_SHADOW.any(func(surface: StringName) -> bool: return WorldStyle.surface(surface) == key[0]):
			joined.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_mesh(points: PackedVector3Array, normals: PackedVector3Array, corners: PackedInt32Array,
		paint: Material) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	add_child(node)
	return node


## Many boxes as one mesh. Their pictures are laid on by position, so points and normals
## are enough; putting them together here takes a tenth of the time of a SurfaceTool.
func _draw_boxes(places_of: Array[Transform3D], surface: StringName) -> void:
	var box: Array = BoxMesh.new().get_mesh_arrays()
	var points: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var corners: PackedInt32Array = []
	for place: Transform3D in places_of:
		var first: int = points.size()
		points.append_array(place * (box[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		normals.append_array(Transform3D(place.basis.orthonormalized(), Vector3.ZERO)
				* (box[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		for corner: int in box[Mesh.ARRAY_INDEX]:
			corners.append(first + corner)
	_make_mesh(points, normals, corners, WorldStyle.surface(surface))


## Splits places into groups that lie close together.
func _by_patch(all: Array, side: float) -> Array[Array]:
	if is_inf(patch):
		return [all]
	var groups: Dictionary[Vector2i, Array] = {}
	for place: Transform3D in all:
		groups.get_or_add(Vector2i(floori(place.origin.x / side), floori(place.origin.z / side)), []).append(place)
	return Array(groups.values(), TYPE_ARRAY, &"", null)


func set_barrel(index: int, present: bool) -> void:
	barrels[index].visible = present
	(barrels[index].get_child(1) as CollisionShape3D).set_deferred(&"disabled", not present)


## Bots walk around parked vehicles, wherever they are left.
func set_blocked(at: Vector3, radius: float, blocked: bool) -> void:
	var middle: Vector2i = Vector2i(roundi(at.x / GRID_CELL), roundi(at.z / GRID_CELL))
	var reach: int = ceili(radius / GRID_CELL)
	for x: int in range(-reach, reach + 1):
		for y: int in range(-reach, reach + 1):
			var cell: Vector2i = middle + Vector2i(x, y)
			if Vector2(x, y).length() * GRID_CELL > radius or not _grid.is_in_boundsv(cell):
				continue
			if blocked and (not _grid.is_point_solid(cell) or _avoided.erase(cell)):
				_parked[cell] = true
				_grid.set_point_solid(cell)
			elif not blocked and _parked.erase(cell):
				_grid.set_point_solid(cell, false)


func _piece_bounds(piece: String) -> AABB:
	if _sizes.has(piece):
		return _sizes[piece]
	var scene: Node3D = WorldStyle.open_piece("world/" + piece)
	var bounds: AABB = AABB()
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		bounds = bounds.merge(mesh.transform * mesh.get_aabb())
	scene.free()
	_sizes[piece] = bounds
	return bounds


## Holds bodies back; shots and grenades pass.
func _add_barrier(center: Vector3, size: Vector3, turn_degrees: float, blocks_bots: bool = true) -> void:
	_add_box(center, size, turn_degrees, blocks_bots)
	(get_child(-1) as StaticBody3D).collision_layer = BARRIER_LAYER


func _add_box(center: Vector3, size: Vector3, turn_degrees: float, blocks_bots: bool = true,
		surface: StringName = &"stone") -> void:
	var body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.set_meta(&"surface", surface)
	body.position = center
	body.rotation_degrees.y = turn_degrees
	add_child(body)
	if blocks_bots and center.y + size.y / 2.0 > height_at(center.x, center.z) + BOT_CLIMB_ON:
		_block(body.transform, size)
