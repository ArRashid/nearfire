class_name ResultPanel
extends MenuScreen
## Final ranking.


func fill(arena: Arena) -> void:
	var ranking: Array[int] = arena.mode.ranking(arena.score)
	var won: bool = ranking[0] == Net.my_id()
	add_title("YOU WIN" if won else "%s WINS" % _name(ranking[0]))
	for i: int in ranking.size():
		var row: HBoxContainer = add_row()
		var id: int = ranking[i]
		var label: Label = add_label("%d.  %s" % [i + 1, _name(id)], false, row)
		label.add_theme_color_override("font_color", arena.fighters[id].color().lightened(0.3))
		var numbers: Label = add_label("%d out   %d lost" % [arena.score.kills[id],
				arena.score.deaths[id]], true, row)
		numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if Net.solo:
		var again: Callable = func() -> void:
			Net.start_solo(Settings.player_name, Settings.solo_bots, Net.mode_id, Net.map_id)
		add_button("Play again", again, true, self, &"confirm")
		add_button("Main menu", Flow.leave_to_menu, false, self, &"back")
	else:
		add_label("Returning to the lobby...")
	Sfx.play(&"confirm")


func _name(id: int) -> String:
	var info: PlayerInfo = Net.roster.get(id)
	return info.name if info else "?"
