extends SceneTree
## Saves pictures of a Battle Royale match to build/shots: from above, in a house, at the
## edge of the storm, inside it, and watching somebody after the end. Plays in Last Village.
## Usage: godot --path . --resolution 1600x720 --script tools/show_royale.gd -- wide

var _shot_name: String
var _arena: Node


func _initialize() -> void:
	_shot_name = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/shots"))
	await process_frame
	root.get_node("Flow").quick = true
	root.get_node("Settings").file = "user://royale_%s.cfg" % _shot_name
	load("res://modes/battle_royale.gd").skip_drop = true
	root.get_node("Net").start_solo("Me", 7, &"battle_royale", &"village")
	await create_timer(1.5).timeout
	_arena = current_scene
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	var me: Node3D = _arena.controller.fighter
	_arena._hud._show_playing(true)
	_arena._hud.touch.show()
	await _shot("start")
	_put(me, Vector3(9.5, 0.1, 12.8), -PI / 2.0)
	_put(_arena.fighters[-1], Vector3(12.0, 0.0, 9.3), PI / 2.0)
	await create_timer(1.0).timeout
	await _shot("house")
	_arena.fighters[-1].position = Vector3(3.0, 0.0, 0.0)
	_arena.fighters[-2].position = Vector3(-2.0, 0.0, 7.0)
	var mode: RefCounted = _arena.mode
	mode.from_zone = Vector3(4.0, 2.0, 11.0)
	mode.to_zone = Vector3(6.0, 3.0, 6.0)
	_put(me, Vector3(4.0, 0.1, 8.0), PI)
	await create_timer(1.0).timeout
	await _shot("edge")
	_put(me, Vector3(-9.0, 0.1, 5.0), PI + 1.7)
	await create_timer(1.6).timeout
	await _shot("storm")
	var above: Camera3D = Camera3D.new()
	_arena.add_child(above)
	above.position = Vector3(0.0, 34.0, 30.0)
	above.rotation_degrees.x = -52.0
	above.make_current()
	mode.from_zone.z = 60.0
	_arena.map.environment.fog_enabled = false
	_arena._hud.hide()
	await _shot("above")
	_arena._hud.show()
	_arena.map.environment.fog_enabled = true
	_arena.controller.camera._camera.make_current()
	_arena.referee.records[1].protected_until = 0.0
	_arena.referee.hurt(1, -1, 100, 0)
	await create_timer(0.8).timeout
	await _shot("out")
	await create_timer(3.0).timeout
	await _shot("watching")
	root.get_node("Flow").leave_to_menu()
	await create_timer(0.5).timeout
	quit()


func _put(fighter: Node3D, at: Vector3, yaw: float) -> void:
	fighter.position = at
	fighter.velocity = Vector3.ZERO
	fighter.yaw = yaw
	fighter.pitch = -0.05


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/shots/%s_royale_%s.png" % [_shot_name, what])
