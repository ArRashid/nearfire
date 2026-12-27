class_name TeamHeader
extends PanelContainer
## Name and points of a team above its players.

const FONT_SIZE: int = 26


func _init(mode: TeamMode, team: int) -> void:
	var color: Color = UiTheme.TEAM_COLORS[team]
	var back: StyleBoxFlat = UiTheme.box(Color(color, 0.16), 4, 4.0)
	back.content_margin_left = 12.0
	back.content_margin_right = 12.0
	back.border_width_bottom = 2
	back.border_color = color
	add_theme_stylebox_override("panel", back)
	mouse_filter = MOUSE_FILTER_IGNORE
	var line: HBoxContainer = HBoxContainer.new()
	add_child(line)
	for text: String in [TeamMode.NAMES[team], str(mode.team_score[team])]:
		var label: Label = Label.new()
		label.text = text
		label.add_theme_font_override("font", UiTheme.TITLE_FONT)
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", color)
		if line.get_child_count() == 0:
			label.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(label)
