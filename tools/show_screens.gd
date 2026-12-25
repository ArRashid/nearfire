extends SceneTree
## Saves pictures of the player screen, match, scores, bag, settings and layout editor to build/shots.
## Usage: godot --path . --resolution 1600x720 --script tools/show_screens.gd -- wide
## An upright resolution such as 720x1600 shows portrait. The last word names the files.

var _shot_name: String


func _initialize() -> void:
	_shot_name = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/shots"))
	await process_frame
	root.get_node("Flow").quick = true
	var settings: Node = root.get_node("Settings")
	settings.file = "user://screens_%s.cfg" % _shot_name
	settings.auto_pickup = false
	DirAccess.remove_absolute("user://screens_%s_controls.json" % _shot_name)
	change_scene_to_file("res://ui/menu.tscn")
	await create_timer(0.6).timeout
	current_scene.show_screen(&"settings")
	current_scene.screens[&"settings"]._open_page(1)
	await _shot("settings")
	current_scene.show_screen(&"player")
	await create_timer(0.8).timeout
	await _shot("player")
	root.get_node("Net").host_game("Me", 24650)
	current_scene.show_screen(&"lobby")
	await _shot("lobby")
	root.get_node("Flow").leave()
	root.get_node("Net").start_solo("Me", 3)
	await create_timer(1.0).timeout
	var arena: Node = current_scene
	for brain: Node in arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
		brain.fighter.wish = Vector2.ZERO
	var me: Node3D = arena.controller.fighter
	var bots: Array = arena._brains.keys()
	var hud: Node = arena._hud
	hud._show_playing(true)
	hud.touch.show()
	_put(me, Vector3(4.0, 0.0, -10.5), PI)
	for i: int in 3:
		_put(arena.fighters[bots[i]], Vector3(2.0 + i * 2.0, 0.0, -5.0), 0.0)
	arena.fighters[bots[1]].set_stance(1)
	arena.fighters[bots[2]].set_stance(2)
	arena.referee.hurt(1, bots[0], 30, 0)
	await create_timer(0.7).timeout
	await _shot("stances")
	arena.controller.press(&"scope")
	await create_timer(0.5).timeout
	await _shot("scope")
	arena.controller.press(&"scope")
	_put(me, Vector3(18.5, 0.0, 12.0), PI)
	await create_timer(0.5).timeout
	await _shot("door")
	arena.referee.use_door(1, 0)
	await create_timer(0.5).timeout
	await _shot("door_open")
	_put(me, Vector3(15.0, 0.0, -11.0), -PI / 2.0)
	await create_timer(0.4).timeout
	arena.controller.interact()
	await create_timer(0.7).timeout
	await _shot("vehicle")
	arena.controller.interact()
	for item: int in [20, 21, 22, 24]:
		arena.referee.records[1].weapons.give(item)
	arena.referee._send_bag(1)
	hud.toggle_bag()
	await _shot("bag")
	hud.toggle_bag()
	hud.toggle_scores()
	await _shot("scores")
	hud._toggle_pause()
	hud._pause_settings._customize()
	var editor: Node = load("res://controls/layout_editor.gd").active
	await create_timer(0.3).timeout
	editor.canvas.select(&"fire")
	await _shot("editor")
	editor._show_layouts()
	await _shot("editor_layouts")
	editor._show_controls()
	await _shot("editor_buttons")
	editor.close()
	quit()


func _put(fighter: Node3D, at: Vector3, yaw: float) -> void:
	fighter.position = at
	fighter.velocity = Vector3.ZERO
	fighter.yaw = yaw


func _shot(shot: String) -> void:
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/shots/%s_%s.png" % [_shot_name, shot])
