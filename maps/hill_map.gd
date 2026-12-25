class_name HillMap
extends HouseMap
## Base of maps with hills. The same heights are drawn, walked on and asked for.

## Metres per piece of drawn ground.
const TILE: int = 64
## Bots do not climb more metres per metre than this.
const BOT_CLIMB: float = 0.82
## The same for a single triangle; Fighter.STEEPEST is an angle and allows 1.07.
const BODY_CLIMB: float = 0.98
const TUFT_PATCH: float = 13.5
## Trees are drawn in squares of this side; those beyond the border in larger ones.
const WOOD_SQUARE: float = 24.0
const WOOD_SQUARE_OUT: float = 64.0
## Metres up to which trees are drawn with all branches, and with few.
const WOOD_NEAR: float = 30.0
const WOOD_MID: float = 72.0
## Far away a small tree is a large one made smaller: kind, size. They share a picture.
const FAR_STAND_INS: Dictionary[String, Array] = {"pine#Small": ["pine#", Vector3(0.6, 0.48, 0.6)]}
## Of a hundred tufts; the rest is grass.
const FERNS: int = 30

var shape: TerrainShape
## Flat or sloping things to walk on above the ground, such as bridges: outline, height at
## its smaller and at its larger end, true if it slopes along x.
var decks: Array[Array] = []

## See WorldStyle.add_far_trees.
var _far_trees: Array[Array] = []


func height_at(x: float, z: float) -> float:
	var height: float = shape.height_at(x, z)
	for deck: Array in decks:
		var area: Rect2 = deck[0]
		if area.has_point(Vector2(x, z)):
			var share: float = (x - area.position.x) / area.size.x if deck[3] else (z - area.position.y) / area.size.y
			height = maxf(height, lerpf(deck[1], deck[2], share))
	return height


func soil_at(x: float, z: float) -> float:
	return shape.height_at(x, z)


## The lowest ground below something that stands on a slope, so that it never floats.
func _footing(at: Vector2, reach: float) -> Vector3:
	var low: float = height_at(at.x, at.y)
	for turn: int in 6:
		var spot: Vector2 = at + Vector2.from_angle(turn * TAU / 6.0) * reach
		low = minf(low, height_at(spot.x, spot.y))
	return Vector3(at.x, low, at.y)


func _build_terrain() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.set_meta(&"surface", &"grass")
	var solid: CollisionShape3D = CollisionShape3D.new()
	var heights: HeightMapShape3D = HeightMapShape3D.new()
	heights.map_width = shape.side + 1
	heights.map_depth = shape.side + 1
	heights.map_data = shape.heights
	solid.shape = heights
	body.add_child(solid)
	add_child(body)
	TerrainStyle.add_ground(self, shape, half, TILE)
	_close_steep_places()


## Bots neither climb rocks nor step off high edges.
func _close_steep_places() -> void:
	var edge: int = int(half)
	var per_metre: int = int(1.0 / GRID_CELL)
	for z: int in range(-edge, edge + 1):
		for x: int in range(-edge, edge + 1):
			if shape.steepness(x + shape.side / 2, z + shape.side / 2) > BOT_CLIMB:
				_grid.fill_solid_region(Rect2i(x * per_metre - 1, z * per_metre - 1, per_metre + 1,
						per_metre + 1).intersection(_grid.region))
			# One steep piece of ground between gentle corners stops a body too.
			if shape.steepest(x + shape.side / 2, z + shape.side / 2) > BODY_CLIMB:
				_grid.fill_solid_region(Rect2i(x * per_metre, z * per_metre, per_metre + 1,
						per_metre + 1).intersection(_grid.region))


## Something to walk on: see decks. It is solid down to the given depth.
func _add_deck(area: Rect2, from: float, to: float, along_x: bool, surface: StringName, depth: float) -> void:
	var long: float = area.size.x if along_x else area.size.y
	var wide: float = area.size.y if along_x else area.size.x
	var slope: float = atan2(to - from, long)
	var middle: Vector2 = area.get_center()
	# Its own z axis runs up along the slope.
	var turned: Basis = Basis(Vector3.UP, PI / 2.0 if along_x else 0.0) * Basis(Vector3.RIGHT, -slope)
	var place: Transform3D = Transform3D(turned, Vector3(middle.x, (from + to) / 2.0, middle.y))
	place = place.translated_local(Vector3.DOWN * depth / 2.0)
	var size: Vector3 = Vector3(wide, depth, long / cos(slope))
	var body: StaticBody3D = StaticBody3D.new()
	body.set_meta(&"surface", SURFACES.get(surface, &"stone"))
	var solid: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	solid.shape = box
	body.add_child(solid)
	body.transform = place
	add_child(body)
	parts.get_or_add(surface, []).append(Transform3D(place.basis.scaled_local(size), place.origin))
	decks.append([area, from, to, along_x])


