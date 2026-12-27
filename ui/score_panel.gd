class_name ScorePanel
extends PanelContainer
## Everybody in the match, best first. The match goes on behind it.

const WIDTH: float = 480.0
const TEAMS_WIDTH: float = 860.0
const REFRESH: float = 0.5
const COLUMNS: Array[float] = [36.0, 0.0, 70.0, 70.0, 80.0]

var _arena: Arena
var _rows: VBoxContainer = VBoxContainer.new()
var _clock: float = 0.0


func _ready() -> void:
	custom_minimum_size.x = WIDTH
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 10, 16.0))
	_rows.add_theme_constant_override("separation", 5)
	add_child(_rows)
	hide()


func open(arena: Arena) -> void:
	_arena = arena
	show()
	_fill()


func _process(delta: float) -> void:
	_clock += delta
	if visible and _clock > REFRESH:
		_fill()


func _fill() -> void:
	_clock = 0.0
	MenuScreen.clear(_rows)
	var in_teams: bool = _arena.mode.teams > 0
	_add_row(_rows, ["", "%s, %s" % [_arena.mode.title, GameMaps.title(Net.map_id)], "" if in_teams else "Out", "" if in_teams else "Lost", ""], UiTheme.MUTED, false)
	if not in_teams:
		_add_players(_rows, _arena.mode.ranking(_arena.score))
		return
	var upright: bool = UiTheme.is_upright(self)
	custom_minimum_size.x = WIDTH if upright else TEAMS_WIDTH
	var groups: BoxContainer = BoxContainer.new()
	groups.vertical = upright
	groups.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.add_child(groups)
	for team: int in (_arena.mode as TeamMode).by_rank():
		var group: VBoxContainer = VBoxContainer.new()
		group.size_flags_horizontal = SIZE_EXPAND_FILL
		group.mouse_filter = MOUSE_FILTER_IGNORE
		group.add_theme_constant_override("separation", 5)
		groups.add_child(group)
		group.add_child(TeamHeader.new(_arena.mode, team))
		_add_row(group, ["", "", "Out", "Lost", ""], UiTheme.MUTED, false)
		_add_players(group, _arena.mode.ranking(_arena.score).filter(func(id: int) -> bool: return _arena.mode.team_of(id) == team))


func _add_players(parent: Node, ids: Array[int]) -> void:
	var place: int = 0
	for id: int in ids:
		var info: PlayerInfo = Net.roster.get(id)
		var fighter: Fighter = _arena.fighters.get(id)
		if info == null or fighter == null:
			continue
		place += 1
		_add_row(parent, [str(place), info.name, str(_arena.score.kills[id]), str(_arena.score.deaths[id]),
				"" if fighter.alive else "out"], UiTheme.name_color(info, _arena.mode), id == Net.my_id())


func _add_row(parent: Node, texts: Array[String], color: Color, mine: bool) -> void:
	var back: PanelContainer = PanelContainer.new()
	back.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.ACCENT, 0.25) if mine else UiTheme.ROW, 4, 5.0))
	var line: HBoxContainer = HBoxContainer.new()
	back.add_child(line)
	for i: int in texts.size():
		var label: Label = Label.new()
		label.text = texts[i]
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", color if i == 1 else UiTheme.TEXT)
		if COLUMNS[i] > 0.0:
			label.custom_minimum_size.x = COLUMNS[i]
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			label.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(label)
	parent.add_child(back)
