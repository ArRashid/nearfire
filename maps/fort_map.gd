class_name FortMap
extends HouseMap
## "Old Fort": a desert fortress. A walled square in the middle with two gates and two gaps,
## and huts in the corners of the outer yard. Everything inside is placed twice, the second
## time rotated by 180 degrees around the middle.

const BOUNDS_HEIGHT: float = 12.0
## part, places [x along the side, stretch] for two kinds of sides, seen from inside.
const NICHES: Array[Array] = [["Wall", -14.8, 1.02], ["Arcade", 0.0, 1.02], ["Wall", 14.8, 1.02]]
const GATED: Array[Array] = [["Wall", -14.9, 1.02], ["Gate", -3.7, 1.0], ["Short", 3.7, 1.0], ["Wall", 14.9, 1.02]]
## Half the depth of each part, to line up their inner faces.
const DEPTH: Dictionary[String, float] = {"Wall": 2.086, "Arcade": 1.683, "Gate": 1.336, "Short": 1.275}
## The walls of the middle square: part, position, turn, what blocks bots.
const SQUARE: Array[Array] = [
	["Gate", Vector3(-10.0, 0.0, 0.0), 90.0, [Vector3(-2.5, 2.4, 2.9), Vector3(2.5, 2.4, 2.9)]],
	["Short", Vector3(-10.0, 0.0, -7.4), 90.0, [Vector3(0.0, 7.4, 2.55)]],
	["Slits", Vector3(2.7, 0.0, -11.0), 0.0, [Vector3(0.0, 14.8, 2.55)]],
]
const HUT: Array[String] = [
	"+D+W+",
	"W   #",
	"+#+o+",
	"#   D",
	"+W+#+",
]
const STORE: Array[String] = [
	"+W+#+",
	"W   #",
	"+D+W+",
]
## model, position, turn, size of the solid box in metres, how many
const COVER: Array[Array] = [
	["boulder", Vector3(-4.6, 0.0, -5.0), 35.0, Vector3(3.0, 1.5, 1.6), Vector3i.ONE],
	["boulder", Vector3(16.5, 0.0, -9.5), 110.0, Vector3(3.4, 1.7, 1.9), Vector3i.ONE],
	["boulder", Vector3(-17.5, 0.0, 6.5), 15.0, Vector3(2.6, 1.2, 1.5), Vector3i.ONE],
	["cannon", Vector3(3.4, 0.0, -2.6), 140.0, Vector3(1.35, 0.95, 2.5), Vector3i.ONE],
	["sack", Vector3(0.0, 0.0, -5.4), 90.0, Vector3(0.75, 0.9, 2.3), Vector3i(1, 5, 5)],
	["sack", Vector3(7.0, 0.0, 1.2), 0.0, Vector3(0.75, 0.9, 2.3), Vector3i(1, 5, 5)],
	["sack", Vector3(-14.8, 0.0, -1.0), 0.0, Vector3(0.75, 0.9, 2.3), Vector3i(1, 5, 5)],
	["army_crate", Vector3(8.0, 0.0, -8.6), 12.0, Vector3(1.5, 1.4, 1.5), Vector3i(1, 2, 1)],
	["crate", Vector3(4.5, 0.0, -16.5), 25.0, Vector3(1.75, 1.8, 1.75), Vector3i(2, 3, 1)],
	["crate", Vector3(-7.5, 0.0, -15.5), 80.0, Vector3(1.75, 1.2, 1.75), Vector3i(2, 2, 1)],
]
const TREES: Array[Vector3] = [Vector3(-12.4, 0.0, -10.0), Vector3(20.8, 0.0, -13.6), Vector3(-1.6, 0.0, -14.0)]
const BUSHES: Array[Vector3] = [Vector3(-21.6, 0.0, -10.5), Vector3(-20.8, 0.0, 1.8), Vector3(9.4, 0.0, -21.3),
		Vector3(13.4, 0.0, -14.4), Vector3(-6.5, 0.0, -21.8), Vector3(21.4, 0.0, -4.6), Vector3(-7.9, 0.0, 2.6)]
const TRUNK: Vector3 = Vector3(0.4, 4.0, 0.4)
const STARTS: Array[Vector3] = [Vector3(20.5, 0.1, 3.5), Vector3(21.3, 0.1, -21.0),
		Vector3(0.5, 0.1, -20.0), Vector3(-12.6, 0.1, -20.5)]
const BARRELS: Array[Vector3] = [Vector3(12.6, 0.0, -5.0), Vector3(-7.6, 0.0, -9.0)]


func _init() -> void:
	half = 23.0
	mood = &"desert"
	air = "desert"
	var twice: Array[Array] = [
		[Weapon.Id.RIFLE, Vector3(-16.0, 0.0, -18.5)],
		[Weapon.Id.SCATTER, Vector3(17.5, 0.0, -18.5)],
		[Weapon.Id.RIFLE, Vector3(8.0, 0.0, -5.0)],
		[Weapon.Id.SCATTER, Vector3(-17.0, 0.0, -7.0)],
		[HEALTH_PAD, Vector3(-19.0, 0.0, -15.5)],
		[Weapon.Id.GRENADE, Vector3(-16.0, 0.0, -15.5)],
		[Item.MEDKIT, Vector3(14.5, 0.0, -18.5)],
		[Item.AMMO, Vector3(-6.5, 0.0, 0.8)],
		[Item.AMMO, Vector3(7.0, 0.0, -14.0)],
		[Item.SCOPE_2X, Vector3(-19.0, 0.0, -18.5)],
		[Item.SCOPE_4X, Vector3(19.5, 0.0, -7.0)],
		[Item.COMPENSATOR, Vector3(2.0, 0.0, -14.2)],
		[Item.GRIP, Vector3(-19.5, 0.0, -3.5)],
		[Item.LONG_MAGAZINE, Vector3(10.0, 0.0, -18.0)],
		[Item.MEDKIT, Vector3(-2.0, 0.0, -8.5)],
	]
	pads = [[Weapon.Id.MARKSMAN, Vector3.ZERO]]
	for entry: Array in twice:
		pads.append(entry)
		pads.append([entry[0], -(entry[1] as Vector3)])
	bomb_sites = [Vector3(-14.0, 0.0, -13.0), Vector3(4.5, 0.0, -7.5)]
	bot_pads = 11
	points = [Vector3(17.0, 0.0, 9.5), Vector3(-1.0, 0.0, 3.0), Vector3(-17.0, 0.0, -9.5)]


