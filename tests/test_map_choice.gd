extends TestCase
## The pages with all maps and modes, and the picture of the map in the lobby and while loading.

const PORT: int = 24690
const ROYALE: StringName = &"battle_royale"

var _menu: Menu
var _other: Node


func after_each() -> void:
	if _other:
		_other.get_node("Net").leave()
		tree.set_multiplayer(null, _other.get_path())
		_other.free()
	Flow.leave()
	Settings.game_mode = GameModes.DEFAULT
	Settings.game_map = GameMaps.DEFAULT
	Settings.match_minutes = 0
	await tree.process_frame


func _open(screen: StringName) -> void:
	tree.change_scene_to_file(Flow.MENU)
	await tree.process_frame
	await until(func() -> bool: return tree.current_scene is Menu, "menu opens")
	_menu = tree.current_scene
	_menu.show_screen(screen)
	await tree.process_frame


func _page() -> ScreenPick:
	return _menu.screens[_menu.current] as ScreenPick


func _tap(title: String) -> void:
	for card: MapCard in _page().cards():
		if card.title() == title:
			card.pressed.emit()
			return
	check(false, "%s is offered" % title)


func _chosen() -> Array[String]:
	var found: Array[String] = []
	for card: MapCard in _page().cards():
		if card.is_chosen():
			found.append(card.title())
	return found


func test_every_map_has_a_picture() -> void:
	for id: StringName in GameMaps.ids():
		check(GameMaps.preview(id) != null, "run tools/make_map_previews.gd for %s" % id)
	check(GameMaps.preview(&"atlantis") == null, "a map without one gives nothing")


func test_a_map_without_a_picture_breaks_nothing() -> void:
	GameMaps._maps[&"new_map"] = ["New Map", "Just built", DockMap, []]
	Settings.game_map = &"new_map"
	await _open(&"map")
	equal(_chosen(), ["New Map"] as Array[String], "it is offered")
	Flow.loading.open(GameModes.create(&"free_for_all"), &"new_map")
	equal(Flow.loading._art.texture.resource_path, LoadingScreen.ART, "the usual picture stands in")
	Flow.loading.open(GameModes.create(&"free_for_all"), &"fort")
	equal(Flow.loading._art.texture, GameMaps.preview(&"fort"), "others show the map")
	Flow.loading.close(0.0)
	await until(func() -> bool: return not Flow.loading.visible, "loading screen closes")
	GameMaps._maps.erase(&"new_map")


func test_choosing_a_map_from_solo() -> void:
	Settings.match_minutes = 15
	await _open(&"solo")
	var choice: MatchChoice = (_menu.screens[&"solo"] as ScreenSolo)._choice
	choice.card.pressed.emit()
	equal(_menu.current, &"map", "the picture opens the page")
	equal(_page().cards().size(), GameMaps.for_mode(Settings.game_mode).size(), "only maps that fit")
	equal(_chosen(), [GameMaps.title(GameMaps.DEFAULT)] as Array[String], "one is marked")
	_menu.screens[_menu.current].back()
	equal([_menu.current, Settings.game_map], [&"solo", GameMaps.DEFAULT], "back changes nothing")
	choice.card.pressed.emit()
	_tap("Old Fort")
	equal([_menu.current, Settings.game_map, Settings.match_minutes], [&"solo", &"fort", 15], "chosen and back")
	equal(choice.card.title(), "Old Fort", "the picture follows")


func test_choosing_a_mode_from_solo() -> void:
	Settings.match_minutes = 15
	await _open(&"solo")
	var choice: MatchChoice = (_menu.screens[&"solo"] as ScreenSolo)._choice
	choice.mode.pressed.emit()
	equal(_page().cards().size(), GameModes.ids().size(), "every mode")
	_tap("Free for All")
	equal(Settings.match_minutes, 15, "the same mode keeps the length")
	choice.mode.pressed.emit()
	_tap("Battle Royale")
	equal([_menu.current, Settings.game_mode, Settings.game_map, Settings.match_minutes],
			[&"solo", ROYALE, GameMaps.for_mode(ROYALE)[0], 0], "own length and best map")


