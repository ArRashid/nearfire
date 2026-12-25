extends SceneTree
## Plays a real session through the UI and saves screenshots to build/shots.
## Run both at the same time, in two processes:
##   godot --path . --script tools/play_session.gd -- host
##   godot --path . --script tools/play_session.gd -- join
## The joining player shoots the host, then uses a door, an item, a grenade and a vehicle.
## Exits 0 when both devices saw the same and returned to the lobby, 1 otherwise.

const TIMEOUT: float = 60.0
const PICTURE: String = "res://build/shots/shared.png"


## Stands in for a phone camera: gives the same separate brightness and colour images.
class FakeCamera extends CameraFeed:
	func _init() -> void:
		set_position(CameraFeed.FEED_BACK)

	func _activate_feed() -> bool:
		return true

	func _deactivate_feed() -> void:
		pass

	func look_at_nothing() -> void:
		# Any picture without a code shows whether the preview is upright and coloured.
		var view: Image = Image.load_from_file("res://build/shots/join_home.png")
		view.convert(Image.FORMAT_L8)
		_show(view, Color(0.35, 0.65, 0.0))

	func look_at(picture: Image) -> void:
		var frame: Image = Image.create_empty(1280, 720, false, Image.FORMAT_L8)
		frame.fill(Color(0.3, 0.3, 0.3))
		picture.convert(Image.FORMAT_L8)
		picture.resize(490, 600, Image.INTERPOLATE_LANCZOS)
		frame.blit_rect(picture, Rect2i(0, 0, 490, 600), Vector2i(400, 60))
		_show(frame)

	func _show(frame: Image, color: Color = Color(0.5, 0.5, 0.0)) -> void:
		var light: Image = Image.create_from_data(1280, 720, false, Image.FORMAT_R8, frame.get_data())
		var tint: Image = Image.create_empty(640, 360, false, Image.FORMAT_RG8)
		tint.fill(color)
		set_ycbcr_images(light, tint)


var _role: String = ""
var _net: Node
var _flow: Node


func _initialize() -> void:
	_role = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/shots"))
	create_timer(TIMEOUT).timeout.connect(_finish.bind(false, "timed out"))
	await process_frame
	_net = root.get_node("Net")
	_flow = root.get_node("Flow")
	var settings: Node = root.get_node("Settings")
	settings.file = "user://session_%s.cfg" % _role
	settings.player_name = "Hana" if _role == "host" else "Joe"
	settings.third_person = _role == "host"
	change_scene_to_file("res://ui/menu.tscn")
	await _until(func() -> bool: return current_scene is Node3D)
	await create_timer(0.7).timeout
	await _shot("home")
	if _role == "host":
		await _host()
	else:
		await _join()


func _host() -> void:
	_press("Host a match")
	_net.set_bot_count(2)
	var picture: Image = await current_scene._invite.draw_picture()
	picture.save_png(PICTURE + ".tmp.png")
	DirAccess.rename_absolute(PICTURE + ".tmp.png", PICTURE)
	root.get_node("Settings").bot_level = 0
	await _until(func() -> bool: return _net.can_start() and _net.humans().size() == 2)
	await _shot("lobby")
	_press("Start match")
	await _play()


func _join() -> void:
	_press("Settings")
	await _shot("settings")
	_press("Save")
	_press("Join nearby")
	await _until(func() -> bool: return _find("Hana's game") != null)
	await _shot("join")
	await _until(func() -> bool: return FileAccess.file_exists(PICTURE))
	CameraServer.add_feed(FakeCamera.new())
	_press("Scan QR code")
	var camera: FakeCamera = CameraServer.feeds()[0]
	camera.look_at_nothing()
	for i: int in 10:
		await process_frame
	await _shot("scan")
	camera.look_at(Image.load_from_file(PICTURE))
	await _until(func() -> bool: return _net.state != _net.State.OFFLINE)
	print("join: the camera read the host's shared picture")
	await _until(func() -> bool: return _net.state == _net.State.LOBBY)
	await create_timer(0.3).timeout
	await _shot("lobby")
	_press("Ready")
	await _play()


func _play() -> void:
	await _until(func() -> bool: return _net.state == _net.State.PLAYING)
	await create_timer(0.3).timeout
	var arena: Node = current_scene
	arena._hud.touch.show() # Show phone controls in the picture.
	var other: Node3D
	for id: int in arena.fighters:
		if id > 0 and id != _net.my_id():
			other = arena.fighters[id]
	var start: Vector3 = other.position
	await _shot("match_start")
	Input.action_press("move_forward")
	await create_timer(1.6).timeout
	Input.action_release("move_forward")
	await create_timer(0.6).timeout
	await _shot("match")
	var moved: float = other.position.distance_to(start)
	# Read now: the arena closes as soon as the other device leaves.
	var count: int = arena.fighters.size()
	print("%s: %d fighters, other player moved %.1f m" % [_role, count, moved])
	if _role == "host":
		_net.state_check = Callable() # From here on this script moves players by hand.
	var duel: bool = await _duel(arena, other)
	var things: bool = await _use_things(arena)
	if _role == "join":
		arena._hud._toggle_pause()
		await _shot("pause")
		arena._hud._toggle_pause()
	else:
		await create_timer(1.0).timeout
		arena.referee._end()
	await _until(func() -> bool: return arena.finished)
	await _shot("result")
	await _until(func() -> bool: return _net.state == _net.State.LOBBY \
			and current_scene != null and current_scene.name == "Menu")
	print("%s: back in the lobby with %d players" % [_role, _net.roster.size()])
	# The host stays longer, because its exit closes the arena on the other device.
	await create_timer(1.5 if _role == "host" else 0.2).timeout
	_finish(moved > 4.0 and count == 4 and duel and things, "session")