func _build() -> void:
	_flat_roofs = true
	_floor = &"sandstone"
	_build_ground()
	_build_walls()
	for turn: float in [0.0, 180.0]:
		_build_house(HUT, Vector3(-20.5, 0.0, -20.0), turn, &"sandstone")
		_build_house(STORE, Vector3(13.0, 0.0, -20.0), turn, &"sandstone")
		_build_yard(turn)
	for start: Vector3 in STARTS:
		for side: float in [1.0, -1.0]:
			var at: Vector3 = Vector3(start.x * side, start.y, start.z * side)
			spawns.append(Transform3D(Basis(Vector3.UP, atan2(at.x, at.z)), at))


func _build_ground() -> void:
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(half * 2.0 + 8.0, 1.0, half * 2.0 + 8.0), 0.0, true, &"sand")
	_show_part(Vector3(0.0, -0.05, 0.0), Vector3(240.0, 0.1, 240.0), 0.0, &"sand")
	# The middle is paved; sand has covered the edges.
	for x: int in range(-3, 4):
		for z: int in range(-3, 4):
			if absi(x) + absi(z) < 5 and (x * 7 + z * 3) % 5 != 1:
				_show_part(Vector3(x * 2.4, 0.0, z * 2.4), Vector3(2.36, 0.02, 2.36), 0.0, &"cobble")


func ground_at(point: Vector3) -> StringName:
	return &"stone" if _is_indoors(point) or point.length() < 6.0 else &"sand"


func _build_walls() -> void:
	_add_bounds(BOUNDS_HEIGHT)
	for side: int in 4:
		var turn: float = side * 90.0
		var turned: Basis = Basis(Vector3.UP, deg_to_rad(turn))
		for entry: Array in (GATED if side % 2 else NICHES):
			var part: String = entry[0]
			# The niches look to the other side than their front.
			_put("fort#" + part, WorldStyle.place(turned * Vector3(entry[1], 0.0, -half - DEPTH[part]),
					turn + (180.0 if part == "Arcade" else 0.0), Vector3(entry[2], 1.0, 1.0)))
		var corner: Vector3 = Vector3(-1.0, 0.0, -1.0)
		if side % 2:
			_put("fort#Tower", WorldStyle.place(turned * corner * (half + 5.6), turn, Vector3.ONE))
		else:
			_put("fort#Corner", WorldStyle.place(turned * corner * (half + 2.2), turn, Vector3.ONE))
		for i: int in 3: # What is seen of the desert through the gates.
			var out: Vector3 = turned * Vector3(i * 7.0 - 11.0, 0.0, -half - 12.0 - i * 5.0)
			_put("boulder", WorldStyle.place(out, i * 70.0 + turn, Vector3.ONE * (1.6 + i)))
	for turn: float in [0.0, 180.0]:
		var turned: Basis = Basis(Vector3.UP, deg_to_rad(turn))
		for entry: Array in SQUARE:
			var blocks: Array[Vector3] = []
			blocks.assign(entry[3])
			_set_up("fort#" + entry[0], turned * (entry[1] as Vector3), float(entry[2]) + turn, blocks)
			for block: Vector3 in blocks:
				var middle: Vector3 = turned * ((entry[1] as Vector3) + Vector3(block.x, 0.0, 0.0).rotated(
						Vector3.UP, deg_to_rad(entry[2])))
				var size: Vector2 = Vector2(block.y, block.z) if entry[2] == 0.0 else Vector2(block.z, block.y)
				plans.append(Rect2(Vector2(middle.x, middle.z) - size / 2.0, size))


func _build_yard(half_turn: float) -> void:
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(half_turn))
	for entry: Array in COVER:
		_stack(entry[0], turned * (entry[1] as Vector3), float(entry[2]) + half_turn, entry[3], entry[4])
	for i: int in TREES.size():
		var at: Vector3 = turned * TREES[i]
		_put("quiver_tree", WorldStyle.place(at, i * 130.0 + half_turn, Vector3.ONE * (1.35 + i * 0.12)))
		_add_box(at + Vector3.UP * TRUNK.y / 2.0, TRUNK, half_turn, true, &"wood")
	for i: int in BUSHES.size():
		_put("quiver_bush", WorldStyle.place(turned * BUSHES[i], i * 80.0 + half_turn, Vector3.ONE * (0.7 + i % 3 * 0.2)))
	for spot: Vector3 in BARRELS:
		_add_barrel(turned * spot)


func _is_clear(point: Vector3) -> bool:
	for entry: Array in COVER:
		var at: Vector3 = entry[1]
		if point.distance_to(at) < 2.0 or point.distance_to(-at) < 2.0:
			return false
	return true
