class_name TouchButton
extends Control
## Draws one touch button. TouchControls decides when it is pressed.

const PRESS_TIME: float = 0.07
const INK: Color = Color(0.03, 0.05, 0.09)
const PLATE: Color = Color(0.05, 0.055, 0.05)
## Part of the button that the icon covers.
const ICON_SHARE: float = 0.62

var id: StringName
var item: ControlItem

var _pressed: bool = false
var _active: bool = false
var _badge: String = ""
var _tween: Tween


func setup(new_id: StringName, new_item: ControlItem, area: Vector2) -> void:
	id = new_id
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	show_item(new_item, area)


func show_item(new_item: ControlItem, area: Vector2) -> void:
	item = new_item
	size = Vector2.ONE * item.size
	pivot_offset = size / 2.0
	position = item.center(area) - size / 2.0
	modulate.a = item.opacity
	queue_redraw()


func set_pressed(yes: bool) -> void:
	if yes == _pressed:
		return
	_pressed = yes
	queue_redraw()
	if _tween:
		_tween.kill()
	# Straight to small, soft on the way back: the press must feel immediate.
	if yes:
		scale = Vector2.ONE * 0.9
		modulate.a = minf(item.opacity + 0.3, 1.0)
	else:
		_tween = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(self, "scale", Vector2.ONE, PRESS_TIME * 3.0)
		_tween.tween_property(self, "modulate:a", item.opacity, PRESS_TIME * 2.0)


## Lit while the player is crouched, aiming and so on.
func set_active(yes: bool) -> void:
	if yes != _active:
		_active = yes
		queue_redraw()


func set_badge(text: String) -> void:
	if text != _badge:
		_badge = text
		queue_redraw()


func _draw() -> void:
	var middle: Vector2 = size / 2.0
	var line: float = maxf(size.x * 0.025, 2.0)
	var fill: Color = Color(item.color, 0.55) if _pressed or _active \
			else Color(PLATE.lerp(item.color, 0.06), 0.72)
	var outline: PackedVector2Array = _outline(size.x / 2.0 - line)
	draw_colored_polygon(outline, fill)
	outline.append(outline[0])
	draw_polyline(outline, Color(item.color, 0.4 if item.shape == ControlItem.Shape.CIRCLE else 0.9), line * 0.7, true)
	if item.shape == ControlItem.Shape.CIRCLE: # Four bright pieces, like the ring of the joystick.
		for i: int in 4:
			draw_arc(middle, size.x / 2.0 - line, TAU * i / 4.0 - 0.45, TAU * i / 4.0 + 0.45, 12,
					Color(item.color, 0.95), line * 1.3, true)
	var icon: Texture2D = ControlCatalog.ICONS[id]
	var picture: Vector2 = Vector2.ONE * size.x * ICON_SHARE
	var lift: Vector2 = Vector2(0.0, size.y * 0.06) if _badge else Vector2.ZERO # Room for the text.
	draw_texture_rect(icon, Rect2(middle - picture / 2.0 - lift, picture), false,
			INK if (_pressed or _active) and item.color.get_luminance() > 0.6 else item.color)
	if _badge:
		var font: Font = ThemeDB.fallback_font
		var text_size: int = int(size.x * 0.24)
		var wide: float = font.get_string_size(_badge, HORIZONTAL_ALIGNMENT_LEFT, -1.0, text_size).x
		text_size = int(text_size * minf(1.0, size.x * 0.8 / wide))
		var at: Vector2 = Vector2(0.0, size.y * 0.93)
		draw_string_outline(font, at, _badge, HORIZONTAL_ALIGNMENT_CENTER, size.x, text_size, 8, INK)
		draw_string(font, at, _badge, HORIZONTAL_ALIGNMENT_CENTER, size.x, text_size, Color.WHITE)


func _outline(radius: float) -> PackedVector2Array:
	var points: PackedVector2Array = []
	match item.shape:
		ControlItem.Shape.CIRCLE, ControlItem.Shape.HEXAGON:
			var corners: int = 48 if item.shape == ControlItem.Shape.CIRCLE else 6
			for i: int in corners:
				points.append(size / 2.0 + Vector2.from_angle(TAU * i / corners) * radius)
		_:
			var rounding: float = radius * (0.45 if item.shape == ControlItem.Shape.ROUNDED else 0.1)
			for corner: int in 4:
				var out: Vector2 = Vector2.from_angle(TAU * corner / 4.0 + PI / 4.0).sign()
				for i: int in 9:
					points.append(size / 2.0 + out * (radius - rounding)
							+ Vector2.from_angle(TAU * (corner + i / 8.0) / 4.0) * rounding)
	return points
