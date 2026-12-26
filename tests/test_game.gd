extends TestCase
## Real scenes: every menu screen, then a solo match with bots.


func _scene() -> Node:
	return tree.current_scene


func after_each() -> void:
	tree.root.get_node("Flow").leave()


func test_settings_round_trip() -> void:
	Settings.player_name = "Zed"
	Settings.quality = 0
	Settings.save()
	Settings.player_name = ""
	Settings.quality = 2
	Settings.load_file()
	equal(Settings.player_name, "Zed", "name")
	equal(Settings.quality, 0, "quality")
	equal(NetConfig.clean_name("   "), "Player", "empty name")
	equal(NetConfig.clean_name("x".repeat(99)).length(), NetConfig.MAX_NAME_LENGTH, "long name")


func test_every_menu_screen_opens() -> void:
	tree.change_scene_to_file(Flow.MENU)
	await until(func() -> bool: return _scene() is Menu, "menu opens")
	var menu: Menu = _scene()
	for screen: StringName in menu.screens:
		menu.show_screen(screen)
		await tree.process_frame
		check(menu.screens[screen].visible, "%s is visible" % screen)
	menu.show_screen(&"home")


func test_scan_screen_joins_or_explains() -> void:
	tree.change_scene_to_file(Flow.MENU)
	await until(func() -> bool: return _scene() is Menu, "menu opens")
	var menu: Menu = _scene()
	menu.show_screen(&"scan")
	var scan: ScreenScan = menu.screens[&"scan"]
	check(not scan.use_code("https://example.com"), "other codes are refused")
	check(scan._status.text.contains("not from Nearfire"), "says why")
	check(not scan.use_code("nearfire://join/999/24570/10.0.0.1"), "other version is refused")
	scan.read_picture(Image.create_empty(50, 50, false, Image.FORMAT_RGB8), "")
	await until(func() -> bool: return scan._status.text.begins_with("No QR code"), "empty picture")
	var file: PackedByteArray = QrEncoder.image("nearfire://join/%d/24640/192.168.250.250"
			% NetConfig.PROTOCOL).save_jpg_to_buffer(0.8)
	scan.read_picture(QrDevice.decode_image(file), "")
	await until(func() -> bool: return Net.state == Net.State.JOINING, "picture starts joining")
	equal(menu.current, &"join", "join screen shows progress")
	check(QrDevice.decode_image("not a picture at all".to_utf8_buffer()) == null, "junk file")
	Flow.leave()
	Net.host_game("Me", 24641)
	menu.show_screen(&"lobby")
	equal(menu._invite.visible, true, "host sees the QR card")
	if menu._invite._code.texture: # This PC may be offline.
		var link: JoinLink = JoinLink.parse(QrDecoder.read_still(menu._invite._code.texture.get_image()))
		equal(link.addresses[0], LanScanner.local_addresses()[0], "code holds this device's address")
	menu.show_screen(&"home")
	Flow.leave()


func test_lobby_list_and_touch_controls_are_on_screen() -> void:
	tree.change_scene_to_file(Flow.MENU)
	await until(func() -> bool: return _scene() is Menu, "menu opens")
	var view: Rect2 = tree.root.get_visible_rect()
	Net.host_game("Me", 24630)
	(_scene() as Menu).show_screen(&"lobby")
	Net.set_bot_count(3)
	await tree.process_frame
	await tree.process_frame
	var lobby: ScreenLobby = (_scene() as Menu).screens[&"lobby"]
	equal(lobby._list.get_child_count(), 4, "one row per player")
	check((lobby._list.get_parent() as Control).size.y > 150.0, "player list has room")
	check(view.encloses(lobby.get_global_rect()), "lobby fits the screen")
	Net.start_match()
	await until(func() -> bool: return _scene() is Arena and _scene().fighters.size() == 4, "match")
	var hud: MatchHud = (_scene() as Arena)._hud
	hud.touch.show()
	await tree.process_frame
	check(hud.touch.size.y > view.size.y * 0.8, "touch area covers the screen")
	check(hud._menu_button.global_position.x > view.size.x * 0.8, "menu button is top right")
	for id: StringName in hud.touch.buttons:
		var button: TouchButton = hud.touch.buttons[id]
		check(hud.touch.get_global_rect().encloses(Rect2(button.global_position, button.size)),
				"%s is on the screen" % id)
	hud.touch._on_touch(_touch(0, Vector2(200, 500), true))
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = Vector2(200, 300)
	hud.touch._on_drag(drag)
	equal(hud.touch.move, Vector2.UP, "joystick up walks forward")
	hud.touch._on_touch(_touch(0, Vector2(200, 300), false))
	equal(hud.touch.move, Vector2.ZERO, "releasing stops")


