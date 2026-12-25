class_name ValleyMap
extends HillMap
## "Iron Valley": 160 metres of hills around a railway with a freight train, for Battle
## Royale. A village on terraces, a station, works, a farm, a sawmill, a quarry and a ruined
## fort on the highest hill. The ground itself comes from tools/build_valley.gd, which reads
## the places below; run it after moving anything here.

const SHAPE: String = "res://maps/valley_shape.res"
const BOUNDS_HEIGHT: float = 90.0

# --- What shapes the ground: x to the east, y (z in the world) to the south ---------------

## Middle, half size, height (NAN is as it was), width of the slope around it, share of
## gravel, share of bare earth.
const YARDS: Array[Array] = [
	[Vector2(55, 30), Vector2(15.5, 12), 3.9, 5.0, 0.75, 0.5],
	[Vector2(2, 0), Vector2(17, 6), 4.0, 5.0, 0.45, 0.6],
	[Vector2(1, -55), Vector2(12, 8), NAN, 5.0, 0.1, 0.9],
	[Vector2(-46, -46), Vector2(13.5, 13.5), 17.5, 5.0, 0.25, 0.7],
	[Vector2(-50, 60), Vector2(14, 9), NAN, 6.0, 0.15, 0.85],
	[Vector2(-61, -8), Vector2(10.5, 7), 3.0, 2.2, 0.9, 0.4],
	[Vector2(15, 32), Vector2(3, 2.5), NAN, 4.0, 0.2, 0.7],
	[Vector2(-2, 51), Vector2(3, 2.5), NAN, 4.0, 0.2, 0.7],
	[Vector2(-29, -28), Vector2(3, 2.5), NAN, 4.0, 0.2, 0.7],
]
const ROADS: Array[Array] = [
	[Vector2(-61, -5), Vector2(-48, -4), Vector2(-36, -4), Vector2(-18, -8), Vector2(2, -8.5), Vector2(20, -8), Vector2(34, -6)],
	[Vector2(38, 26), Vector2(35, 16), Vector2(34, 4), Vector2(33, -10), Vector2(33.5, -22), Vector2(36, -36),
		Vector2(46, -43), Vector2(57, -44), Vector2(66, -42)],
	[Vector2(36, -38), Vector2(22, -39), Vector2(12, -45), Vector2(-4, -46), Vector2(-18, -48), Vector2(-34, -46)],
	[Vector2(-48, -4), Vector2(-49, -16), Vector2(-60, -25), Vector2(-66, -36), Vector2(-58, -46)],
	[Vector2(41, 34), Vector2(33, 40), Vector2(30, 46), Vector2(30, 56), Vector2(20, 61), Vector2(4, 59),
		Vector2(-14, 61), Vector2(-36, 60)],
	[Vector2(-38, 60), Vector2(-39, 46), Vector2(-40, 36), Vector2(-40, 26), Vector2(-39, 14), Vector2(-38, 4), Vector2(-36, -4)],
]
const RAIL_HEIGHT: float = 4.0
## Metres above the walls where nobody gets to.
const ROOF_CLOSED: float = 4.0
## Middle lines of the two tracks.
const TRACKS: Vector2 = Vector2(10.0, 14.8)
const STREAM: Array[Vector2] = [Vector2(-128, 38), Vector2(-96, 31), Vector2(-78, 35), Vector2(-58, 29), Vector2(-40, 31),
		Vector2(-20, 34), Vector2(-4, 41), Vector2(14, 44), Vector2(30, 50.5), Vector2(48, 51), Vector2(62, 57),
		Vector2(80, 56), Vector2(100, 63), Vector2(128, 60)]
## Height of its bed where it enters and leaves the map.
const STREAM_LEVELS: Vector2 = Vector2(2.2, 0.6)
const WATER_DEPTH: float = 0.32
const BRIDGES: Array[Rect2] = [Rect2(28, 45, 4, 11), Rect2(-42, 26, 4, 10)]
const BRIDGE_HEIGHT: float = 3.6

