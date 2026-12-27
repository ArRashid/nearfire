class_name ScreenSolo
extends MenuScreen

var _choice: MatchChoice = MatchChoice.new()
var _gap: Control


func _ready() -> void:
	add_title("SOLO")
	_choice.open.connect(navigate.emit)
	add_child(_choice)
	_gap = Control.new()
	_gap.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_gap)
	add_bots(Settings.solo_bots, 1, func(value: int) -> void: Settings.solo_bots = value)
	var row: HBoxContainer = add_row()
	add_button("Back", back, false, row, &"back").size_flags_stretch_ratio = 0.6
	add_button("Start", _start, true, row, &"confirm")
	enter()


func enter() -> void:
	_choice.display(Settings.game_mode, Settings.game_map, Settings.match_minutes, true)


## Upright there is more height than the picture can use.
func fit(room: float, portrait: bool) -> float:
	_choice.card.custom_minimum_size.y = (room - EDGES) * 9.0 / 16.0 if portrait else 120.0
	_choice.size_flags_vertical = SIZE_FILL if portrait else SIZE_EXPAND_FILL
	_gap.visible = portrait
	return super.fit(room, portrait)


func _start() -> void:
	Settings.save()
	Net.start_solo(Settings.player_name, Settings.solo_bots, Settings.game_mode,
			Settings.game_map, Settings.match_minutes)
