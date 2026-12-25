class_name ScreenSolo
extends MenuScreen


func _ready() -> void:
	add_title("SOLO")
	add_match_choice()
	add_gap()
	add_stepper("Bots", Settings.solo_bots, 1, NetConfig.MAX_PLAYERS - 1,
			func(value: int) -> void: Settings.solo_bots = value)
	add_bot_level()
	add_button("Start", _start, true, self, &"confirm")
	add_button("Back", back, false, self, &"back")


func _start() -> void:
	Settings.save()
	Net.start_solo(Settings.player_name, Settings.solo_bots, Settings.game_mode,
			Settings.game_map)