# --- Houses: see HouseMap for the letters ---------------------------------------------------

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
const HUT: Array[String] = [
	"+W+#+",
	"W   o",
	"+D+W+",
]
## Large rooms with wide ways in.
const WORKSHOP: Array[String] = [
	"+W+D+W+W+D+",
	"W       # W",
	"+ + + +#+o+",
	"o         #",
	"+ + + + + +",
	"W         o",
	"+#+W+o+W+#+",
]
const BARN: Array[String] = [
	"+#+o+#+",
	"W     W",
	"+ + + +",
	"#     #",
	"+#+ +o+",
	"D   # W",
	"+#+o+#+",
]
const SHED: Array[String] = [
	"+o+o+o+",
	"#     #",
	"+ + + +",
	"o     o",
	"+#+W+#+",
]
## Plan, middle, turn in steps of 90 degrees, walls, flat roof.
const HOUSES: Array[Array] = [
	[HALL, Vector2(54, -34), 0.0, &"brick", false],
	[LONG_HOUSE, Vector2(23, -29.5), 0.0, &"plaster", false],
	[LONG_HOUSE, Vector2(46, -53), 180.0, &"plaster", false],
	[COTTAGE, Vector2(42.5, -25), 0.0, &"planks", false],
	[COTTAGE, Vector2(28, -47), 90.0, &"plaster", false],
	[COTTAGE, Vector2(65, -51), 180.0, &"brick", false],
	[LONG_HOUSE, Vector2(2, -2.5), 180.0, &"brick", false],
	[WORKSHOP, Vector2(52, 26), 0.0, &"factory", true],
	[HUT, Vector2(65, 37), 90.0, &"factory", true],
	[BARN, Vector2(-57, 60), 0.0, &"planks", false],
	[COTTAGE, Vector2(-41, 65), 180.0, &"plaster", false],
	[SHED, Vector2(-2, -57), 0.0, &"planks", false],
	[HUT, Vector2(-67, -11), 0.0, &"iron", true],
]
## The middle of the farm's field.
const FIELD: Vector2 = Vector2(-22, 67)
## Low walls of field stones, along lines.
const WALLS: Array[Array] = [
	[Vector2(30, -17), Vector2(18, -19), Vector2(15, -25)], [Vector2(37, -18), Vector2(49, -19)],
	[Vector2(47, -27), Vector2(47, -37)], [Vector2(33, -52), Vector2(39, -55)], [Vector2(54, -48), Vector2(59, -49)],
	[Vector2(63, -30), Vector2(64, -39)], [Vector2(20, -44), Vector2(21, -51)],
	[Vector2(-34, 52), Vector2(-22, 54), Vector2(-9, 53)], 
	[Vector2(-55, 47), Vector2(-45, 49)], [Vector2(-12, 24), Vector2(1, 23)], [Vector2(-34, -10), Vector2(-26, -12)],
]
const WALL_HIGH: float = 1.05
## Wooden fences around fields. Low enough to jump over.
const FENCES: Array[Array] = [
	[Vector2(-33, 65), Vector2(-33, 74)], [Vector2(-9, 65), Vector2(-9, 74)], [Vector2(-30, 65), Vector2(-21, 65)],
	[Vector2(-18, 65), Vector2(-9, 65)], [Vector2(-66, 48), Vector2(-57, 48)], 
	[Vector2(40, -9), Vector2(52, -11)], [Vector2(50, -61), Vector2(59, -61)],
]
const FENCE_LONG: float = 3.0
const FENCE_JUMP: float = 0.72
## Rests of houses: place, turn.
const RUINS: Array[Array] = [[Vector2(15, 32), 20.0], [Vector2(-2, 51), 190.0], [Vector2(-29, -28), 110.0]]
const WIRE_HIGH: float = 7.95
const POLES_Z: float = 18.4
const POLES_X: Array[float] = [-76.0, -52.0, -28.0, -4.0, 20.0, 40.0, 74.0]
const WATER_TOWER: Vector2 = Vector2(16.5, -2.0)
const WALL_STEP: float = 1.5

# --- Things ------------------------------------------------------------------------------------

