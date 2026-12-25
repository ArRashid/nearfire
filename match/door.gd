class_name Door
extends StaticBody3D
## Slides into the wall or swings open. The host decides; players and bots only ask.

const OPEN_TIME: float = 0.42
const SWING: float = 1.75
## Metres from which the handle shows.
const HANDLE_SEEN: float = 20.0
## The same for the whole door on large maps, where it throws no shadow either.
const SEEN_FROM: float = 60.0

var is_open: bool = false

var _shape: CollisionShape3D = CollisionShape3D.new()
var _panel: Node3D = Node3D.new()
var _property: String
var _closed: float
var _opened: float
var _boards: Dictionary[StringName, SurfaceTool] = {}


## A steel door that disappears sideways into a thick wall. It fills an opening along the
## x axis of the place.
func setup_sliding(place: Transform3D, size: Vector2, wall: float) -> void:
	_add_board(Vector3(0.0, size.y / 2.0, 0.0), Vector3(size.x, size.y, 0.07), &"metal")
	for bar: float in [0.25, 0.75]:
		_add_board(Vector3(0.0, size.y * bar, 0.0), Vector3(size.x, 0.09, 0.11), &"iron")
	_add_board(Vector3(size.x * 0.36, size.y * 0.48, 0.0), Vector3(0.04, 0.3, 0.17), &"iron")
	_property = "position:x"
	_opened = -size.x * 0.97
	set_meta(&"surface", &"metal")
	_finish(place, Vector3(size.x, size.y, wall * 0.6))


## A wooden door. It fills an opening along the z axis of the place.
func setup_swinging(place: Transform3D, size: Vector2) -> void:
	_panel.position.z = -size.x / 2.0 # The hinge.
	_add_board(Vector3(0.0, size.y / 2.0, size.x / 2.0), Vector3(0.045, size.y, size.x), &"planks")
	for bar: float in [0.14, 0.5, 0.86]:
		_add_board(Vector3(0.0, size.y * bar, size.x / 2.0), Vector3(0.075, 0.14, size.x * 0.94), &"planks")
	_add_board(Vector3(0.0, 1.02, size.x * 0.92), Vector3(0.19, 0.03, 0.03), &"metal")
	_property = "rotation:y"
	_opened = SWING
	set_meta(&"surface", &"wood")
	_finish(place, Vector3(0.2, size.y, size.x))


func _add_board(center: Vector3, size: Vector3, surface: StringName) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	if not _boards.has(surface):
		_boards[surface] = SurfaceTool.new()
	_boards[surface].append_from(box, 0, Transform3D(Basis.IDENTITY, center))


func _finish(place: Transform3D, solid: Vector3) -> void:
	transform = place.orthonormalized()
	add_child(_panel)
	for surface: StringName in _boards: # One mesh per surface: a village has many doors.
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = _boards[surface].commit()
		node.material_override = WorldStyle.surface(surface, true)
		if surface == &"metal" and _boards.size() > 1:
			node.visibility_range_end = HANDLE_SEEN
		_panel.add_child(node)
	_boards.clear()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = solid
	_shape.shape = box
	_shape.position.y = solid.y / 2.0
	add_child(_shape)


func _ready() -> void:
	var map: ArenaMap = get_parent() as ArenaMap
	if map == null or is_inf(map.patch):
		return
	for node: GeometryInstance3D in _panel.get_children():
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.visibility_range_end == 0.0:
			node.visibility_range_end = SEEN_FROM


func set_open(yes: bool) -> void:
	is_open = yes
	_shape.set_deferred(&"disabled", yes)
	create_tween().set_trans(Tween.TRANS_QUAD).tween_property(_panel, _property,
			_opened if yes else _closed, OPEN_TIME)