## Door, item, grenade and vehicle, used by the client and watched by both.
func _use_things(arena: Node) -> bool:
	var control: Node = arena.controller
	var craft: Node3D = arena.vehicles[0]
	var start: Vector3 = craft.position
	var blasts: Array[int] = [0]
	_net.event_received.connect(func(event: Array) -> void:
		if event[0] == 9: # Messages.Event.BLAST
			blasts[0] += 1)
	if _role == "join":
		control.fighter.position = Vector3(18.5, 0.1, 12.6)
		await create_timer(0.8).timeout
		print("join: offered '%s'" % control.prompt)
		control.interact()
		control.fighter.position = arena.map.pads[12][1] + Vector3.UP * 0.1
		await create_timer(0.8).timeout
		print("join: compensator taken: %s" % control.weapons.parts[0])
		control.press(&"grenade")
		control.fighter.position = start + Vector3(-2.2, 0.1, 0.0)
		await create_timer(0.8).timeout
		print("join: offered '%s'" % control.prompt)
		control.interact()
		await create_timer(0.4).timeout
		control.fighter.yaw = PI
		Input.action_press("move_forward")
		await create_timer(1.2).timeout
		await _shot("vehicle")
		Input.action_release("move_forward")
		await create_timer(1.0).timeout
		control.interact()
	var driven: Array[bool] = [false]
	await _until(func() -> bool:
		driven[0] = driven[0] or craft.driver != null
		return _role == "join" or driven[0] and craft.driver == null)
	await create_timer(0.8).timeout
	print("%s: door open %s, blasts %d, craft moved %.1f m to %s" % [_role, arena.map.doors[0].is_open,
			blasts[0], craft.position.distance_to(start), craft.position.snapped(Vector3.ONE * 0.1)])
	return arena.map.doors[0].is_open and blasts[0] == 1 and craft.position.distance_to(start) > 3.0


## The host stands still in the open with bots switched off; the client aims and fires.
func _duel(arena: Node, other: Node3D) -> bool:
	var me: Node3D = arena.controller.fighter
	if _role == "host":
		for brain: Node in arena._brains.values():
			brain.process_mode = Node.PROCESS_MODE_DISABLED
			brain.fighter.wish = Vector2.ZERO
			brain.fighter.position = Vector3(-16.0, 0.0, -16.0)
	me.position = Vector3(3.0, 0.1, 0.0) if _role == "host" else Vector3(-3.0, 0.1, 0.0)
	me.velocity = Vector3.ZERO
	await create_timer(1.0).timeout
	var victim: Node3D = me if _role == "host" else other
	var before: int = arena.score.deaths[victim.id]
	if _role == "join":
		# Only the fire button is simulated; everything else is the real path.
		var end: int = Time.get_ticks_msec() + 6000
		var pictured: bool = false
		while victim.alive and Time.get_ticks_msec() < end:
			# Aim from the camera itself, so third-person offset is covered too.
			var camera: Node3D = arena.controller.camera._camera
			var offset: Vector3 = victim.position + Vector3.UP * 1.1 - camera.global_position
			me.yaw = atan2(-offset.x, -offset.z)
			me.pitch = atan2(offset.y, Vector2(offset.x, offset.z).length())
			arena._hud.touch.firing = true
			await process_frame
			if not pictured and victim.health < 80:
				pictured = true
				await _shot("fight")
		arena._hud.touch.firing = false
	else:
		await _until(func() -> bool: return not me.alive)
	await _shot("eliminated")
	var out: int = arena.score.deaths[victim.id] - before
	print("%s: victim health %d, lost %d, scores %s" % [_role, victim.health, out, arena.score.kills])
	await _until(func() -> bool: return victim.alive)
	print("%s: victim is back with %d health" % [_role, victim.health])
	return out == 1 and victim.health == 100


func _finish(ok: bool, what: String) -> void:
	print("%s: %s %s" % [_role, "ok" if ok else "FAIL", what])
	_flow.leave()
	quit(0 if ok else 1)


func _until(condition: Callable) -> void:
	while not condition.call():
		await process_frame


func _find(text: String) -> Button:
	for button: Button in root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text.begins_with(text):
			return button
	return null


func _press(text: String) -> void:
	_find(text).pressed.emit()


func _shot(shot: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await create_timer(0.15).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/shots/%s_%s.png" % [_role, shot])