## Call this after the last deck.
func _close_deck_edges() -> void:
	for deck: Array in decks:
		var area: Rect2 = (deck[0] as Rect2).grow(1.0)
		for x: int in range(floori(area.position.x / GRID_CELL), ceili(area.end.x / GRID_CELL) + 1):
			for z: int in range(floori(area.position.y / GRID_CELL), ceili(area.end.y / GRID_CELL) + 1):
				var here: float = height_at(x * GRID_CELL, z * GRID_CELL)
				for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					if absf(height_at((x + step.x) * GRID_CELL, (z + step.y) * GRID_CELL) - here) > BOT_STEP:
						_grid.set_point_solid(Vector2i(x, z))


func ground_at(point: Vector3) -> StringName:
	if _is_indoors(point):
		return &"wood"
	for deck: Array in decks:
		if (deck[0] as Rect2).has_point(Vector2(point.x, point.z)) \
				and point.y > height_at(point.x, point.z) - UNDER:
			return &"stone"
	var ground: Color = shape.ground_color(point.x, point.z)
	if ground.g > 0.5 or ground.b > 0.45:
		return &"stone"
	return &"dirt" if ground.r > 0.5 else &"grass"


## Grass wherever the ground is green. Only decoration.
func _grow_grass(count: int, woods: Callable) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 7
	var patches: Dictionary[Array, Array] = {}
	for i: int in count:
		var x: float = random.randf_range(-half, half)
		var z: float = random.randf_range(-half, half)
		var ground: Color = shape.ground_color(x, z)
		var in_wood: bool = woods.call(x, z)
		if (ground.g + ground.b > 0.3 if in_wood else ground.r + ground.g + ground.b > 0.45) \
				or _is_indoors(Vector3(x, 0.0, z)):
			continue
		var kind: String = "plants#Grass"
		if in_wood:
			kind = "plants#Fern"
			if random.randi() % 100 > FERNS:
				continue
		elif random.randi() % 60 == 0:
			kind = "plants#Weed"
		var tuft: Transform3D = WorldStyle.place(Vector3(x, shape.height_at(x, z) - 0.04, z), random.randf() * 360.0,
				Vector3(1.0, random.randf_range(0.7, 1.5), 1.0) * random.randf_range(0.7, 1.15))
		var side: float = TUFT_PATCH if kind == "plants#Grass" else TUFT_PATCH * 2.0
		patches.get_or_add([kind, floori(x / side), floori(z / side)], []).append(tuft)
	for key: Array in patches:
		var tufts: Array[Transform3D] = []
		tufts.assign(patches[key])
		_scatter(key[0], tufts, false, 27.0 if key[0] == "plants#Grass" else 36.0)


## Trees of one kind, such as "pine#" or "broad#Oak": whole ones nearby, simple ones farther
## away, and pictures on the hills around.
func _grow_trees(kind: String, all: Array[Transform3D]) -> void:
	var squares: Dictionary[Vector3i, Array] = {}
	for tree: Transform3D in all:
		var out: bool = maxf(absf(tree.origin.x), absf(tree.origin.z)) > half
		var side: float = WOOD_SQUARE_OUT if out else WOOD_SQUARE
		squares.get_or_add(Vector3i(floori(tree.origin.x / side), floori(tree.origin.z / side), int(out)), []).append(tree)
	for square: Vector3i in squares:
		var trees: Array[Transform3D] = []
		trees.assign(squares[square])
		if square.z == 0: # Nobody stands below those beyond the border.
			_scatter(kind + "Near", trees, true, WOOD_NEAR)
		_scatter(kind + "Mid", trees, false, WOOD_MID, WOOD_NEAR if square.z == 0 else 0.0)
		# Pictures take over exactly where these few branches end.
		var simple: MultiMeshInstance3D = get_child(-1)
		var middle: Vector3 = simple.get_aabb().get_center()
		var stand_in: Array = FAR_STAND_INS.get(kind, [kind, Vector3.ONE])
		var small: Array[Transform3D] = []
		for tree: Transform3D in trees:
			small.append(tree.scaled_local(stand_in[1]))
		_far_trees.append(["world/%sFar" % stand_in[0], small, middle])


## A house whose middle stands at a place; turns are multiples of 90 degrees.
func _place_house(plan: Array[String], middle: Vector3, turn: float, walls: StringName) -> void:
	var size: Vector3 = Vector3(plan[0].length() / 2, 0.0, plan.size() / 2) * CELL
	_build_house(plan, Basis(Vector3.UP, deg_to_rad(turn)).inverse() * middle - size / 2.0, turn, walls)
