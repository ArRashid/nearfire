extends Node
## Player preferences, saved on this device only.

signal changed

enum Quality { LOW, MEDIUM, HIGH }
enum Gyro { OFF, AIMING, ALWAYS }
## Matches the choice in the settings screen.
enum Screen { LANDSCAPE, PORTRAIT, AUTO }

const SENSITIVITY_MIN: float = 0.3
const SENSITIVITY_MAX: float = 3.0
const ORIENTATION: Dictionary[int, int] = {
	Screen.LANDSCAPE: DisplayServer.SCREEN_SENSOR_LANDSCAPE,
	Screen.PORTRAIT: DisplayServer.SCREEN_SENSOR_PORTRAIT,
	Screen.AUTO: DisplayServer.SCREEN_SENSOR,
}
const BASE_SIZE: Vector2i = Vector2i(1280, 720)
const EFFECTS_BUS: StringName = &"Effects"
const RENDER_SCALE: Dictionary[int, float] = {0: 0.7, 1: 0.85, 2: 1.0}

var file: String = "user://settings.cfg"
var player_name: String = ""
var third_person: bool = true
var sensitivity: float = 1.0
## While aiming or looking through a scope.
var aim_sensitivity: float = 1.0
## How short the way to full speed is on the joystick.
var move_sensitivity: float = 1.0
var aim_help: bool = true
## The aim buttons work while held, instead of once on and once off.
var hold_to_aim: bool = false
var gyro: int = Gyro.OFF
var gyro_speed: float = 1.0
var auto_pickup: bool = true
var auto_reload: bool = true
var screen: int = Screen.LANDSCAPE
var quality: int = Quality.MEDIUM
var volume: float = 0.8
var effects_volume: float = 1.0
var solo_bots: int = 3
## See BotLevels.
var bot_level: int = BotLevels.NORMAL
## Length of a match, 0 for the usual one of the mode.
var match_minutes: int = 0
var game_mode: StringName = GameModes.DEFAULT
var game_map: StringName = GameMaps.DEFAULT
var last_address: String = ""
## See PlayerLook. Kept as numbers, so that nobody changes it by accident.
var look_row: PackedInt32Array = PlayerLook.for_slot(0).to_row()
var show_speed: bool = false
## Lowers the picture size by itself when the device cannot keep up.
var auto_quality: bool = true
## Asks GitHub once a day. Has no effect in the F-Droid version.
var look_for_updates: bool = true
## Unix time.
var last_update_check: int = 0


func _ready() -> void:
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, EFFECTS_BUS)
	get_tree().root.size_changed.connect(_fit_screen)
	load_file()
	apply()


func load_file() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(file) # A missing file simply leaves every default in place.
	player_name = NetConfig.clean_name(str(config.get_value("player", "name", _default_name())))
	third_person = bool(config.get_value("player", "third_person", true))
	sensitivity = clampf(float(config.get_value("player", "sensitivity", 1.0)),
			SENSITIVITY_MIN, SENSITIVITY_MAX)
	aim_sensitivity = clampf(float(config.get_value("player", "aim_sensitivity", 1.0)),
			SENSITIVITY_MIN, SENSITIVITY_MAX)
	move_sensitivity = clampf(float(config.get_value("player", "move_sensitivity", 1.0)), 0.5, 2.0)
	aim_help = bool(config.get_value("player", "aim_help", true))
	hold_to_aim = bool(config.get_value("player", "hold_to_aim", false))
	gyro = clampi(int(config.get_value("player", "gyro", Gyro.OFF)), 0, 2)
	gyro_speed = clampf(float(config.get_value("player", "gyro_speed", 1.0)),
			SENSITIVITY_MIN, SENSITIVITY_MAX)
	auto_pickup = bool(config.get_value("player", "auto_pickup", true))
	auto_reload = bool(config.get_value("player", "auto_reload", true))
	screen = clampi(int(config.get_value("video", "screen", Screen.LANDSCAPE)), 0, 2)
	effects_volume = clampf(float(config.get_value("audio", "effects", 1.0)), 0.0, 1.0)
	quality = clampi(int(config.get_value("video", "quality", Quality.MEDIUM)), 0, 2)
	volume = clampf(float(config.get_value("audio", "volume", 0.8)), 0.0, 1.0)
	solo_bots = clampi(int(config.get_value("match", "solo_bots", 3)), 1, NetConfig.MAX_PLAYERS - 1)
	# Until 0.12 there were three levels, without Beginner before them.
	var before: int = clampi(int(config.get_value("match", "bot_level", 1)), 0, 2) + 1
	bot_level = clampi(int(config.get_value("match", "bot_skill", before)), 0, BotLevels.MIXED)
	match_minutes = int(config.get_value("match", "minutes", 0))
	if not GameModes.is_length(match_minutes):
		match_minutes = 0
	game_mode = StringName(str(config.get_value("match", "game_mode", GameModes.DEFAULT)))
	if not GameModes.has(game_mode): # Saved by another version.
		game_mode = GameModes.DEFAULT
	game_map = StringName(str(config.get_value("match", "game_map", GameMaps.DEFAULT)))
	if not GameMaps.fits(game_map, game_mode):
		game_map = GameMaps.for_mode(game_mode)[0]
	var saved: Variant = config.get_value("player", "look", PackedInt32Array())
	look_row = PlayerLook.from_row(saved).to_row() if saved is PackedInt32Array and saved.size() == PlayerLook.SIZE \
			else PlayerLook.for_slot(0).to_row()
	show_speed = bool(config.get_value("video", "show_speed", false))
	auto_quality = bool(config.get_value("video", "auto_quality", true))
	look_for_updates = bool(config.get_value("update", "look", true))
	last_update_check = int(config.get_value("update", "last_check", 0))
	last_address = str(config.get_value("match", "last_address", ""))


