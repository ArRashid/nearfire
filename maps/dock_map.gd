class_name DockMap
extends ArenaMap
## "Dock 7": a container yard by the water, point-symmetric so both sides are fair.

const BOUNDS_HEIGHT: float = 8.0
const FENCE_HEIGHT: float = 3.4
const HALL_HEIGHT: float = 7.0

## model, position, turn, size, how many. Each entry is also placed rotated by 180 degrees.
const COVER: Array[Array] = [
	["container", Vector3(6.0, 0.0, 3.0), 0.0, Vector3(3.8, 2.3, 1.8), Vector3i.ONE],
	["container_red", Vector3(-6.0, 0.0, 5.0), 0.0, Vector3(3.3, 2.1, 1.9), Vector3i.ONE],
	["crate", Vector3(1.0, 0.0, 9.0), 20.0, Vector3(1.75, 1.8, 1.75), Vector3i(2, 3, 1)],
	["crate", Vector3(12.0, 0.0, 11.0), 90.0, Vector3(1.8, 1.8, 1.8), Vector3i(2, 3, 1)],
	["container", Vector3(-13.0, 0.0, 12.0), 90.0, Vector3(3.3, 2.3, 1.9), Vector3i.ONE],
	["covered_car", Vector3(-10.0, 0.0, 1.0), 0.0, Vector3(1.8, 1.41, 4.37), Vector3i.ONE],
	["container_red", Vector3(14.0, 0.0, 2.0), 90.0, Vector3(3.3, 2.3, 1.9), Vector3i.ONE],
	["container", Vector3(0.0, 0.0, 14.5), 90.0, Vector3(3.3, 2.2, 1.9), Vector3i.ONE],
	["barrier", Vector3(2.6, 0.0, -2.2), 35.0, Vector3(1.55, 0.83, 0.63), Vector3i.ONE],
	["generator", Vector3(19.0, 0.0, -14.5), 90.0, Vector3(1.23, 0.87, 0.85), Vector3i.ONE],
]

## Guard rooms in two corners. position, turn, whether it has a door; also placed rotated.
const ROOM: Array[Array] = [
	[Vector3(15.5, 0.0, 14.0), 0.0, false],
	[Vector3(18.5, 0.0, 14.0), 0.0, true],
	[Vector3(14.0, 0.0, 15.5), 90.0, false],
	[Vector3(14.0, 0.0, 18.5), 90.0, true],
]
const ROOM_SIZE: Vector3 = Vector3(3.0, 3.0, 0.5)
const DOOR_SIZE: Vector2 = Vector2(1.2, 2.1)
const BARRELS: Array[Vector3] = [Vector3(10.0, 0.0, 7.0), Vector3(-4.0, 0.0, 10.0)]


func _init() -> void:
	half = 20.0
	bomb_sites = [Vector3(-5.0, 0.0, -10.0), Vector3(12.0, 0.0, -7.5)]
	bot_pads = 5
	points = [Vector3(6.0, 0.0, 9.0), Vector3(-1.3, 0.0, 1.3), Vector3(-6.0, 0.0, -9.0)]
	vehicles = [Vector3(17.0, 0.0, -11.0), Vector3(-17.0, 0.0, 11.0)]
	pads = [
		[Weapon.Id.MARKSMAN, Vector3(0.0, 0.0, 0.0)],
		[Weapon.Id.SCATTER, Vector3(9.0, 0.0, -9.0)],
		[Weapon.Id.SCATTER, Vector3(-9.0, 0.0, 9.0)],
		[HEALTH_PAD, Vector3(17.0, 0.0, -3.0)],
		[HEALTH_PAD, Vector3(-17.0, 0.0, 3.0)],
		[Item.AMMO, Vector3(7.0, 0.0, 12.0)],
		[Item.AMMO, Vector3(-7.0, 0.0, -12.0)],
		[Item.SCOPE_4X, Vector3(16.3, 0.0, 16.3)],
		[Item.LONG_MAGAZINE, Vector3(-16.3, 0.0, -16.3)],
		[Item.MEDKIT, Vector3(18.4, 0.0, 16.3)],
		[Item.MEDKIT, Vector3(-18.4, 0.0, -16.3)],
		[Item.SCOPE_2X, Vector3(4.0, 0.0, 15.0)],
		[Item.COMPENSATOR, Vector3(-4.0, 0.0, -15.0)],
		[Item.GRIP, Vector3(-17.0, 0.0, -7.0)],
		[Weapon.Id.GRENADE, Vector3(3.0, 0.0, -5.0)],
		[Weapon.Id.GRENADE, Vector3(-3.0, 0.0, 5.0)],
	]