## Item, place, metres above the ground. Bots use the first BOT_THINGS.
const THINGS: Array[Array] = [
	[Weapon.Id.RIFLE, Vector2(58.5, -34)], [Weapon.Id.RIFLE, Vector2(20, -31)], [Weapon.Id.RIFLE, Vector2(5, -4)],
	[Weapon.Id.RIFLE, Vector2(47.5, 28)], [Weapon.Id.RIFLE, Vector2(-46, -46)], [Weapon.Id.RIFLE, Vector2(-2, -58.5)],
	[Weapon.Id.RIFLE, Vector2(-57, 57)], [Weapon.Id.RIFLE, Vector2(-60, -8)], [Weapon.Id.RIFLE, Vector2(12, 68)],
	[Weapon.Id.SCATTER, Vector2(57, 23)], [Weapon.Id.SCATTER, Vector2(41, -26.5)], [Weapon.Id.SCATTER, Vector2(-42.5, 66.5)],
	[Weapon.Id.SCATTER, Vector2(49, -54.5)], [Weapon.Id.SCATTER, Vector2(-21, 1)], [Weapon.Id.SCATTER, Vector2(66.5, -52.5)],
	[Weapon.Id.SCATTER, Vector2(-66, 24)],
	[Weapon.Id.MARKSMAN, Vector2(-41, -51)], [Weapon.Id.MARKSMAN, Vector2(9, -30)], [Weapon.Id.MARKSMAN, Vector2(62, -13)],
	[Weapon.Id.MARKSMAN, Vector2(50, 71)],
	[HEALTH_PAD, Vector2(-1, -1)], [HEALTH_PAD, Vector2(49.5, -31)], [HEALTH_PAD, Vector2(-57, 64.5)],
	[HEALTH_PAD, Vector2(65, 38.5)], [HEALTH_PAD, Vector2(-51, -41)], [HEALTH_PAD, Vector2(4, -52)],
	[Item.MEDKIT, Vector2(29.5, -48.5)], [Item.MEDKIT, Vector2(-65.5, -11)], [Item.MEDKIT, Vector2(-39.5, 63.5)],
	[Item.MEDKIT, Vector2(46, 22)], [Item.MEDKIT, Vector2(-51, -51)], [Item.MEDKIT, Vector2(43, -51.5)],
	[Item.MEDKIT, Vector2(-14, -23)], [Item.MEDKIT, Vector2(24, 69)],
	[Item.AMMO, Vector2(52.5, -37)], [Item.AMMO, Vector2(26, -28)], [Item.AMMO, Vector2(2, -1)], [Item.AMMO, Vector2(52, 29)],
	[Item.AMMO, Vector2(-46, -41)], [Item.AMMO, Vector2(5, -58)], [Item.AMMO, Vector2(-54, 60)], [Item.AMMO, Vector2(-55, -9)],
	[Item.AMMO, Vector2(-24, 42)], [Item.AMMO, Vector2(65, 45)], [Item.AMMO, Vector2(-69, -50)],
	[Weapon.Id.GRENADE, Vector2(49.5, -37)], [Weapon.Id.GRENADE, Vector2(66, 28)], [Weapon.Id.GRENADE, Vector2(-41, -41)],
	[Weapon.Id.GRENADE, Vector2(-30, 24)], [Weapon.Id.GRENADE, Vector2(20, -67)], [Weapon.Id.GRENADE, Vector2(-60, 63)],
	[Item.SCOPE_2X, Vector2(63.5, -49.5)], [Item.SCOPE_2X, Vector2(49, 23)], [Item.SCOPE_2X, Vector2(-5, -55.5)],
	[Item.SCOPE_2X, Vector2(-47, 57)], [Item.SCOPE_4X, Vector2(-46, -51)], [Item.SCOPE_4X, Vector2(66, -24)],
	[Item.SCOPE_4X, Vector2(7, 29)],
	[Item.COMPENSATOR, Vector2(44, -23.5)], [Item.COMPENSATOR, Vector2(-53.5, -9.5)], [Item.COMPENSATOR, Vector2(17, 57)],
	[Item.GRIP, Vector2(26.5, -45.5)], [Item.GRIP, Vector2(60, 36)], [Item.GRIP, Vector2(-26, -47)],
	[Item.LONG_MAGAZINE, Vector2(20, -28)], [Item.LONG_MAGAZINE, Vector2(56, 29)], [Item.LONG_MAGAZINE, Vector2(-45, 53)],
]
const BOT_THINGS: int = 34
## The same on the floor of the closed wagons, which bots cannot enter.
const FREIGHT: Array[Array] = [
	[Item.SCOPE_4X, Vector2(-6.2, 10)], [Weapon.Id.GRENADE, Vector2(-0.8, 10)], [Weapon.Id.RIFLE, Vector2(5.2, 10)],
	[Item.MEDKIT, Vector2(10.4, 10)],
]
const STARTS: Array[Vector2] = [Vector2(-6, -72), Vector2(70, -61), Vector2(73, 4), Vector2(70, 49), Vector2(34, 73),
		Vector2(-28.5, 72), Vector2(-72, 50), Vector2(-71, -56)]