func test_a_host_chooses_without_leaving_the_lobby() -> void:
	await _open(&"home")
	Net.host_game("Me", PORT)
	_menu.show_screen(&"lobby")
	var choice: MatchChoice = (_menu.screens[&"lobby"] as ScreenLobby)._choice
	choice.mode.pressed.emit()
	check(not _menu._invite.is_visible_in_tree(), "the QR card makes room")
	_menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	equal([_menu.current, Net.state], [&"lobby", Net.State.LOBBY], "back goes one step")
	check(_menu._invite.is_visible_in_tree(), "the QR card is back")
	choice.mode.pressed.emit()
	_tap("Battle Royale")
	equal([_menu.current, Net.state, Net.mode_id, Net.map_id],
			[&"lobby", Net.State.LOBBY, ROYALE, GameMaps.for_mode(ROYALE)[0]], "everybody gets the mode")
	choice.card.pressed.emit()
	_tap("Last Village")
	equal([_menu.current, Net.map_id, choice.card.title()], [&"lobby", &"village", "Last Village"], "and the map")


func test_guests_see_the_map_of_the_host() -> void:
	await _open(&"home")
	_other = Node.new()
	tree.root.add_child(_other)
	tree.set_multiplayer(SceneMultiplayer.new(), _other.get_path())
	var host: Node = (load("res://network/net.gd") as GDScript).new()
	host.name = "Net"
	_other.add_child(host)
	host.host_game("Host", PORT + 1)
	Net.join_game("127.0.0.1", "Me", PORT + 1)
	await until(func() -> bool: return Net.state == Net.State.LOBBY, "joins")
	_menu.show_screen(&"lobby")
	var choice: MatchChoice = (_menu.screens[&"lobby"] as ScreenLobby)._choice
	equal(choice.card.title(), "Dock 7", "the map of the host")
	check(not choice.mode.is_visible_in_tree() and choice.card.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"nothing to choose")
	host.set_map(&"street")
	await until(func() -> bool: return choice.card.title() == "Brick Street", "a change arrives")
	equal(choice.card._picture.texture, GameMaps.preview(&"street"), "with its picture")


func test_eight_players_fit() -> void:
	var before: Vector2i = tree.root.size
	tree.root.size = Vector2i(1600, 720)
	await _open(&"home")
	Net.host_game("Me", PORT + 2)
	Net.set_bot_count(7)
	_menu.show_screen(&"lobby")
	for i: int in 3:
		await tree.process_frame
	var lobby: ScreenLobby = _menu.screens[&"lobby"]
	equal(lobby._list.get_child_count(), 8, "one row each")
	check(lobby._list.size.y <= (lobby._list.get_parent() as Control).size.y, "nobody is below the edge")
	check(tree.root.get_visible_rect().encloses(lobby.get_global_rect()), "the lobby fits")
	check(tree.root.get_visible_rect().encloses(_menu._invite.get_global_rect()), "the QR card too")
	tree.root.size = Vector2i(720, 1600)
	for i: int in 4:
		await tree.process_frame
	check(_menu._body.vertical, "it is upright")
	check(lobby._list.size.y <= (lobby._list.get_parent() as Control).size.y, "nor when upright")
	check(tree.root.get_visible_rect().encloses(_menu._invite.get_global_rect()), "and the QR card fits")
	tree.root.size = before


func test_a_finger_scrolls_without_choosing() -> void:
	await _open(&"solo")
	_menu.show_screen(&"map")
	for card: MapCard in _page().cards():
		card.custom_minimum_size.y = 600.0
		check(card.size.y >= UiTheme.TOUCH_HEIGHT, "large enough")
	await tree.process_frame
	await tree.process_frame
	var last: MapCard = _page().cards()[1]
	var at: Vector2 = last.get_global_rect().position + Vector2(100.0, 300.0)
	await _touch(at, true)
	for i: int in 10:
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.position = _on_window(at + Vector2.UP * 20.0 * (i + 1))
		drag.relative = Vector2.UP * 20.0
		Input.parse_input_event(drag)
		await tree.process_frame
	await _touch(at + Vector2.UP * 200.0, false)
	check(_page() != null and _page()._scroll.scroll_vertical > 50, "the list moved")
	equal([_menu.current, Settings.game_map], [&"map", GameMaps.DEFAULT], "nothing was chosen")
	await tree.create_timer(1.5).timeout # It glides on for a moment.
	at = last.get_global_rect().get_center().clamp(Vector2(0.0, 150.0), Vector2(5000.0, 600.0))
	var wanted: String = last.title()
	await _touch(at, true)
	await _touch(at, false)
	equal([_menu.current, GameMaps.title(Settings.game_map)], [&"solo", wanted], "a tap chooses")


func _touch(at: Vector2, down: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.position = _on_window(at)
	event.pressed = down
	Input.parse_input_event(event)
	await tree.process_frame
	await tree.process_frame


func _on_window(at: Vector2) -> Vector2:
	return tree.root.get_final_transform() * at