func save() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("update", "look", look_for_updates)
	config.set_value("update", "last_check", last_update_check)
	config.set_value("player", "name", player_name)
	config.set_value("player", "third_person", third_person)
	config.set_value("player", "sensitivity", sensitivity)
	config.set_value("player", "aim_sensitivity", aim_sensitivity)
	config.set_value("player", "move_sensitivity", move_sensitivity)
	config.set_value("player", "aim_help", aim_help)
	config.set_value("player", "hold_to_aim", hold_to_aim)
	config.set_value("player", "gyro", gyro)
	config.set_value("player", "gyro_speed", gyro_speed)
	config.set_value("player", "auto_pickup", auto_pickup)
	config.set_value("player", "auto_reload", auto_reload)
	config.set_value("video", "screen", screen)
	config.set_value("audio", "effects", effects_volume)
	config.set_value("video", "quality", quality)
	config.set_value("audio", "volume", volume)
	config.set_value("match", "solo_bots", solo_bots)
	config.set_value("match", "bot_skill", bot_level)
	config.set_value("match", "minutes", match_minutes)
	config.set_value("match", "game_mode", String(game_mode))
	config.set_value("match", "game_map", String(game_map))
	config.set_value("player", "look", look_row)
	config.set_value("video", "show_speed", show_speed)
	config.set_value("video", "auto_quality", auto_quality)
	config.set_value("match", "last_address", last_address)
	var error: Error = config.save(file)
	if error != OK:
		push_warning("Settings were not saved: %s" % error_string(error))


func apply() -> void:
	var root: Window = get_tree().root
	root.scaling_3d_scale = RENDER_SCALE[quality]
	root.msaa_3d = Viewport.MSAA_DISABLED if quality == Quality.LOW else Viewport.MSAA_2X
	AudioServer.set_bus_volume_db(0, linear_to_db(volume))
	AudioServer.set_bus_mute(0, is_zero_approx(volume))
	var effects: int = AudioServer.get_bus_index(EFFECTS_BUS)
	AudioServer.set_bus_volume_db(effects, linear_to_db(maxf(effects_volume, 0.001)))
	AudioServer.set_bus_mute(effects, is_zero_approx(effects_volume))
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(ORIENTATION[screen])
	_fit_screen()
	changed.emit()


## Upright, the short side counts, so buttons and text keep their size.
func _fit_screen() -> void:
	var root: Window = get_tree().root
	var wanted: Vector2i = Vector2i(BASE_SIZE.y, BASE_SIZE.x) if root.size.y > root.size.x else BASE_SIZE
	if root.content_scale_size != wanted:
		root.content_scale_size = wanted


## A fresh copy of what this player chose to look like.
func look() -> PlayerLook:
	return PlayerLook.from_row(look_row)


func shadows_enabled() -> bool:
	return quality != Quality.LOW


func _default_name() -> String:
	return "Player%d" % randi_range(100, 999)