func _build() -> void:
	_build_ground()
	_build_edge()
	for half_turn: float in [0.0, 180.0]:
		var turned: Basis = Basis(Vector3.UP, deg_to_rad(half_turn))
		for entry: Array in COVER:
			_stack(entry[0], turned * (entry[1] as Vector3), float(entry[2]) + half_turn, entry[3], entry[4])
		_build_room(half_turn)
		for spot: Vector3 in BARRELS:
			_add_barrel(turned * spot)
	for i: int in NetConfig.MAX_PLAYERS:
		# Opposite pairs, so the first two players start far apart.
		var angle: float = (i / 2) * PI / 4.0 + (i % 2) * PI + PI / 8.0
		var at: Vector3 = Vector3(sin(angle), 0.0, cos(angle)) * 17.0
		spawns.append(Transform3D(Basis(Vector3.UP, angle), at + Vector3.UP * 0.1))


func _build_ground() -> void:
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(half * 2.0, 1.0, half * 2.0), 0.0)
	_show_part(Vector3(0.0, -0.05, 0.0), Vector3(160.0, 0.1, 160.0), 0.0, &"asphalt")
	# Concrete slabs with worn joints where the containers stand.
	for x: int in range(-2, 3):
		for z: int in range(-2, 3):
			_show_part(Vector3(x * 5.0, 0.0, z * 5.0), Vector3(4.96, 0.02, 4.96), 0.0, &"concrete")


## Two sides are halls, two are concrete walls with stacked containers behind them.
func _build_edge() -> void:
	_add_bounds(BOUNDS_HEIGHT)
	for side: int in 4:
		var turn: float = side * 90.0
		var turned: Basis = Basis(Vector3.UP, deg_to_rad(turn))
		var is_hall: bool = side % 2 == 0
		var height: float = HALL_HEIGHT if is_hall else FENCE_HEIGHT
		_show_part(turned * Vector3(0.0, height / 2.0, -half), Vector3(half * 2.0 + 1.2, height, 1.2), turn,
				&"factory" if is_hall else &"wall")
		for i: int in 9: # Pillars every five metres.
			_show_part(turned * Vector3(i * 5.0 - half, height / 2.0 + 0.1, -half + 0.6),
					Vector3(0.45, height + 0.2, 0.3), turn, &"wall")
		if is_hall:
			_show_part(turned * Vector3(0.0, height + 0.15, -half), Vector3(half * 2.0 + 1.6, 0.3, 1.8), turn, &"iron")
			for i: int in 8:
				var gate: bool = i == 2 or i == 5
				var middle: Vector3 = Vector3(i * 5.0 - half + 2.5, 1.7 if gate else 4.4, -half + 0.6)
				_show_part(turned * middle, Vector3(3.4, 3.4, 0.08) if gate else Vector3(3.0, 1.3, 0.08), turn, &"iron")
				_show_part(turned * (middle + Vector3.UP * (1.8 if gate else -0.75)),
						Vector3(3.8 if gate else 3.3, 0.2 if gate else 0.14, 0.24), turn, &"wall")
			continue
		for i: int in 6:
			var piece: String = "container" if (i + side) % 3 else "container_red"
			for level: int in 1 + (i * 7 + side) % 3:
				_put(piece, WorldStyle.place(turned * Vector3(i * 6.6 - 16.5, level * 2.27, -half - 3.0 - level * 0.1),
						turn, Vector3.ONE))


func _build_room(half_turn: float) -> void:
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(half_turn))
	for entry: Array in ROOM:
		var turn: float = float(entry[1]) + half_turn
		var place: Transform3D = WorldStyle.place(turned * (entry[0] as Vector3), turn, Vector3.ONE)
		if not entry[2]:
			_add_part(place * Vector3(0.0, ROOM_SIZE.y / 2.0, 0.0), ROOM_SIZE, turn, &"wall")
			continue
		var post: Vector3 = Vector3((ROOM_SIZE.x - DOOR_SIZE.x) / 2.0, ROOM_SIZE.y, ROOM_SIZE.z)
		for side: float in [-1.0, 1.0]:
			_add_part(place * Vector3(side * (DOOR_SIZE.x + post.x) / 2.0, post.y / 2.0, 0.0), post, turn, &"wall")
		var beam: Vector3 = Vector3(DOOR_SIZE.x, ROOM_SIZE.y - DOOR_SIZE.y, ROOM_SIZE.z)
		_add_part(place * Vector3(0.0, DOOR_SIZE.y + beam.y / 2.0, 0.0), beam, turn, &"wall", false)
		var door: Door = Door.new()
		door.setup_sliding(place, DOOR_SIZE, ROOM_SIZE.z)
		add_child(door)
		doors.append(door)
	var middle: Vector3 = turned * Vector3(16.75, 0.0, 16.75)
	plans.append(Rect2(middle.x - 3.0, middle.z - 3.0, 6.0, 6.0))
	_add_part(turned * Vector3(16.75, ROOM_SIZE.y + 0.07, 16.75), Vector3(6.1, 0.14, 6.1), half_turn, &"iron", false)


func _is_clear(point: Vector3) -> bool:
	for entry: Array in COVER:
		var at: Vector3 = entry[1]
		if point.distance_to(at) < 2.4 or point.distance_to(-at) < 2.4:
			return false
	return true
