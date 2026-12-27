extends Node
## Connects the network session to scenes, and runs LAN discovery while hosting.

const MENU: String = "res://ui/menu.tscn"
const ARENA: String = "res://match/arena.tscn"

## Frames a new match stays covered: the first ones are slow and not complete.
const HIDDEN_FRAMES: int = 8
## Seconds to read the name of the map, also on a fast device.
const SHORTEST: float = 1.2
## Parts of the bar: reading files, then building the map.
const READ: float = 0.7
const BUILT: float = 0.92

## Shown once by the menu, for example after the host closed a match.
var notice: String = ""
## False when other devices can only join by typing the address.
var discoverable: bool = false

var loading: LoadingScreen = LoadingScreen.new()
var updater: Updater = Updater.new()
## Opens a match at once, without the loading screen: for tests and pictures.
var quick: bool = DisplayServer.get_name() == "headless"

var _responder: LanResponder
## Counts up with every change of scene, so that an older one stops.
var _trip: int = 0
## Keeps the files of the coming map in memory until the map uses them.
var _held: Array[Resource] = []


func _ready() -> void:
	add_child(FrameGuard.new())
	add_child(loading)
	add_child(updater)
	if not quick:
		loading.intro()
	Net.match_loading.connect(_open_match)
	Net.match_started.connect(_on_match_started)
	Net.lobby_returned.connect(_open.bind(MENU))
	Net.session_ended.connect(_on_session_ended)


func host() -> Error:
	leave()
	var error: Error = Net.host_game(Settings.player_name)
	if error == OK:
		Net.set_mode(Settings.game_mode)
		Net.set_map(Settings.game_map)
		Net.set_minutes(Settings.match_minutes)
		_responder = LanResponder.new()
		_responder.net = Net
		add_child(_responder)
		discoverable = _responder.open() == OK
	return error


func leave() -> void:
	if _responder:
		_responder.queue_free()
		_responder = null
	Net.leave()


func leave_to_menu() -> void:
	leave()
	_open(MENU)


func in_match() -> bool:
	return get_tree().current_scene is Arena


func _on_session_ended(reason: String) -> void:
	# The menu shows its own errors; only a running match has to change scene.
	if in_match() or get_tree().current_scene == null:
		notice = reason
		_open(MENU)


## Loads in steps, so that the picture keeps moving, and shows how far it is.
func _open_match() -> void:
	if quick:
		_open(ARENA)
		return
	_trip += 1
	var trip: int = _trip
	var started: int = Time.get_ticks_msec()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	loading.open(GameModes.create(Net.mode_id, Net.minutes), Net.map_id)
	await _frames(3)
	if trip != _trip:
		return
	get_tree().unload_current_scene() # Two worlds at once are too much for a small phone.
	var waiting: Array[String] = []
	for file: String in MapFiles.OF.get(Net.map_id, []):
		if ResourceLoader.load_threaded_request(file) == OK:
			waiting.append(file)
	var all: float = maxf(waiting.size(), 1.0)
	while not waiting.is_empty() or Time.get_ticks_msec() - started < SHORTEST * 1000.0:
		for file: String in waiting.duplicate():
			if ResourceLoader.load_threaded_get_status(file) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				waiting.erase(file)
				_held.append(ResourceLoader.load_threaded_get(file))
		loading.advance((1.0 - waiting.size() / all) * READ, "Loading the map")
		await get_tree().process_frame
		if trip != _trip:
			return
	loading.advance(BUILT, "Building the map")
	await _frames(3)
	if trip == _trip:
		get_tree().change_scene_to_file(ARENA)
		loading.advance(BUILT, "Waiting for players")


func _on_match_started(_order: PackedInt32Array) -> void:
	_held.clear()
	loading.advance(1.0, "Ready")
	await _frames(HIDDEN_FRAMES)
	loading.close()


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _open(scene: String) -> void:
	_trip += 1
	_held.clear()
	loading.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(scene)
