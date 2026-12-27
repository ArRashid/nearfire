class_name UiTheme
## One theme for every screen: plain signs on dark glass, amber for what matters.

const TITLE_FONT: Font = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const BODY_FONT: Font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const TEXT_FONT: Font = preload("res://assets/fonts/Barlow-Medium.ttf")
## The colours of Nearfire. The app icon and logo use the same: tools/build_brand.py.
const NIGHT: Color = Color("0e110d")
const ACCENT: Color = Color("ffc53d")
const INK: Color = Color("14170f")
const TEXT: Color = Color("f2f0e8")
const MUTED: Color = Color("b3b5a8")
const BUTTON: Color = Color(0.95, 0.94, 0.91, 0.13)
const DANGER: Color = Color("ff8478")
const PANEL: Color = Color(0.045, 0.055, 0.042, 0.86)
const ROW: Color = Color(1.0, 1.0, 1.0, 0.07)
const HUD_BACK: Color = Color(0.04, 0.05, 0.038, 0.58)
const HUD_LINE: Color = Color(1.0, 1.0, 1.0, 0.18)
## Headshots, own marks and news.
const HEAD: Color = Color("ffc53d")
## Marks of own hits: somebody is out, and a shot that did little or nothing.
const HIT_OUT: Color = Color("ff3020")
const HIT_WEAK: Color = Color("cfd6de")
const HIT_EDGE: Color = Color(0.0, 0.0, 0.0, 0.8)
const RETICLE: Color = Color(0.02, 0.02, 0.02, 0.92)
const RETICLE_LIT: Color = Color("ff2a1c")
const MAP_GROUND: Color = Color(0.10, 0.13, 0.17, 0.72)
const MAP_HOUSE: Color = Color(0.75, 0.78, 0.82, 0.55)
const MAP_COVER: Color = Color(0.62, 0.66, 0.72, 0.38)
const MAP_STORM: Color = Color(0.52, 0.56, 0.62, 0.5)
## Teams, and something that belongs to neither.
const TEAM_COLORS: Array[Color] = [Color("7db8ff"), Color("ff9d5c")]
const NEUTRAL: Color = Color("d9dbd2")
const MAP_ZONE: Color = Color(0.86, 0.9, 0.95)
const MAP_ME: Color = Color("ffc53d")
const MAP_SHOT: Color = Color("ff5a4f")
const MAP_FRAME: Color = Color(1.0, 1.0, 1.0, 0.35)
## Large enough for a thumb on a phone screen.
const TOUCH_HEIGHT: float = 64.0

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


## A name in a list. Colours of players are strong and need some white, those of teams do not.
static func name_color(info: PlayerInfo, mode: GameMode) -> Color:
	return mode.color_of(info) if mode and mode.teams > 0 else info.look.tag_color().lightened(0.35)


static func is_upright(node: Node) -> bool:
	var screen: Vector2 = node.get_viewport().get_visible_rect().size
	return screen.y > screen.x


static func box(color: Color, radius: int = 6, margin: float = 14.0) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


static func _build() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = BODY_FONT
	theme.default_font_size = 27
	theme.set_color("font_color", "Label", TEXT)
	theme.set_font("font", "Label", TEXT_FONT)
	theme.set_font("font", "LineEdit", TEXT_FONT)
	theme.set_font_size("font_size", "Label", 24)
	theme.set_font_size("font_size", "LineEdit", 24)
	_add_button(theme, "Button", BUTTON, TEXT)
	theme.set_type_variation("PrimaryButton", "Button")
	_add_button(theme, "PrimaryButton", ACCENT, INK)
	theme.set_type_variation("TitleLabel", "Label")
	theme.set_font("font", "TitleLabel", TITLE_FONT)
	theme.set_font_size("font_size", "TitleLabel", 50)
	theme.set_type_variation("MutedLabel", "Label")
	theme.set_color("font_color", "MutedLabel", MUTED)
	theme.set_font_size("font_size", "MutedLabel", 20)
	theme.set_stylebox("panel", "PanelContainer", box(PANEL, 10, 28.0))
	theme.set_type_variation("RowPanel", "PanelContainer")
	theme.set_stylebox("panel", "RowPanel", box(ROW, 6, 12.0))
	theme.set_stylebox("normal", "LineEdit", box(Color(0.0, 0.0, 0.0, 0.45)))
	var focus: StyleBoxFlat = box(Color(0.0, 0.0, 0.0, 0.0))
	focus.set_border_width_all(2)
	focus.border_color = ACCENT
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	theme.set_stylebox("slider", "HSlider", box(Color(1.0, 1.0, 1.0, 0.18), 4, 5.0))
	theme.set_stylebox("grabber_area", "HSlider", box(ACCENT, 4, 5.0))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, 4, 5.0))
	theme.set_constant("separation", "VBoxContainer", 14)
	theme.set_constant("separation", "HBoxContainer", 14)
	return theme


static func _add_button(theme: Theme, type: String, tint: Color, ink: Color) -> void:
	var tints: Dictionary[String, Color] = {
		"normal": tint, "hover": Color(tint.lightened(0.12), minf(tint.a * 1.5, 1.0)),
		"pressed": Color(tint.darkened(0.2), minf(tint.a * 2.2, 1.0)), "disabled": Color(tint, tint.a * 0.4),
	}
	for state: String in tints:
		var style: StyleBoxFlat = box(tints[state], 5, 12.0)
		style.content_margin_left = 22.0
		style.content_margin_right = 22.0
		theme.set_stylebox(state, type, style)
	var focus: StyleBoxFlat = box(Color.TRANSPARENT)
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.border_color = TEXT
	theme.set_stylebox("focus", type, focus)
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
			"font_hover_pressed_color"]:
		theme.set_color(color, type, ink)
	theme.set_color("font_disabled_color", type, Color(ink, 0.55))
