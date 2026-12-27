class_name KillFeed
extends VBoxContainer
## Who eliminated whom with what, newest at the bottom. Rows about this player stand out.

const TIME: float = 5.0
const ROWS: int = 4
const GRENADE: Texture2D = preload("res://assets/touch/icon_grenade.png")
const HEADSHOT: Texture2D = preload("res://assets/touch/icon_target.png")

## Decides the colours of the names.
var mode: GameMode


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_theme_constant_override("separation", 4)


func add(killer: PlayerInfo, victim: PlayerInfo, weapon: int, on_head: bool, mine: bool) -> void:
	if victim == null:
		return
	var row: PanelContainer = PanelContainer.new()
	row.size_flags_horizontal = SIZE_SHRINK_END
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var back: StyleBoxFlat = UiTheme.box(UiTheme.HUD_BACK, 5, 3.0)
	back.content_margin_left = 10.0
	back.content_margin_right = 10.0
	if mine:
		back.set_border_width_all(1)
		back.border_color = UiTheme.HEAD
	row.add_theme_stylebox_override("panel", back)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	row.add_child(line)
	if killer:
		_add_name(line, killer)
		if weapon < Vitals.GUNS.size():
			_add_picture(line, Vitals.GUNS[weapon], Vector2(54.0, 20.0))
		elif weapon == Weapon.Id.GRENADE:
			_add_picture(line, GRENADE, Vector2(20.0, 20.0))
		else:
			_add_text(line, Weapon.of(weapon).title, UiTheme.MUTED)
		if on_head:
			_add_picture(line, HEADSHOT, Vector2(18.0, 18.0), UiTheme.HEAD)
	_add_name(line, victim)
	if killer == null:
		_add_text(line, "is out", UiTheme.MUTED)
	add_child(row)
	if get_child_count() > ROWS:
		get_child(0).free()
	var fade: Tween = row.create_tween()
	fade.tween_property(row, "modulate:a", 0.0, 0.4).set_delay(TIME)
	fade.tween_callback(row.queue_free)


func _add_name(line: Node, info: PlayerInfo) -> void:
	_add_text(line, info.name, UiTheme.name_color(info, mode))


func _add_text(line: Node, text: String, color: Color) -> void:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", color)
	line.add_child(label)


func _add_picture(line: Node, picture: Texture2D, wanted: Vector2, tint: Color = Color.WHITE) -> void:
	var rect: TextureRect = TextureRect.new()
	rect.texture = picture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = wanted
	rect.modulate = tint
	line.add_child(rect)
