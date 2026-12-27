class_name StreetMap
extends HouseMap
## "Brick Street": a crossroads between tall houses, with a factory hall to walk through on
## two corners. Everything inside is placed twice, the second time rotated by 180 degrees.

const FLOOR_HEIGHT: float = 3.0
const FLOORS: int = 3
const ROAD: float = 4.0
const WALK: float = 6.4
## Of the closed block of flats: corner, and how many three metre parts along x and z.
const FLATS: Vector3 = Vector3(-18.5, 0.0, -15.5)
const FLATS_PARTS: Vector2i = Vector2i(4, 3)
const HALL_AT: Vector3 = Vector3(6.5, 0.0, -15.5)
const HALL: Array[String] = [
	"+W+D+W+W+",
	"W       #",
	"+ +#+ + +",
	"D   #   D",
	"+ + + + +",
	"W       W",
	"+W+W+D+W+",
]
## model, position, turn, size of the solid box in metres, how many
const COVER: Array[Array] = [
	["covered_car", Vector3(-2.6, 0.0, -10.5), 4.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	["covered_car", Vector3(12.5, 0.0, -2.7), 86.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	["road_block", Vector3(1.8, 0.0, -5.6), 12.0, Vector3(1.56, 1.11, 0.44), Vector3i.ONE],
	["road_block", Vector3(5.6, 0.0, 1.8), 95.0, Vector3(1.56, 1.11, 0.44), Vector3i.ONE],
	["barrier", Vector3(-1.4, 0.0, 2.6), 60.0, Vector3(1.55, 0.83, 0.63), Vector3i.ONE],
	["barrier", Vector3(17.5, 0.0, 2.4), 80.0, Vector3(1.55, 0.83, 0.63), Vector3i.ONE],
	["container", Vector3(-10.5, 0.0, -20.5), 90.0, Vector3(3.3, 2.3, 1.9), Vector3i.ONE],
	["container_red", Vector3(-21.6, 0.0, -9.0), 0.0, Vector3(1.9, 2.1, 3.3), Vector3i.ONE],
	["crate", Vector3(14.5, 0.0, -19.5), 15.0, Vector3(1.75, 1.8, 1.75), Vector3i(2, 3, 1)],
	["crate", Vector3(17.0, 0.0, -13.9), 0.0, Vector3(1.75, 1.2, 1.75), Vector3i(2, 2, 1)],
	["compressor", Vector3(21.8, 0.0, -17.0), 0.0, Vector3(0.8, 1.4, 2.0), Vector3i.ONE],
	["generator", Vector3(9.0, 0.0, -21.6), 90.0, Vector3(1.23, 0.87, 0.85), Vector3i.ONE],
	["power_box", Vector3(-6.0, 0.0, -5.0), 0.0, Vector3(0.52, 1.12, 0.43), Vector3i.ONE],
	["trash_can", Vector3(-12.0, 0.0, -5.9), 0.0, Vector3(1.78, 0.91, 0.56), Vector3i.ONE],
	["bench", Vector3(12.0, 0.0, -5.7), 0.0, Vector3(3.0, 0.8, 0.6), Vector3i.ONE],
]
const LAMPS: Array[Vector3] = [Vector3(5.0, 0.0, -5.0), Vector3(-5.0, 0.0, -14.0), Vector3(-15.5, 0.0, -5.0)]
## Only to look at.
const LITTER: Array[Array] = [
	["trash_bag", Vector3(-14.0, 0.0, -5.7), 30.0], ["trash_bag", Vector3(-19.2, 0.0, -13.0), 200.0],
	["trash_bag", Vector3(20.4, 0.0, -22.8), 80.0], ["hydrant", Vector3(5.2, 0.0, -9.5), 0.0],
]
const STARTS: Array[Vector3] = [Vector3(0.0, 0.1, -21.5), Vector3(21.5, 0.1, 0.0),
		Vector3(21.5, 0.1, -21.0), Vector3(-21.5, 0.1, -20.5)]
const BARRELS: Array[Vector3] = [Vector3(5.6, 0.0, -17.2), Vector3(-19.6, 0.0, -2.8)]


func _init() -> void:
	half = 24.0
	mood = &"city"
	air = "city"
	vehicles = [Vector3(2.2, 0.0, -14.5), Vector3(-2.2, 0.0, 14.5)]
	var twice: Array[Array] = [
		[Weapon.Id.RIFLE, Vector3(8.0, 0.0, -14.0)],
		[Weapon.Id.SCATTER, Vector3(-14.5, 0.0, -20.0)],
		[Weapon.Id.RIFLE, Vector3(-9.0, 0.0, -2.0)],
		[Weapon.Id.SCATTER, Vector3(17.0, 0.0, -8.0)],
		[HEALTH_PAD, Vector3(11.0, 0.0, -11.0)],
		[Weapon.Id.GRENADE, Vector3(14.0, 0.0, -8.0)],
		[Item.MEDKIT, Vector3(8.0, 0.0, -8.0)],
		[Item.AMMO, Vector3(-3.0, 0.0, -17.5)],
		[Item.AMMO, Vector3(20.8, 0.0, -12.0)],
		[Item.SCOPE_2X, Vector3(17.0, 0.0, -11.0)],
		[Item.SCOPE_4X, Vector3(-21.0, 0.0, -13.0)],
		[Item.COMPENSATOR, Vector3(11.5, 0.0, -18.0)],
		[Item.GRIP, Vector3(-14.0, 0.0, -3.2)],
		[Item.LONG_MAGAZINE, Vector3(-6.0, 0.0, -18.0)],
		[Item.MEDKIT, Vector3(18.0, 0.0, -21.0)],
	]
	pads = [[Weapon.Id.MARKSMAN, Vector3.ZERO]]
	for entry: Array in twice:
		pads.append(entry)
		pads.append([entry[0], -(entry[1] as Vector3)])
	bomb_sites = [Vector3(-17.0, 0.0, -18.2), Vector3(14.0, 0.0, -12.0)]
	bot_pads = 11
	points = [Vector3(-0.8, 0.0, -15.0), Vector3(-2.0, 0.0, -1.0), Vector3(0.8, 0.0, 15.0)]


func _build() -> void:
	_flat_roofs = true
	_floor = &"concrete"
	_frames = &"iron"
	_ceiling = &"plaster"
	_build_ground()
	_build_edge()
	for turn: float in [0.0, 180.0]:
		_build_house(HALL, HALL_AT, turn, &"factory")
		_build_upper_floor(turn)
		for lamp: float in [9.5, 15.5]:
			WorldStyle.add_lamp(self, Vector3(lamp, WALL_HEIGHT - 0.25, -11.0).rotated(Vector3.UP, deg_to_rad(turn)))
		_build_flats(turn)
		_furnish(turn)
	for start: Vector3 in STARTS:
		for side: float in [1.0, -1.0]:
			var at: Vector3 = Vector3(start.x * side, start.y, start.z * side)
			spawns.append(Transform3D(Basis(Vector3.UP, atan2(at.x, at.z)), at))


func _build_ground() -> void:
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(half * 2.0, 1.0, half * 2.0), 0.0)
	_show_part(Vector3(0.0, -0.05, 0.0), Vector3(half * 2.0 + 2.0, 0.1, half * 2.0 + 2.0), 0.0, &"asphalt")
	for side: int in 4:
		var turned: Basis = Basis(Vector3.UP, side * PI / 2.0)
		var yard: float = half - WALK
		_show_part(turned * Vector3(WALK + yard / 2.0, 0.0, -WALK - yard / 2.0), Vector3(yard, 0.05, yard), 0.0, &"cobble")
		var walk: float = WALK - ROAD
		_show_part(turned * Vector3(ROAD + walk / 2.0, 0.0, -(ROAD + half) / 2.0), Vector3(walk, 0.08, half - ROAD),
				side * 90.0, &"pavement")
		_show_part(turned * Vector3((WALK + half) / 2.0, 0.0, -ROAD - walk / 2.0), Vector3(half - WALK, 0.08, walk),
				side * 90.0, &"pavement")
		for kerb: float in [0.0, 1.0]: # Stone edges of the pavement.
			var at: Vector3 = Vector3(ROAD, 0.0, -(ROAD + half) / 2.0) if kerb == 0.0 \
					else Vector3((ROAD + half) / 2.0, 0.0, -ROAD)
			_show_part(turned * at, Vector3(0.16, 0.12, half - ROAD), (side + kerb) * 90.0, &"concrete")
		for i: int in 5: # The worn middle line.
			_show_part(turned * Vector3(0.0, 0.0, -8.0 - i * 3.4), Vector3(0.14, 0.012, 1.7), side * 90.0, &"plaster")


func ground_at(_point: Vector3) -> StringName:
	return &"stone"


## Tall houses all around: flats on two sides, factories on the others.
func _build_edge() -> void:
	_add_bounds(FLOOR_HEIGHT * FLOORS)
	var parts: int = int(half * 2.0 / CELL)
	for side: int in 4:
		var turn: float = side * 90.0
		var place: Transform3D = WorldStyle.place(Vector3.ZERO, turn, Vector3.ONE) \
				* WorldStyle.place(Vector3(0.0, 0.0, -half - 0.25), 0.0, Vector3.ONE)
		var kit: String = "factory" if side % 2 else "flats"
		_facade(kit, place, parts, FLOORS, str(side), side % 2 == 1)
		_show_part(place * Vector3(0.0, FLOOR_HEIGHT * FLOORS / 2.0, -0.9),
				Vector3(half * 2.0 + 3.0, FLOOR_HEIGHT * FLOORS, 1.2), turn, &"concrete")


## A front of a house, seen from +z. Parts are three metres wide.
func _facade(kit: String, place: Transform3D, count: int, floors: int, group: String, gate: bool = false,
		from: int = 0) -> void:
	for i: int in count:
		var x: float = (i + 0.5 - count / 2.0) * CELL
		var in_gate: bool = gate and (i == count / 2 or i == count / 2 - 1)
		for level: int in range(from, floors):
			var part: String = "Window"
			if level == 0:
				part = "Window" if kit == "factory" else "Front"
				if i % 4 == 1:
					part = "Door"
			elif (i * 5 + level * 3) % 7 == 0:
				part = "Blank"
			elif i % 3 == 1:
				part = "High" if kit == "factory" else "Double"
			if level == 0 and in_gate:
				if i == count / 2:
					_put("%s#Gate@%s" % [kit, group], place * Transform3D(Basis.IDENTITY, Vector3(x - CELL / 2.0, 0.0, 0.0)))
				continue
			_put("%s#%s@%s" % [kit, part, group], place * Transform3D(Basis.IDENTITY, Vector3(x, level * FLOOR_HEIGHT, 0.0)))
		_put("%s#Crown@%s" % [kit, group], place * Transform3D(Basis.IDENTITY, Vector3(x, floors * FLOOR_HEIGHT, 0.0)))


## Four fronts around a box with the given corner and size in parts.
func _around(kit: String, corner: Vector3, parts: Vector2i, half_turn: float, floors: int, from: int) -> void:
	var size: Vector3 = Vector3(parts.x, 0.0, parts.y) * CELL
	var middle: Transform3D = WorldStyle.place(Vector3.ZERO, half_turn, Vector3.ONE) \
			* WorldStyle.place(corner + size / 2.0, 0.0, Vector3.ONE)
	for side: int in 4:
		var count: int = parts.x if side % 2 == 0 else parts.y
		var out: float = (size.z if side % 2 == 0 else size.x) / 2.0 + 0.02
		var place: Transform3D = middle * WorldStyle.place(Vector3.ZERO, side * 90.0, Vector3.ONE) \
				* WorldStyle.place(Vector3(0.0, 0.0, out), 0.0, Vector3.ONE)
		_facade(kit, place, count, floors, "%s%d" % [corner.x > 0.0, int(half_turn)], false, from)


func _build_flats(half_turn: float) -> void:
	var size: Vector3 = Vector3(FLATS_PARTS.x, 0.0, FLATS_PARTS.y) * CELL
	var height: float = FLOOR_HEIGHT * FLOORS
	var middle: Vector3 = Basis(Vector3.UP, deg_to_rad(half_turn)) * (FLATS + size / 2.0)
	_add_box(middle + Vector3.UP * height / 2.0, size + Vector3(0.0, height, 0.0), half_turn)
	_show_part(middle + Vector3.UP * (height / 2.0 + 0.1), size + Vector3(-0.55, height + 0.2, -0.55), half_turn, &"concrete")
	_around("flats", FLATS, FLATS_PARTS, half_turn, FLOORS, 0)
	plans.append(Rect2(middle.x - size.x / 2.0, middle.z - size.z / 2.0, size.x, size.z))


## Nobody gets up there, but a factory is not a bungalow.
func _build_upper_floor(half_turn: float) -> void:
	var parts: Vector2i = Vector2i(HALL[0].length() / 2, HALL.size() / 2)
	var size: Vector3 = Vector3(parts.x, 0.0, parts.y) * CELL
	var middle: Vector3 = Basis(Vector3.UP, deg_to_rad(half_turn)) * (HALL_AT + size / 2.0)
	_show_part(middle + Vector3.UP * (FLOOR_HEIGHT * 1.5 + 0.2), size + Vector3(-0.5, FLOOR_HEIGHT, -0.5), half_turn, &"concrete")
	_around("factory", HALL_AT + Vector3.UP * 0.16, parts, half_turn, 2, 1)


func _build_parapet(_middle: Vector3, _size: Vector3, _half_turn: float) -> void:
	pass # The upper floor stands there.


func _furnish(half_turn: float) -> void:
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(half_turn))
	for entry: Array in COVER:
		_stack(entry[0], turned * (entry[1] as Vector3), float(entry[2]) + half_turn, entry[3], entry[4])
	for i: int in LAMPS.size():
		var at: Vector3 = turned * LAMPS[i]
		_put("lamp", WorldStyle.place(at, half_turn + i * 90.0, Vector3.ONE))
		_add_box(at + Vector3.UP * 1.9, Vector3(0.24, 3.8, 0.24), half_turn, true, &"metal")
	for entry: Array in LITTER:
		_put(entry[0], WorldStyle.place(turned * (entry[1] as Vector3), float(entry[2]) + half_turn, Vector3.ONE))
	for spot: Vector3 in BARRELS:
		_add_barrel(turned * spot)


func _is_clear(point: Vector3) -> bool:
	for entry: Array in COVER:
		var at: Vector3 = entry[1]
		if point.distance_to(at) < 1.8 or point.distance_to(-at) < 1.8:
			return false
	return true
