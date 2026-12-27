class_name MapCard
extends Button
## A large button with a title and a line about it, over a picture if there is one: a map to
## choose, the map that is chosen, or a game mode. An amber frame marks the chosen one.

const EDGE: int = 16
const TITLE_SIZE: int = 34

var _picture: TextureRect = TextureRect.new()
var _shade: TextureRect = LoadingScreen.shade(Vector2(0.0, 1.0), Vector2(0.0, 0.25), 0.95)
var _title: Label = Label.new()
var _line: Label = Label.new()
var _tag: PanelContainer = PanelContainer.new()
var _tag_text: Label = Label.new()
var _chosen: bool = false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_PASS # A list below it can still be moved with the finger.
	clip_contents = true
	custom_minimum_size.y = UiTheme.TOUCH_HEIGHT
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_title.add_theme_font_override("font", UiTheme.TITLE_FONT)
	_title.add_theme_font_size_override("font_size", TITLE_SIZE)
	_line.add_theme_font_size_override("font_size", 20)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_title)
	column.add_child(_line)
	for part: Control in [_picture, _shade, column]:
		add_child(part)
		part.mouse_filter = MOUSE_FILTER_IGNORE
		part.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, EDGE)
	var frame: Control = Control.new() # Drawn last, so that it lies over the picture.
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.draw.connect(_draw_frame.bind(frame))
	draw.connect(frame.queue_redraw)
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_tag.mouse_filter = MOUSE_FILTER_IGNORE
	_tag_text.add_theme_font_override("font", UiTheme.BODY_FONT)
	_tag_text.add_theme_font_size_override("font_size", 20)
	_tag.add_child(_tag_text)
	add_child(_tag)
	_tag.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_tag.grow_horizontal = GROW_DIRECTION_BEGIN
	_tag.hide()


func show_map(id: StringName) -> void:
	fill(GameMaps.title(id), GameMaps.description(id), GameMaps.preview(id))


func fill(title: String, line: String, picture: Texture2D = null) -> void:
	_title.text = title
	_line.text = line
	_picture.texture = picture
	_shade.visible = picture != null
	var column: VBoxContainer = _title.get_parent()
	column.alignment = BoxContainer.ALIGNMENT_END if picture else BoxContainer.ALIGNMENT_CENTER


## A word in the corner; bright for the chosen one.
func mark(text: String, chosen: bool) -> void:
	_chosen = chosen
	_tag.visible = not text.is_empty()
	_tag_text.text = text
	_tag_text.add_theme_color_override("font_color", UiTheme.INK if chosen else UiTheme.TEXT)
	var back: StyleBoxFlat = UiTheme.box(UiTheme.ACCENT if chosen else UiTheme.PANEL, 0, 5.0)
	back.content_margin_left = 14.0
	back.content_margin_right = 14.0
	_tag.add_theme_stylebox_override("panel", back)
	queue_redraw()


func is_chosen() -> bool:
	return _chosen


func title() -> String:
	return _title.text


func _draw_frame(frame: Control) -> void:
	var inside: Rect2 = Rect2(Vector2.ZERO, size)
	if button_pressed or get_draw_mode() == DRAW_PRESSED:
		frame.draw_rect(inside, Color(UiTheme.NIGHT, 0.45))
	var color: Color = UiTheme.HUD_LINE
	var width: float = 2.0
	if _chosen or has_focus(true):
		color = UiTheme.ACCENT if _chosen else UiTheme.TEXT
		width = 5.0
	frame.draw_rect(inside.grow(-width / 2.0), color, false, width)