const JEEPS: Array[Vector2] = [Vector2(38, 21), Vector2(24, -11.5), Vector2(-33, 57), Vector2(-52, -1.5)]
const PLACES: Array[Array] = [
	[Vector2(-46, -46), 18.0, "Old Fort"], [Vector2(46, -39), 27.0, "Hillside"], [Vector2(1, 5), 22.0, "Station"],
	[Vector2(54, 29), 20.0, "Iron Works"], [Vector2(-49, 60), 18.0, "Farm"], [Vector2(0, -55), 15.0, "Sawmill"],
	[Vector2(-61, -8), 14.0, "Quarry"], [Vector2(16, 71), 22.0, "South Wood"],
]
## model, place, turn, size of the solid box in metres, how many
const COVER: Array[Array] = [
	# Station
	["crate", Vector2(-10, -3), 10.0, Vector3(1.75, 1.8, 1.75), Vector3i(2, 3, 1)],
	["army_crate", Vector2(11.5, -4.5), 80.0, Vector3(1.5, 1.4, 1.5), Vector3i(1, 2, 1)],
	["covered_car", Vector2(-14, 1), 95.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	["generator", Vector2(9.5, -1), 90.0, Vector3(1.23, 0.87, 0.85), Vector3i.ONE],
	["container_red", Vector2(24, 2), 20.0, Vector3(6.1, 2.4, 2.1), Vector3i.ONE],
	["sack", Vector2(-24, 4), 60.0, Vector3(0.75, 0.9, 2.3), Vector3i(1, 5, 5)],
	["crate", Vector2(-20.5, 18.6), 0.0, Vector3(2.4, 1.2, 1.2), Vector3i(1, 2, 2)],
	["barrier", Vector2(30.5, 7), 90.0, Vector3(1.55, 0.83, 0.63), Vector3i.ONE],
	["barrier", Vector2(-34.6, 8), 80.0, Vector3(1.55, 0.83, 0.63), Vector3i.ONE],
	# Works
	["container", Vector2(47, 37.5), 0.0, Vector3(6.1, 2.4, 2.1), Vector3i.ONE],
	["container_red", Vector2(55.5, 38.5), 90.0, Vector3(6.1, 2.4, 2.1), Vector3i.ONE],
	["container", Vector2(67, 23), 90.0, Vector3(6.1, 2.4, 2.1), Vector3i.ONE],
	["container_red", Vector2(63, 20.5), 5.0, Vector3(4.0, 2.4, 2.1), Vector3i.ONE],
	["crate", Vector2(62, 29), 15.0, Vector3(1.75, 1.8, 1.75), Vector3i(2, 3, 1)],
	["crate", Vector2(43, 32.5), 0.0, Vector3(1.75, 1.2, 1.75), Vector3i(2, 2, 1)],
	["compressor", Vector2(60, 25), 0.0, Vector3(0.8, 1.4, 2.0), Vector3i.ONE],
	["covered_car", Vector2(41.5, 40), 40.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	# Village
	["covered_car", Vector2(30, -36), 95.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	["log", Vector2(37, -30), 100.0, Vector3(2.6, 1.05, 1.3), Vector3i(1, 4, 5)],
	["crate", Vector2(40, -46.5), 30.0, Vector3(1.75, 1.2, 1.75), Vector3i(2, 2, 1)],
	["bench", Vector2(54, -40.5), 0.0, Vector3(3.0, 0.8, 0.6), Vector3i.ONE],
	["sack", Vector2(58.5, -46.5), 90.0, Vector3(0.75, 0.9, 2.3), Vector3i(1, 5, 5)],
	# Sawmill
	["log", Vector2(-9.5, -53), 90.0, Vector3(3.6, 1.7, 2.2), Vector3i(1, 5, 6)],
	["log", Vector2(9, -53), 80.0, Vector3(3.6, 1.7, 2.2), Vector3i(1, 5, 6)],
	["log", Vector2(8.5, -61), 0.0, Vector3(3.6, 1.1, 2.0), Vector3i(1, 3, 6)],
	["log", Vector2(-13, -60), 20.0, Vector3(3.6, 1.1, 2.0), Vector3i(1, 3, 6)],
	["stump", Vector2(-4, -50), 0.0, Vector3(1.2, 0.55, 1.3), Vector3i.ONE],
	# Quarry
	["compressor", Vector2(-57, -12), 60.0, Vector3(0.8, 1.4, 2.0), Vector3i.ONE],
	["rock_c#A", Vector2(-64, -4.5), 30.0, Vector3(1.9, 1.5, 3.0), Vector3i.ONE],
	["rock_c#B", Vector2(-56.5, -6.5), 100.0, Vector3(2.4, 1.6, 2.1), Vector3i.ONE],
	["crate", Vector2(-62, -12.5), 5.0, Vector3(1.75, 1.2, 1.75), Vector3i(2, 2, 1)],
	# Farm
	["hay_bale", Vector2(-49, 65), 20.0, Vector3(1.2, 1.37, 1.4), Vector3i.ONE],
	["hay_bale", Vector2(-47.4, 66.5), 80.0, Vector3(1.2, 1.37, 1.4), Vector3i.ONE],
	["hay_bale", Vector2(-49.5, 57), 80.0, Vector3(2.5, 1.37, 1.4), Vector3i(2, 1, 1)],
	["crate", Vector2(-51, 55), 60.0, Vector3(1.75, 1.2, 1.75), Vector3i(2, 2, 1)],
	["covered_car", Vector2(-44, 59.5), 70.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	# Fort
	["cannon", Vector2(-42.5, -44.5), 140.0, Vector3(1.35, 0.95, 2.5), Vector3i.ONE],
	["sack", Vector2(-49.5, -46), 0.0, Vector3(0.75, 0.9, 2.3), Vector3i(1, 5, 5)],
	["army_crate", Vector2(-48.5, -53), 12.0, Vector3(1.5, 1.4, 1.5), Vector3i(1, 2, 1)],
	["rock_c#C", Vector2(-41.5, -38.5), 35.0, Vector3(2.0, 1.3, 2.8), Vector3i.ONE],
	# Roads and bridges
	["road_block", Vector2(26.6, 43.5), 20.0, Vector3(1.56, 1.11, 0.44), Vector3i.ONE],
	["road_block", Vector2(33.6, 57.5), 60.0, Vector3(1.56, 1.11, 0.44), Vector3i.ONE],
	["covered_car", Vector2(-36.6, 23.5), 12.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	["road_block", Vector2(-43.6, 38), 80.0, Vector3(1.56, 1.11, 0.44), Vector3i.ONE],
	["covered_car", Vector2(-21, -11.5), 75.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
]
const BARRELS: Array[Vector2] = [Vector2(11, 2), Vector2(63.5, 33), Vector2(44, 26), Vector2(-52.4, 64), Vector2(5.5, -51),
		Vector2(-66, -5.5), Vector2(49.5, -26.5), Vector2(-38, -53.5), Vector2(26, 6)]
const BARREL_SEEN: float = 60.0
const LAMPS: Array[Vector2] = [Vector2(-9, 5.3), Vector2(12, 5.3), Vector2(41, 23.5)]
## What the plants of the terrain file stand for: model, size of the solid box, how it is
## turned from the model. Bushes hide, but do not stop anybody.
const STONES: Dictionary[StringName, Array] = {
	&"rock": ["rock_c#A", Vector3(1.9, 1.35, 2.7), Vector3i.ONE], &"boulder": ["rock_c#B", Vector3(2.1, 1.7, 1.9), Vector3i.ONE],
	&"slab": ["rock_c#C", Vector3(2.0, 1.25, 2.6), Vector3i.ONE],
	&"log": ["log", Vector3(2.6, 0.95, 1.3), Vector3i(1, 3, 5)], &"hay": ["hay_bale", Vector3(1.2, 1.37, 1.4), Vector3i.ONE],
}
const TRUNK: Vector3 = Vector3(0.45, 5.0, 0.45)
const TREES: Dictionary[StringName, String] = {
	&"pine": "pine#", &"young_pine": "pine#Small", &"oak": "broad#Oak", &"birch": "broad#Birch",
}
## Bushes that hide somebody.
const BUSHES: Array[String] = ["broad#Round", "broad#Loose", "plants#Shrub"]
const CLIFFS: Array[String] = ["cliff_a", "cliff_b", "cliff_c"]

# --- Train ------------------------------------------------------------------------------------

const PLATFORM: Rect2 = Rect2(-10, 4.7, 24, 3.7)
const RAMP: float = 5.0
const WAGON_FLOOR: float = 1.1
const WAGON: Vector3 = Vector3(2.8, 3.6, 10.0)
const WAGON_DOOR: float = 2.2
## Kind, x of its middle, track.
const TRAIN: Array[Array] = [
	[&"open", -28.4, 0], [&"tank", -14.7, 0], [&"box", -3.5, 0], [&"box", 7.7, 0], [&"loco", 22.0, 0],
	[&"box", 47.0, 1], [&"open", 4.0, 1], [&"flat", -7.2, 1],
]


static func house_size(house: Array) -> Vector2:
	var plan: Array = house[0]
	var size: Vector2 = Vector2((plan[0] as String).length() / 2, plan.size() / 2) * CELL
	return Vector2(size.y, size.x) if fposmod(house[2], 180.0) > 1.0 else size


func _init() -> void:
	half = 80.0
	patch = 80.0
	view_distance = 260.0
	far_haze = Vector3(95.0, 300.0, 0.6)
	bot_reach = 1.9
	bot_notice = 45.0
	circles = [116.0, 60.0, 36.0, 18.0, 7.0, 0.0]
	places = PLACES
	shape = load(SHAPE)
	picture = ImageTexture.create_from_image(shape.picture)
	for thing: Array in THINGS:
		pads.append([thing[0], shape_spot(thing[1])])
	for thing: Array in FREIGHT:
		pads.append([thing[0], shape_spot(thing[1]) + Vector3.UP * WAGON_FLOOR])
	bot_pads = BOT_THINGS
	hidden_pads = FREIGHT.size()
	for spot: Vector2 in JEEPS:
		vehicles.append(shape_spot(spot))


func shape_spot(at: Vector2) -> Vector3:
	return Vector3(at.x, shape.height_at(at.x, at.y), at.y)


func _build() -> void:
	_build_terrain()
	_add_bounds(BOUNDS_HEIGHT)
	_build_stream()
	for house: Array in HOUSES:
		var plan: Array[String] = []
		plan.assign(house[0])
		_flat_roofs = house[4]
		_posts = &"" if house[4] else &"wall"
		_floor = &"concrete" if house[4] else &"floor"
		_place_house(plan, shape_spot(house[1]), house[2], house[3])
		if not _flat_roofs: # Nobody jumps onto a roof from the hill behind the house.
			_add_barrier(shape_spot(house[1]) + Vector3.UP * (WALL_HEIGHT + 0.2 + ROOF_CLOSED / 2.0), Vector3(
					plan[0].length() / 2 * CELL, ROOF_CLOSED, plan.size() / 2 * CELL), house[2], false)
	_build_station()
	_build_fort()
	for line: Array in WALLS:
		_build_field_wall(line)
	for line: Array in FENCES:
		_build_fence(line[0], line[1])
	for ruin: Array in RUINS:
		_build_ruin(shape_spot(ruin[0]), ruin[1])
	var last: Vector3 = Vector3.INF
	for x: float in POLES_X:
		var at: Vector3 = on_ground(Vector3(x, 0.0, POLES_Z))
		_put("power_pole", WorldStyle.place(at, 90.0, Vector3.ONE))
		_add_box(at + Vector3.UP * 4.0, Vector3(0.3, 8.0, 0.3), 0.0, true, &"wood")
		if last != Vector3.INF:
			for side: float in [-0.98, 0.98]:
				WorldStyle.add_wire(self, last + Vector3(0.0, WIRE_HIGH, side), at + Vector3(0.0, WIRE_HIGH, side))
		last = at
	_build_water_tower()
	for entry: Array in COVER:
		var size: Vector3 = entry[3]
		_stack(_model(entry[0]), _footing(entry[1], minf(size.x, size.z) / 2.0), entry[2], size, entry[4])
	for spot: Vector2 in BARRELS:
		_add_barrel(_footing(spot, 0.2))
	for barrel: Node3D in barrels:
		for mesh: GeometryInstance3D in barrel.find_children("*", "GeometryInstance3D", true, false):
			mesh.visibility_range_end = BARREL_SEEN
	for spot: Vector2 in LAMPS:
		var at: Vector3 = on_ground(Vector3(spot.x, 0.0, spot.y))
		_put("lamp", WorldStyle.place(at, 90.0, Vector3.ONE))
		_add_box(at + Vector3.UP * 1.9, Vector3(0.24, 3.8, 0.24), 0.0, true, &"metal")
	_grow_plants()
	_close_deck_edges()
	for start: Vector2 in STARTS:
		spawns.append(Transform3D(Basis(Vector3.UP, atan2(start.x, start.y)), shape_spot(start) + Vector3.UP * 0.1))


## The new models where they are there, otherwise the closest old one.
func _model(piece: String) -> String:
	return piece if WorldStyle.LEAVES.has(piece) or ResourceLoader.exists("res://assets/world/%s.glb" % piece.get_slice("#", 0)) else "crate"


func _build_stream() -> void:
	var line: PackedVector3Array = []
	var curve: Curve2D = Curve2D.new()
	for spot: Vector2 in STREAM:
		curve.add_point(spot)
	var long: float = curve.get_baked_length()
	for i: int in int(long / 1.5):
		var at: Vector2 = curve.sample_baked(i * 1.5)
		var level: float = lerpf(STREAM_LEVELS.x, STREAM_LEVELS.y, i * 1.5 / long) + WATER_DEPTH
		line.append(Vector3(at.x, level, at.y))
	TerrainStyle.add_water(self, line, 4.4)
	for bridge: Rect2 in BRIDGES:
		_add_deck(bridge, BRIDGE_HEIGHT + 0.06, BRIDGE_HEIGHT + 0.06, false, &"planks", 0.4)
		for side: float in [bridge.position.x + 0.12, bridge.end.x - 0.12]:
			for rail: float in [0.55, 0.98]:
				_add_part(Vector3(side, BRIDGE_HEIGHT + rail, bridge.get_center().y), Vector3(0.1, 0.12, bridge.size.y), 0.0, &"planks", false)
			for i: int in 6:
				_add_part(Vector3(side, BRIDGE_HEIGHT + 0.5, bridge.position.y + 0.2 + i * (bridge.size.y - 0.4) / 5.0),
						Vector3(0.14, 1.1, 0.14), 0.0, &"planks", false)
			_add_barrier(Vector3(side, BRIDGE_HEIGHT + 1.0, bridge.get_center().y), Vector3(0.14, 2.0, bridge.size.y), 0.0)
		for z: float in [bridge.position.y + bridge.size.y * 0.35, bridge.position.y + bridge.size.y * 0.65]:
			_add_part(Vector3(bridge.get_center().x, BRIDGE_HEIGHT - 1.4, z), Vector3(bridge.size.x, 2.4, 0.35), 0.0, &"planks", false)


func _build_field_wall(line: Array) -> void:
	for i: int in line.size() - 1:
		var from: Vector2 = line[i]
		var to: Vector2 = line[i + 1]
		var turn: float = rad_to_deg(atan2(to.x - from.x, to.y - from.y))
		var count: int = roundi(from.distance_to(to) / WALL_STEP)
		var long: float = from.distance_to(to) / count
		for k: int in count:
			var spot: Vector2 = from.lerp(to, (k + 0.5) / count)
			var at: Vector3 = _footing(spot, long / 2.0) + Vector3.UP * (WALL_HIGH / 2.0 - 0.1)
			_add_part(at, Vector3(0.45, WALL_HIGH + 0.2, long + 0.06), turn, &"cobble")


func _build_fence(from: Vector2, to: Vector2) -> void:
	var turn: float = rad_to_deg(atan2(from.y - to.y, to.x - from.x))
	for i: int in roundi(from.distance_to(to) / FENCE_LONG):
		var middle: Vector2 = from + (to - from).normalized() * (i + 0.5) * FENCE_LONG
		var along: Vector2 = (to - from).normalized() * FENCE_LONG / 2.0
		var ends: Array[Vector3] = [shape_spot(middle - along), shape_spot(middle + along)]
		var tilt: Basis = Basis(Vector3.UP, deg_to_rad(turn)) \
				* Basis(Vector3.BACK, atan2(ends[1].y - ends[0].y, FENCE_LONG))
		var at: Vector3 = (ends[0] + ends[1]) / 2.0
		_put("fence_field", Transform3D(tilt, at))
		_add_box(at + Vector3.UP * FENCE_JUMP / 2.0, Vector3(FENCE_LONG, FENCE_JUMP, 0.16), turn, true, &"wood")


func _build_ruin(at: Vector3, turn: float) -> void:
	var corner: Transform3D = WorldStyle.place(at, turn, Vector3.ONE) * Transform3D(Basis.IDENTITY, Vector3(-2.0, -0.1, 1.3))
	_set_up("ruin#Corner", corner.origin, turn, [Vector3(2.0, 4.2, 0.4)])
	_block(corner * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, -1.5)), Vector3(0.4, 2.0, 3.2))
	var far: Vector3 = corner * Vector3(4.6, 0.0, -4.4)
	_set_up("ruin#Straight", far, turn + 180.0, [Vector3(2.25, 4.5, 0.4)])


func _build_water_tower() -> void:
	var at: Vector3 = shape_spot(WATER_TOWER)
	_put("water_tower", WorldStyle.place(at, 0.0, Vector3.ONE))
	for x: float in [-2.03, 2.03]:
		for z: float in [-2.03, 2.03]:
			_add_box(at + Vector3(x, 3.5, z), Vector3(0.4, 7.0, 0.4), 0.0, true, &"metal")
	_add_box(at + Vector3.UP * 3.5, Vector3(0.4, 7.0, 0.4), 0.0, true, &"metal")
	_add_box(at + Vector3.UP * 8.9, Vector3(3.8, 3.8, 3.8), 45.0, false, &"metal")
	covers.append(Rect2(at.x - 2.2, at.z - 2.2, 4.4, 4.4))


# --- Railway ------------------------------------------------------------------------------------

func _build_station() -> void:
	var from: Vector2 = PLATFORM.position
	var top: float = RAIL_HEIGHT + WAGON_FLOOR
	_add_deck(PLATFORM, top, top, true, &"concrete", 1.3)
	_add_deck(Rect2(from.x - RAMP, from.y, RAMP, PLATFORM.size.y), RAIL_HEIGHT, top, true, &"concrete", 0.6)
	_add_deck(Rect2(PLATFORM.end.x, from.y, RAMP, PLATFORM.size.y), top, RAIL_HEIGHT, true, &"concrete", 0.6)
	for track: float in [TRACKS.x, TRACKS.y]:
		_build_track(track)
	for wagon: Array in TRAIN:
		_build_wagon(wagon[0], Vector3(wagon[1], RAIL_HEIGHT, TRACKS[wagon[2]]))


func _build_track(z: float) -> void:
	for i: int in 25: # The ground itself is the bed of gravel.
		_put("track#Rails", WorldStyle.place(Vector3(i * 10.0 - 120.0, RAIL_HEIGHT, z), 90.0, Vector3.ONE))


## Wagons stand along x. The closed ones are open on both sides, level with the platform.
func _build_wagon(kind: StringName, at: Vector3) -> void:
	_put("locomotive" if kind == &"loco" else "wagon_%s" % kind, WorldStyle.place(at, 90.0, Vector3.ONE))
	var add: Callable = func(middle: Vector3, size: Vector3) -> void:
		_add_box(at + middle, size, 0.0, false, &"metal")
	var long: float = WAGON.z
	var wide: float = WAGON.x
	if kind == &"loco":
		long = 17.0
		wide = 3.2
		add.call(Vector3(0.0, 2.25, 0.0), Vector3(long, 3.7, wide))
	else:
		add.call(Vector3(0.0, WAGON_FLOOR - 0.17, 0.0), Vector3(long, 0.34, wide))
		add.call(Vector3(0.0, 0.5, 0.0), Vector3(long - 1.0, 0.8, 1.8))
	if kind == &"tank":
		add.call(Vector3(0.0, 2.4, 0.0), Vector3(9.1, 2.4, 1.9))
	var high: float = {&"box": 2.35, &"open": 1.17}.get(kind, 0.0)
	if high > 0.0:
		for side: float in [-1.0, 1.0]:
			add.call(Vector3(side * (long / 2.0 - 0.05), WAGON_FLOOR + high / 2.0, 0.0), Vector3(0.1, high, wide))
			if kind == &"box":
				var part: float = (long - WAGON_DOOR) / 2.0
				for end: float in [-1.0, 1.0]:
					add.call(Vector3(end * (WAGON_DOOR + part) / 2.0, WAGON_FLOOR + high / 2.0, side * (wide / 2.0 - 0.05)),
							Vector3(part, high, 0.1))
			else:
				add.call(Vector3(0.0, WAGON_FLOOR + high / 2.0, side * (wide / 2.0 - 0.05)), Vector3(long, high, 0.1))
	if kind == &"box":
		add.call(Vector3(0.0, WAGON.y, 0.0), Vector3(long + 0.1, 0.3, wide + 0.1))
	_block(Transform3D(Basis.IDENTITY, at + Vector3.UP), Vector3(long, 2.0, wide))
	covers.append(Rect2(at.x - long / 2.0, at.z - wide / 2.0, long, wide))


# --- Fort -----------------------------------------------------------------------------------------

func _build_fort() -> void:
	var middle: Vector3 = shape_spot(YARDS[3][0]) + Vector3.DOWN * 0.15
	for turn: float in [0.0, 180.0]:
		var turned: Basis = Basis(Vector3.UP, deg_to_rad(turn))
		for entry: Array in FortMap.SQUARE:
			var blocks: Array[Vector3] = []
			blocks.assign(entry[3])
			_set_up("fort#" + entry[0], middle + turned * (entry[1] as Vector3), float(entry[2]) + turn, blocks)
			for block: Vector3 in blocks:
				var at: Vector3 = middle + turned * ((entry[1] as Vector3)
						+ Vector3(block.x, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(entry[2])))
				var size: Vector2 = Vector2(block.y, block.z) if entry[2] == 0.0 else Vector2(block.z, block.y)
				covers.append(Rect2(Vector2(at.x, at.z) - size / 2.0, size))


# --- Plants ----------------------------------------------------------------------------------------

func _grow_plants() -> void:
	var trees: Dictionary[String, Array] = {}
	var cliffs: Dictionary[String, Array] = {}
	for kind: StringName in shape.plants:
		for plant: Vector4 in shape.plants[kind]:
			var at: Vector2 = Vector2(plant.x, plant.y)
			if STONES.has(kind):
				var stone: Array = STONES[kind]
				var size: Vector3 = (stone[1] as Vector3) * plant.w
				_stack(_model(stone[0]), _footing(at, minf(size.x, size.z) * 0.45), plant.z, size, stone[2])
				continue
			var root: Vector3 = _footing(at, 0.4) + Vector3.DOWN * 0.05
			var spot: Transform3D = WorldStyle.place(root, plant.z, Vector3.ONE * plant.w)
			if CLIFFS.has(String(kind)): # It already carries its own turn towards the map.
				cliffs.get_or_add(String(kind), []).append(spot)
			elif kind == &"bush":
				_put(BUSHES[int(plant.z) % BUSHES.size()], spot)
			else:
				trees.get_or_add(TREES[kind], []).append(spot)
				if maxf(absf(at.x), absf(at.y)) < half:
					_add_box(root + Vector3.UP * TRUNK.y / 2.0, TRUNK, plant.z, true, &"wood")
	for kind: String in cliffs: # Too far out for their shadows to matter.
		for group: Array in _by_patch(cliffs[kind], ROCK_PATCH):
			var spots: Array[Transform3D] = []
			spots.assign(group)
			_scatter(kind, spots, false, 0.0)
	for kind: String in trees:
		var spots: Array[Transform3D] = []
		spots.assign(trees[kind])
		_grow_trees(kind, spots)
	WorldStyle.add_far_trees(self, _far_trees, WOOD_MID)
	_grow_grass(46000, func(x: float, z: float) -> bool: return shape.wood_at(x, z))


## Bots do not stop on the rails or below the cliffs.
func _is_clear(point: Vector3) -> bool:
	return maxf(absf(point.x), absf(point.z)) < half - 5.0 and absf(point.z - TRACKS.x - 2.4) > 5.0 and shape.steepness(roundi(point.x) + shape.side / 2,
			roundi(point.z) + shape.side / 2) < 0.6