func _touch(index: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	return event


func test_solo_match_with_bots() -> void:
	tree.change_scene_to_file(Flow.MENU)
	await until(func() -> bool: return _scene() is Menu, "menu opens")
	Net.start_solo("Me", 3)
	await until(func() -> bool: return _scene() is Arena and _scene().fighters.size() == 4,
			"four fighters spawn")
	var arena: Arena = _scene()
	var me: Fighter = arena.fighters[1]
	equal(me.role, Fighter.Role.LOCAL, "own role")
	await until(func() -> bool: return me.is_on_floor(), "player stands on the floor")
	var bots: Array = arena.fighters.values().filter(
			func(f: Fighter) -> bool: return f.role == Fighter.Role.BOT)
	equal(bots.size(), 3, "bot count")
	arena.referee.records[1].protected_until = INF
	var walked: Array[float] = [0.0, 0.0, 0.0]
	Input.action_press("move_forward")
	var mine: Vector3 = me.position
	for i: int in 10: # Along the way: a bot in a fight may end where it began.
		var before: Array = bots.map(func(f: Fighter) -> Vector3: return f.position)
		await tree.create_timer(0.15).timeout
		for bot: int in bots.size():
			walked[bot] += bots[bot].position.distance_to(before[bot])
	Input.action_release("move_forward")
	check(me.position.distance_to(mine) > 4.0, "player walks")
	check(me.position.length() < mine.length(), "forward leads to the middle of the map")
	for i: int in bots.size():
		check(walked[i] > 1.0, "bot %d walks: %.1f m" % [i, walked[i]])
	arena._hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	arena._hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST) # Android 16 says it twice.
	check(not arena._hud._pause.visible, "one swipe from the edge is an accident")
	await tree.create_timer(0.3).timeout
	arena._hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(arena._hud._pause.visible, "two open the menu")
	var frozen: Vector3 = bots[0].position
	await tree.create_timer(0.3).timeout
	equal(bots[0].position, frozen, "solo pause stops bots")
	Flow.leave_to_menu()
	await until(func() -> bool: return _scene() is Menu, "back to the menu")
	equal(Net.state, Net.State.OFFLINE, "session closed")


func test_spawns_and_waypoints_are_free() -> void:
	for id: StringName in GameMaps.ids():
		await _check_places(GameMaps.create(id))


func _check_places(map: ArenaMap) -> void:
	tree.root.add_child(map)
	await tree.physics_frame
	await tree.physics_frame
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var body: CapsuleShape3D = CapsuleShape3D.new()
	body.radius = 0.35
	body.height = 1.6
	query.shape = body
	var points: Array[Vector3] = map.waypoints.duplicate()
	for spawn: Transform3D in map.spawns:
		points.append(spawn.origin)
	for pad: Array in map.pads:
		points.append(pad[1])
	check(map.waypoints.size() > 20, "enough waypoints")
	for point: Vector3 in points:
		query.transform.origin = point + Vector3.UP
		check(map.get_world_3d().direct_space_state.intersect_shape(query).is_empty(),
				"blocked point %s" % point)
	for spawn: Transform3D in map.spawns:
		for pad: Array in map.pads.slice(0, map.pads.size() - map.hidden_pads):
			var path: PackedVector3Array = map.path_between(spawn.origin, pad[1])
			check(not path.is_empty() and path[-1].distance_to(pad[1]) < 0.8,
					"path from %s to %s" % [spawn.origin, pad[1]])
	map.free()


func test_loading_screen_covers_the_change_of_scene() -> void:
	tree.change_scene_to_file(Flow.MENU)
	await until(func() -> bool: return _scene() is Menu, "menu opens")
	Flow.quick = false
	Net.start_solo("Me", 2)
	check(Flow.loading.visible, "covers the screen at once")
	await until(func() -> bool: return _scene() is Arena and Net.state == Net.State.PLAYING, "match starts")
	await until(func() -> bool: return not Flow.loading.visible, "opens the view")
	equal(_scene().fighters.size(), 3, "everybody is there")
	Net.start_solo("Me", 2) # Play again, and the session ends while it loads.
	await until(func() -> bool: return _scene() == null, "old match is gone")
	Net._end_session("The host left.")
	await until(func() -> bool: return _scene() is Menu, "back to the menu")
	equal((_scene() as Menu)._notice.text, "The host left.", "says why")
	await until(func() -> bool: return not Flow.loading.visible, "menu can be used")
	await tree.create_timer(1.5).timeout
	check(_scene() is Menu, "the old loading does not come back")
	Flow.quick = true


func test_files_read_ahead_exist() -> void:
	for map: StringName in GameMaps.ids():
		check(MapFiles.OF.has(map), "%s has a list" % map)
		for file: String in MapFiles.OF.get(map, []):
			check(ResourceLoader.exists(file), file)
