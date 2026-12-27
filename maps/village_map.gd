class_name VillageMap
extends HouseMap
## "Last Village": five houses with rooms on a small green, for Battle Royale.
## Everything is placed twice, the second time rotated by 180 degrees around the middle.

const BOUNDS_HEIGHT: float = 9.0
const FENCE_BOARD: float = 0.28

## See HouseMap for the letters.
const HALL: Array[String] = [
	"+W+D+#+W+",
	"W   #   #",
	"+#+o+o+#+",
	"D       D",
	"+#+o+o+#+",
	"#   #   W",
	"+W+#+D+W+",
]
const LONG_HOUSE: Array[String] = [
	"+W+D+W+",
	"#   # #",
	"+ + + +",
	"D   o W",
	"+W+#+D+",
]
const COTTAGE: Array[String] = [
	"+D+W+",
	"W   #",
	"+#+o+",
	"#   D",
	"+W+#+",
]
## model, position, turn, size of the solid box in metres, how many
const COVER: Array[Array] = [
	["rock_b", Vector3(10.0, 0.0, 1.5), 20.0, Vector3(1.5, 1.7, 1.9), Vector3i.ONE],
	["rock_b", Vector3(4.5, 0.0, 10.5), 70.0, Vector3(3.0, 0.95, 2.6), Vector3i(2, 1, 1)],
	["rock_a", Vector3(-6.5, 0.0, 16.5), 10.0, Vector3(2.2, 0.7, 2.4), Vector3i(2, 1, 1)],
	["log", Vector3(-7.5, 0.0, 7.5), 130.0, Vector3(2.6, 1.05, 1.3), Vector3i(1, 4, 5)],
	["log", Vector3(17.5, 0.0, -4.0), 90.0, Vector3(2.6, 1.05, 1.3), Vector3i(1, 4, 5)],
	["stump", Vector3(8.5, 0.0, -2.5), 0.0, Vector3(1.2, 0.55, 1.3), Vector3i.ONE],
]
## position, turn, scale
const TREES: Array[Array] = [
	[Vector3(14.0, 0.0, 4.5), 0.0, 0.85], [Vector3(0.5, 0.0, 15.0), 30.0, 1.0],
	[Vector3(-18.5, 0.0, 11.0), 0.0, 0.8], [Vector3(12.0, 0.0, 18.5), 200.0, 0.95],
	[Vector3(-8.5, 0.0, 19.5), 90.0, 0.9],
]
const TRUNK: Vector3 = Vector3(0.5, 4.0, 0.5)
const BUSHES: Array[Vector3] = [Vector3(7.0, 0.0, 6.5), Vector3(-3.5, 0.0, 8.0), Vector3(19.0, 0.0, 7.0),
		Vector3(-13.0, 0.0, 17.5), Vector3(8.6, 0.0, 19.8), Vector3(-19.6, 0.0, 6.0), Vector3(20.3, 0.0, 14.0),
		Vector3(6.6, 0.0, 14.2)]
## Trodden paths from door to door; also placed rotated.
const PATHS: Array[Vector4] = [Vector4(0.0, 5.0, 1.5, 11.0), Vector4(1.5, 11.0, 7.5, 11.0),
		Vector4(1.5, 11.0, -7.0, 13.5), Vector4(-6.5, 0.0, -21.0, 1.0), Vector4(9.5, 7.5, 6.5, 0.0),
		Vector4(1.5, 11.0, 3.0, 21.0), Vector4(-14.5, 8.5, -13.0, 1.0)]
const PATH_WIDTH: float = 1.1
const STARTS: Array[Vector3] = [Vector3(20.0, 0.1, 1.0), Vector3(3.5, 0.1, 20.0),
		Vector3(19.5, 0.1, 19.0), Vector3(-19.5, 0.1, 18.5)]
const BARRELS: Array[Vector3] = [Vector3(7.5, 0.0, -5.5), Vector3(-9.0, 0.0, 12.0)]

var _worn: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	half = 22.0
	# Two of everything in opposite places, except what lies in the middle.
	var twice: Array[Array] = [
		[Weapon.Id.RIFLE, Vector3(10.5, 0.0, 10.5)],
		[Weapon.Id.SCATTER, Vector3(-13.0, 0.0, 10.5)],
		[Weapon.Id.RIFLE, Vector3(4.5, 0.0, 3.0)],
		[Weapon.Id.SCATTER, Vector3(2.0, 0.0, 12.5)],
		[HEALTH_PAD, Vector3(-13.0, 0.0, 13.5)],
		[Weapon.Id.GRENADE, Vector3(15.5, 0.0, 12.5)],
		[Item.MEDKIT, Vector3(15.5, 0.0, 9.5)],
		[Item.AMMO, Vector3(-1.5, 0.0, 3.0)],
		[Item.AMMO, Vector3(9.5, 0.0, 12.5)],
		[Item.SCOPE_2X, Vector3(-11.0, 0.0, 13.5)],
		[Item.MEDKIT, Vector3(-4.5, 0.0, 3.0)],
		[Item.COMPENSATOR, Vector3(12.5, 0.0, 12.5)],
		[Item.GRIP, Vector3(-15.0, 0.0, 6.5)],
		[Item.LONG_MAGAZINE, Vector3(1.5, 0.0, 3.0)],
		[Weapon.Id.GRENADE, Vector3(-4.0, 0.0, 13.0)],
	]
	pads = [[Weapon.Id.MARKSMAN, Vector3.ZERO]]
	for entry: Array in twice:
		pads.append(entry)
		pads.append([entry[0], -(entry[1] as Vector3)])
	bomb_sites = [Vector3(-3.5, 0.0, -17.2), Vector3(12.5, 0.0, -4.5)]
	bot_pads = 11
	points = [Vector3(13.0, 0.0, -3.5), Vector3(-5.0, 0.0, 9.5), Vector3(-13.0, 0.0, 3.5)]


