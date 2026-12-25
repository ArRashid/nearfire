class_name PickupPad
extends Node3D
## A place where an item lies and comes back. The Referee decides who takes it.

## Things on a large map are not drawn from farther away.
const SEEN_FROM: float = 36.0
## Dropped things and pads on steep ground follow it.
const FLOOR_NEAR: float = 0.25

var item: int
var available: bool = true

var _item: Node3D = Node3D.new()
var _ring: MeshInstance3D


func setup(new_item: int) -> void:
	item = new_item
	_ring = Item.ring(Item.color(item), 0.6)
	add_child(_ring)
	_item.position.y = 0.02
	_item.rotation.y = 0.6
	add_child(_item)
	_item.add_child(Item.make_model(item))


func _ready() -> void:
	lie_on_ground(self)


## Tilts a thing like the ground below it, and hides it from far away on large maps.
static func lie_on_ground(thing: Node3D) -> void:
	var arena: Arena = thing.get_parent() as Arena
	if arena == null:
		return
	var at: Vector3 = thing.position
	if absf(arena.map.height_at(at.x, at.z) - at.y) < FLOOR_NEAR:
		thing.quaternion = Quaternion(Vector3.UP, arena.map.ground_normal(at.x, at.z))
	if not is_inf(arena.map.patch):
		for mesh: GeometryInstance3D in thing.find_children("*", "GeometryInstance3D", true, false):
			mesh.visibility_range_end = SEEN_FROM
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_available(yes: bool) -> void:
	available = yes
	_item.visible = yes
	_ring.transparency = 0.0 if yes else 0.7
