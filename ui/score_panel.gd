class_name ScorePanel
extends PanelContainer
## Everybody in the match, best first. The match goes on behind it.

const WIDTH: float = 480.0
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
	_add_row(["", "%s, %s" % [_arena.mode.title, GameMaps.title(Net.map_id)], "Out", "Lost", ""], UiTheme.MUTED, false)
	var place: int = 0
	for id: int in _arena.mode.ranking(_arena.score):
		var info: PlayerInfo = Net.roster.get(id)
		var fighter: Fighter = _arena.fighters.get(id)
		if info == null or fighter == null:
			continue
		place += 1
		_add_row([str(place), info.name, str(_arena.score.kills[id]), str(_arena.score.deaths[id]),
				"" if fighter.alive else "out"], info.look.tag_color().lightened(0.35), id == Net.my_id())


func _add_row(texts: Array[String], color: Color, mine: bool) -> void:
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
	_rows.add_child(back)
