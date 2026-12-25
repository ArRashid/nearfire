extends SceneTree
## Writes maps/valley_shape.res, the ground of Iron Valley.
## Usage: godot --headless --path . --script tools/build_valley.gd
## Houses, tracks and the stream come from maps/valley_map.gd; run this after moving them.


func _initialize() -> void:
	await process_frame # The autoloads that the map needs are there now.
	load("res://tools/valley_shaper.gd").new().build()
	quit()
