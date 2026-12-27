class_name MatchChoice
extends VBoxContainer
## The picture of the map, the mode and the length of the coming match. Who may choose taps the
## picture or the mode for a page with all of them; guests of a lobby only see them.

signal open(screen: StringName)

var card: MapCard = MapCard.new()
var mode: Button
var time: Button

var _row: HBoxContainer = HBoxContainer.new()
var _headline: Label = Label.new()
var _rules: Label = Label.new()


func _init() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	card.pressed.connect(_go.bind(&"map"))
	add_child(card)
	mode = _add_button(_go.bind(&"mode"))
	time = _add_button(_next_length)
	time.size_flags_stretch_ratio = 0.4
	add_child(_row)
	_headline.add_theme_font_override("font", UiTheme.TITLE_FONT)
	_headline.add_theme_font_size_override("font_size", 30)
	add_child(_headline)
	_rules.theme_type_variation = &"MutedLabel"
	_rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_rules)


## Keeps the choice for the next time, and tells the lobby if this device hosts one.
static func use(mode_id: StringName, map: StringName, minutes: int) -> void:
	Settings.game_mode = mode_id
	Settings.game_map = map
	Settings.match_minutes = minutes
	Settings.save()
	Net.set_mode(mode_id) # Net ignores these without an own lobby.
	Net.set_map(map)
	Net.set_minutes(minutes)


func display(mode_id: StringName, map: StringName, minutes: int, can_choose: bool) -> void:
	var chosen: GameMode = GameModes.create(mode_id, minutes)
	var length: String = "%d min" % roundi(chosen.match_time / 60.0)
	card.show_map(map)
	card.mark("Change" if can_choose else "", false)
	card.mouse_filter = MOUSE_FILTER_PASS if can_choose else MOUSE_FILTER_IGNORE
	card.focus_mode = FOCUS_ALL if can_choose else FOCUS_NONE
	mode.text = chosen.title
	time.text = length
	_row.visible = can_choose
	_headline.visible = not can_choose
	_headline.text = "%s, %s" % [chosen.title, length]
	_rules.text = chosen.description()


func _add_button(action: Callable) -> Button:
	var button: Button = Button.new()
	button.custom_minimum_size.y = UiTheme.TOUCH_HEIGHT
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(Sfx.play.bind(&"click"))
	button.pressed.connect(action)
	_row.add_child(button)
	return button


func _go(screen: StringName) -> void:
	open.emit(screen)


func _next_length() -> void:
	var now: GameMode = GameModes.create(Settings.game_mode, Settings.match_minutes)
	var at: int = GameMode.TIMES.find(roundi(now.match_time / 60.0))
	use(Settings.game_mode, Settings.game_map, GameMode.TIMES[(at + 1) % GameMode.TIMES.size()])
	display(Settings.game_mode, Settings.game_map, Settings.match_minutes, true)
