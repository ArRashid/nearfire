class_name LootItem
extends Node3D
## Something dropped on the ground. The Referee decides who takes it.

var item: int


func setup(new_item: int) -> void:
	item = new_item
	var model: Node3D = Item.make_model(item)
	model.position.y = 0.02
	model.rotation.y = randf() * TAU
	add_child(model)
	add_child(Item.ring(Item.color(item), 0.4))


func _ready() -> void:
	PickupPad.lie_on_ground(self)
