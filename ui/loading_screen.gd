class_name LoadingScreen
extends CanvasLayer
## Covers the game while a match loads: a picture of the map, its name, a tip and how far it is.
## Flow opens and closes it.

const ART: String = "res://assets/brand/key_art.jpg"
const SPLASH: String = "res://assets/brand/splash.png"
const LOGO: Texture2D = preload("res://assets/brand/logo.png")
const FADE: float = 0.35
const INTRO_FADE: float = 0.6
## The bar follows the true progress this fast, so that it glides.
const BAR_SPEED: float = 9.0
const TIPS: Array[String] = [
	"Hits to the head do the most damage.",
	"Crouch or lie down to be a smaller target.",
	"Aim with a scope for far targets. Hold your breath with the sniper rifle.",
	"Move and resize every button under Settings > Controls.",
	"Friends join fastest by scanning your QR code.",
	"No Wi-Fi? One phone can open a hotspot for everybody.",
	"In Battle Royale, watch the map: the storm hurts all who stay outside the circle.",
	"Reload behind cover, not in the open.",
	"The red mark around the crosshair shows where a shot came from.",
	"A fight is loud. Others will hear where you are.",
]

var _back: ColorRect = ColorRect.new()
var _art: TextureRect = TextureRect.new()
var _match_info: SafeArea = SafeArea.new()
var _map: Label
var _mode: Label
var _about: Label
var _tip: Label
var _step: Label
var _percent: Label
var _bar: ProgressBar = ProgressBar.new()
var _goal: float = 0.0
var _fade: Tween


func _ready() -> void:
	layer = 50
	hide()
	var all: Control = Control.new()
	all.theme = UiTheme.get_theme()
	all.mouse_filter = Control.MOUSE_FILTER_STOP # Nothing below can be pressed meanwhile.
	add_child(all)
	all.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back.color = UiTheme.NIGHT
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	for part: Control in [_back, _art, shade(Vector2.ZERO, Vector2(0.55, 0.0), 0.7), shade(Vector2(0.0, 1.0), Vector2(0.0, 0.5), 0.85)]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		all.add_child(part)
		part.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	all.add_child(_match_info)
	_build_info()


func _process(delta: float) -> void:
	_bar.value = lerpf(_bar.value, _goal, 1.0 - exp(-BAR_SPEED * minf(delta, 0.1)))
	_percent.text = "%d %%" % roundi(_bar.value * 100.0)


## Shows the start picture of the app once more and lets it fade into the menu.
func intro() -> void:
	_show(load(SPLASH), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, false)
	# The first pictures of the menu are slow; the fade begins after them.
	for i: int in 4:
		await get_tree().process_frame
	close(INTRO_FADE)


func open(mode: GameMode, map: StringName) -> void:
	var picture: Texture2D = GameMaps.preview(map)
	_show(picture if picture else load(ART) as Texture2D, TextureRect.STRETCH_KEEP_ASPECT_COVERED, true)
	_map.text = GameMaps.title(map).to_upper()
	_mode.text = mode.title.to_upper()
	_about.text = GameMaps.description(map)
	_tip.text = TIPS.pick_random()
	_bar.value = 0.0
	advance(0.0, "Loading the map")


## Progress is from 0 to 1.
func advance(progress: float, step: String) -> void:
	_goal = progress
	_step.text = step


func close(time: float = FADE) -> void:
	if not visible or _fade:
		return
	var all: Control = _back.get_parent()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade = create_tween()
	_fade.tween_property(all, "modulate:a", 0.0, time)
	_fade.tween_callback(_put_away)


func _show(picture: Texture2D, stretch: TextureRect.StretchMode, with_info: bool) -> void:
	if _fade:
		_fade.kill()
		_fade = null
	var all: Control = _back.get_parent()
	all.modulate.a = 1.0
	all.mouse_filter = Control.MOUSE_FILTER_STOP
	_art.texture = picture
	_art.stretch_mode = stretch
	for part: Node in all.get_children():
		if part != _back and part != _art:
			(part as Control).visible = with_info
	get_viewport().gui_release_focus()
	show()


func _put_away() -> void:
	_fade = null
	_art.texture = null # Memory for the match.
	hide()


func _build_info() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	_match_info.add_child(column)
	var logo: TextureRect = TextureRect.new()
	logo.texture = LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.custom_minimum_size = Vector2(290.0, 42.0)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(logo)
	var gap: Control = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)
	_mode = _add_label(column, 26, UiTheme.ACCENT, UiTheme.TITLE_FONT)
	_map = _add_label(column, 84, UiTheme.TEXT, UiTheme.TITLE_FONT)
	_map.add_theme_constant_override("line_spacing", -10)
	_about = _add_label(column, 24, UiTheme.TEXT)
	var space: Control = Control.new()
	space.custom_minimum_size.y = 34.0
	column.add_child(space)
	_tip = _add_label(column, 22, UiTheme.TEXT)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	_step = _add_label(row, 20, UiTheme.MUTED)
	_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_percent = _add_label(row, 20, UiTheme.TEXT)
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 6.0
	_bar.add_theme_stylebox_override("background", UiTheme.box(UiTheme.HUD_LINE, 3, 0.0))
	_bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.ACCENT, 3, 0.0))
	column.add_child(_bar)


func _add_label(parent: Node, font_size: int, color: Color, font: Font = null) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if font:
		label.add_theme_font_override("font", font)
	parent.add_child(label)
	return label


## Darkens the picture from one side, so that the text is easy to read.
static func shade(from: Vector2, to: Vector2, strength: float) -> TextureRect:
	var tones: Gradient = Gradient.new()
	tones.set_color(0, Color(UiTheme.NIGHT, strength))
	tones.set_color(1, Color(UiTheme.NIGHT, 0.0))
	var picture: GradientTexture2D = GradientTexture2D.new()
	picture.gradient = tones
	picture.fill_from = from
	picture.fill_to = to
	var view: TextureRect = TextureRect.new()
	view.texture = picture
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	return view
