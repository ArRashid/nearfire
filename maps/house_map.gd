class_name HouseMap
extends ArenaMap
## Base of maps with houses that people can enter. A house is a plan of letters seen from
## above: # wall, W window, D door, o opening without a door, + corner.

## Metres per letter pair in a plan: one piece of wall.
const CELL: float = 3.0
const WALL_HEIGHT: float = 3.0
const WALL_THICK: float = 0.2
## Half the width of doors and windows.
const OPENING: float = 0.65
const DOOR_HEIGHT: float = 2.25
const SILL: float = 1.0
const WINDOW_TOP: float = 2.15
const ROOF_RISE: float = 0.42
const EAVES: float = 0.45
const PARAPET: float = 0.55

## Surfaces of the house that is being built.
var _walls: StringName
var _frames: StringName = &"planks"
var _floor: StringName = &"floor"
var _ceiling: StringName = &"planks"
## Of the corners; empty for the same as the walls.
var _posts: StringName = &""
var _flat_roofs: bool = false


func _is_indoors(at: Vector3) -> bool:
	return plans.any(func(plan: Rect2) -> bool: return plan.has_point(Vector2(at.x, at.z)))


## Corner is where the plan's top left + stands, before the half turn.
func _build_house(plan: Array[String], corner: Vector3, half_turn: float, walls: StringName) -> void:
	_walls = walls
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(half_turn))
	for row: int in plan.size():
		for column: int in plan[row].length():
			var mark: String = plan[row][column]
			var at: Vector3 = turned * (corner + Vector3(column, 0.0, row) * CELL / 2.0)
			if mark == "+":
				if _touches_wall(plan, row, column):
					_show_part(at + Vector3.UP * WALL_HEIGHT / 2.0, Vector3(0.24, WALL_HEIGHT, 0.24), half_turn,
							_posts if _posts else walls)
			elif mark != " " and (row % 2 == 0 or column % 2 == 0):
				_build_wall(mark, at, (90.0 if row % 2 == 0 else 0.0) + half_turn)
	var size: Vector3 = Vector3(plan[0].length() / 2, 0.0, plan.size() / 2) * CELL
	var middle: Vector3 = turned * (corner + size / 2.0)
	_show_part(middle + Vector3.UP * 0.01, size + Vector3(0.0, 0.04, 0.0), half_turn, _floor)
	_show_part(middle + Vector3.DOWN * 0.13, size + Vector3(0.36, 0.3, 0.36), half_turn, walls if _flat_roofs else &"concrete") # The foundation.
	_add_part(middle + Vector3.UP * (WALL_HEIGHT + 0.08), size + Vector3(0.2, 0.16, 0.2), half_turn, _ceiling, false)
	if _flat_roofs:
		_build_parapet(middle, size, half_turn)
	else:
		WorldStyle.add_roof(self, middle + Vector3.UP * (WALL_HEIGHT + 0.16), size, half_turn, ROOF_RISE, EAVES, walls)
	var first: Vector3 = turned * corner
	var last: Vector3 = turned * (corner + size)
	plans.append(Rect2(first.x, first.z, last.x - first.x, last.z - first.z).abs())


## A low wall around a flat roof.
func _build_parapet(middle: Vector3, size: Vector3, half_turn: float) -> void:
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(half_turn))
	var y: Vector3 = Vector3.UP * (WALL_HEIGHT + PARAPET / 2.0)
	for side: float in [-1.0, 1.0]:
		_show_part(middle + y + turned * Vector3(side * size.x / 2.0, 0.0, 0.0),
				Vector3(0.3, PARAPET, size.z + 0.3), half_turn, _walls)
		_show_part(middle + y + turned * Vector3(0.0, 0.0, side * size.z / 2.0),
				Vector3(size.x + 0.3, PARAPET, 0.3), half_turn, _walls)


func _touches_wall(plan: Array[String], row: int, column: int) -> bool:
	for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var y: int = row + step.y
		var x: int = column + step.x
		if y >= 0 and y < plan.size() and x >= 0 and x < plan[y].length() and plan[y][x] != " ":
			return true
	return false


## Walls run along the z axis of their place.
func _build_wall(mark: String, at: Vector3, turn: float) -> void:
	var place: Transform3D = WorldStyle.place(at, turn, Vector3.ONE)
	if mark == "#":
		_wall_box(place, 0.0, CELL, 0.0, WALL_HEIGHT)
		return
	var post: float = CELL / 2.0 - OPENING
	for side: float in [-1.0, 1.0]:
		_wall_box(place, side * (OPENING + post / 2.0), post, 0.0, WALL_HEIGHT)
	var bottom: float = SILL if mark == "W" else 0.0
	var top: float = WINDOW_TOP if mark == "W" else DOOR_HEIGHT
	_wall_box(place, 0.0, OPENING * 2.0, top, WALL_HEIGHT, mark == "W")
	if mark == "W":
		_wall_box(place, 0.0, OPENING * 2.0, 0.0, SILL)
		_show_part(place * Vector3(0.0, SILL + 0.01, 0.0), Vector3(0.34, 0.05, OPENING * 2.0 + 0.16), turn, _frames)
	for side: float in [-1.0, 1.0]:
		_show_part(place * Vector3(0.0, (bottom + top) / 2.0, side * OPENING),
				Vector3(0.27, top - bottom, 0.08), turn, _frames)
	_show_part(place * Vector3(0.0, top, 0.0), Vector3(0.27, 0.09, OPENING * 2.0 + 0.16), turn, _frames)
	if mark == "D":
		var door: Door = Door.new()
		door.setup_swinging(place, Vector2(OPENING * 2.0 - 0.08, DOOR_HEIGHT - 0.05))
		add_child(door)
		doors.append(door)


func _wall_box(place: Transform3D, middle: float, length: float, bottom: float, top: float,
		blocks_bots: bool = true) -> void:
	_add_part(place * Vector3(0.0, (bottom + top) / 2.0, middle), Vector3(WALL_THICK, top - bottom, length),
			rad_to_deg(place.basis.get_euler().y), _walls, blocks_bots)