func _build() -> void:
	_posts = &"wall"
	_worn.frequency = 0.35
	_worn.seed = 3
	_build_ground()
	_build_fence()
	_add_bounds(BOUNDS_HEIGHT)
	_build_house(HALL, Vector3(-6.0, 0.0, -4.5), 0.0, &"brick")
	for turn: float in [0.0, 180.0]:
		_build_house(LONG_HOUSE, Vector3(8.0, 0.0, 8.0), turn, &"plaster")
		_build_house(COTTAGE, Vector3(-16.0, 0.0, 9.0), turn, &"planks")
		_build_cover(turn)
		for spot: Vector3 in BARRELS:
			_add_barrel(spot.rotated(Vector3.UP, deg_to_rad(turn)))
	for start: Vector3 in STARTS:
		for side: float in [1.0, -1.0]:
			var at: Vector3 = Vector3(start.x * side, start.y, start.z * side)
			spawns.append(Transform3D(Basis(Vector3.UP, atan2(at.x, at.z)), at))
	_grow_plants()


func _build_ground() -> void:
	WorldStyle.add_meadow(self, half * 14.0, half, _bareness)
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(half * 2.0, 1.0, half * 2.0), 0.0, true, &"grass")


## 0 is grass, 1 is bare earth.
func _bareness(at: Vector2) -> float:
	var near: float = 100.0
	for path: Vector4 in PATHS:
		for side: float in [1.0, -1.0]:
			near = minf(near, at.distance_to(Geometry2D.get_closest_point_to_segment(
					at, Vector2(path.x, path.y) * side, Vector2(path.z, path.w) * side)))
	return clampf(1.4 - near / PATH_WIDTH + _worn.get_noise_2dv(at) * 0.9, 0.0, 1.0)


func ground_at(point: Vector3) -> StringName:
	if _is_indoors(point):
		return &"wood"
	return &"dirt" if _bareness(Vector2(point.x, point.z)) > 0.5 else &"grass"


## Boards of uneven height on posts, all around.
func _build_fence() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	for side: int in 4:
		var turn: float = side * 90.0
		var turned: Basis = Basis(Vector3.UP, deg_to_rad(turn))
		for i: int in int(half * 2.0 / FENCE_BOARD):
			var height: float = 1.75 + random.randf_range(-0.07, 0.07)
			_show_part(turned * Vector3((i + 0.5) * FENCE_BOARD - half, height / 2.0 + 0.06, -half + 0.55),
					Vector3(FENCE_BOARD - 0.02, height, 0.03), turn, &"planks")
		for rail: float in [0.5, 1.45]:
			_show_part(turned * Vector3(0.0, rail, -half + 0.6), Vector3(half * 2.0, 0.09, 0.05), turn, &"planks")
		for i: int in int(half):
			_show_part(turned * Vector3(i * 2.0 - half + 1.0, 0.95, -half + 0.5), Vector3(0.11, 1.9, 0.1), turn, &"planks")


## Only decoration, but the same on every device.
func _grow_plants() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 7
	var patches: Dictionary[Vector2i, Array] = {}
	for i: int in 1500:
		var at: Vector3 = Vector3(random.randf_range(-half, half), 0.0, random.randf_range(-half, half))
		if ground_at(at) == &"grass" and not _is_indoors(at * 0.96):
			var tuft: Transform3D = WorldStyle.place(at, random.randf() * 360.0,
					Vector3(1.0, random.randf_range(0.45, 0.85), 1.0) * random.randf_range(1.0, 1.5))
			patches.get_or_add(Vector2i((at / 11.0).floor().x, (at / 11.0).floor().z), []).append(tuft)
	for patch: Array in patches.values():
		var tufts: Array[Transform3D] = []
		tufts.assign(patch)
		WorldStyle.scatter(self, "world/plants#Grass", tufts, false, 26.0)
	for side: int in 4: # The wood behind the fence, one side at a time so that the others are not drawn.
		var wood: Array[Transform3D] = []
		for i: int in 8:
			var along: float = (i - 3.5) * 6.2 + random.randf_range(-1.5, 1.5)
			wood.append(WorldStyle.place(Vector3(along, 0.0, -half - random.randf_range(4.0, 9.0)).rotated(
					Vector3.UP, side * PI / 2.0), random.randf() * 360.0, Vector3.ONE * random.randf_range(1.0, 1.45)))
		WorldStyle.add_forest(self, "world/broad#Oak" if side % 2 == 0 else "world/pine#", wood, 17.0, 45.0)
	for turn: float in [0.0, 180.0]:
		for spot: Vector3 in BUSHES:
			_put("broad#Round", WorldStyle.place(spot.rotated(Vector3.UP, deg_to_rad(turn)), random.randf() * 360.0,
					Vector3.ONE * random.randf_range(0.8, 1.15)))


func _build_cover(half_turn: float) -> void:
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(half_turn))
	for entry: Array in COVER:
		_stack(entry[0], turned * (entry[1] as Vector3), float(entry[2]) + half_turn, entry[3], entry[4])
	for tree: Array in TREES:
		var at: Vector3 = turned * (tree[0] as Vector3)
		_put("broad#OakNear", WorldStyle.place(at, float(tree[1]) + half_turn, Vector3.ONE * float(tree[2])))
		_add_box(at + Vector3.UP * TRUNK.y / 2.0, TRUNK, half_turn, true, &"wood")
