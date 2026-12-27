class_name ResultPanel
extends MenuScreen
## Final ranking, in two groups when there were teams.

const TEAMS_WIDTH: float = 900.0


func fill(arena: Arena) -> void:
	var mode: GameMode = arena.mode
	var ranking: Array[int] = mode.ranking(arena.score)
	add_title(mode.headline(arena.score, Net.my_id()))
	if mode.teams == 0:
		for i: int in ranking.size():
			_add_player(self, arena, ranking[i], "%d.  " % (i + 1))
	else:
		_add_teams(arena, ranking)
	if Net.solo:
		var again: Callable = func() -> void:
			Net.start_solo(Settings.player_name, Settings.solo_bots, Net.mode_id, Net.map_id, Net.minutes)
		add_button("Play again", again, true, self, &"confirm")
		add_button("Main menu", Flow.leave_to_menu, false, self, &"back")
	else:
		add_label("Returning to the lobby...")
	Sfx.play(&"confirm")


## Side by side, or below each other on an upright screen. The better team comes first.
func _add_teams(arena: Arena, ranking: Array[int]) -> void:
	var upright: bool = UiTheme.is_upright(self)
	if not upright:
		custom_minimum_size.x = TEAMS_WIDTH
	var groups: BoxContainer = BoxContainer.new()
	groups.vertical = upright
	groups.add_theme_constant_override("separation", 14 if upright else 36)
	add_child(groups)
	for team: int in (arena.mode as TeamMode).by_rank():
		var group: VBoxContainer = VBoxContainer.new()
		group.size_flags_horizontal = SIZE_EXPAND_FILL
		group.add_theme_constant_override("separation", 6)
		groups.add_child(group)
		group.add_child(TeamHeader.new(arena.mode, team))
		for id: int in ranking:
			if arena.mode.team_of(id) == team:
				_add_player(group, arena, id)


func _add_player(parent: Node, arena: Arena, id: int, place: String = "") -> void:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	var info: PlayerInfo = Net.roster.get(id)
	var label: Label = add_label(place + (info.name if info else "?"), false, row)
	if info:
		label.add_theme_color_override("font_color", UiTheme.name_color(info, arena.mode))
	if arena.mode.teams > 0: # Long names must not make the two groups uneven.
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if id == Net.my_id():
			label.add_theme_color_override("font_color", UiTheme.ACCENT)
	var numbers: Label = add_label("%d out   %d lost" % [arena.score.kills[id], arena.score.deaths[id]], true, row)
	numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if arena.mode.teams > 0:
		numbers.autowrap_mode = TextServer.AUTOWRAP_OFF
		numbers.size_flags_horizontal = SIZE_SHRINK_END
