class_name ControlItem
extends RefCounted
## Position and look of one touch control. The position is an offset from the nearest
## corner, edge or middle, so a layout keeps its shape on every screen size.

enum Shape { CIRCLE, ROUNDED, SQUARE, HEXAGON }

const SIZE_MIN: float = UiTheme.TOUCH_HEIGHT
const SIZE_MAX: float = 260.0
const OPACITY_MIN: float = 0.1
const SENSITIVITY_MAX: float = 2.5

var enabled: bool = true
## 0, 0.5 or 1 on each axis.
var anchor: Vector2 = Vector2.ONE
var offset: Vector2 = Vector2.ZERO
var size: float = 84.0
var opacity: float = 0.7
var color: Color = Color.WHITE
var shape: Shape = Shape.CIRCLE
## Buttons: how fast a finger that started here turns the view. Joystick: how
## short the way to full speed is.
var sensitivity: float = 1.0


static func make(new_anchor: Vector2, new_offset: Vector2, new_size: float,
		is_enabled: bool = true) -> ControlItem:
	var item: ControlItem = ControlItem.new()
	item.anchor = new_anchor
	item.offset = new_offset
	item.size = new_size
	item.enabled = is_enabled
	return item


## Middle of the control inside an area of this size; always completely visible.
func center(area: Vector2) -> Vector2:
	return clamp_center(anchor * area + offset, area)


func clamp_center(at: Vector2, area: Vector2) -> Vector2:
	var half: Vector2 = Vector2.ONE * size / 2.0
	return at.clamp(half, (area - half).max(half))


func move_to(at: Vector2, area: Vector2) -> void:
	at = clamp_center(at, area)
	anchor = (at / area * 3.0).floor().clamp(Vector2.ZERO, Vector2.ONE * 2.0) / 2.0
	offset = (at - anchor * area).round()


func is_round() -> bool:
	return shape == Shape.CIRCLE or shape == Shape.HEXAGON


func contains(point: Vector2, area: Vector2) -> bool:
	var away: Vector2 = (point - center(area)).abs()
	return away.length() <= size / 2.0 if is_round() else maxf(away.x, away.y) <= size / 2.0


func touches(at: Vector2, other: ControlItem, area: Vector2) -> bool:
	var away: Vector2 = (at - other.center(area)).abs()
	var half: float = size / 2.0
	var other_half: float = other.size / 2.0
	if is_round() and other.is_round():
		return away.length() < half + other_half - 0.5
	if not is_round() and not other.is_round():
		return maxf(away.x, away.y) < half + other_half - 0.5
	var box: float = other_half if is_round() else half
	var radius: float = half if is_round() else other_half
	return (away - Vector2.ONE * box).max(Vector2.ZERO).length() < radius - 0.5


func mirror() -> void:
	anchor.x = 1.0 - anchor.x
	offset.x = -offset.x


func trade_places(other: ControlItem) -> void:
	for value: StringName in [&"anchor", &"offset", &"size"]:
		var mine: Variant = get(value)
		set(value, other.get(value))
		other.set(value, mine)


func to_dict() -> Dictionary:
	return {
		"on": enabled, "anchor": [anchor.x, anchor.y], "offset": [offset.x, offset.y],
		"size": roundf(size), "opacity": snappedf(opacity, 0.01), "color": color.to_html(false),
		"shape": int(shape), "sensitivity": snappedf(sensitivity, 0.01),
	}


## Layouts can come from other people, so every value is checked. Bad ones keep the default.
func read(data: Dictionary) -> void:
	if data.get("on") is bool:
		enabled = data["on"]
	var wanted: Vector2 = _pair(data.get("anchor"), anchor)
	anchor = (wanted.clamp(Vector2.ZERO, Vector2.ONE) * 2.0).round() / 2.0
	offset = _pair(data.get("offset"), offset).clampf(-4000.0, 4000.0)
	size = clampf(_number(data.get("size"), size), SIZE_MIN, SIZE_MAX)
	opacity = clampf(_number(data.get("opacity"), opacity), OPACITY_MIN, 1.0)
	color = Color(Color.from_string(str(data.get("color", "")), color), 1.0)
	shape = clampi(int(_number(data.get("shape"), shape)), 0, Shape.size() - 1) as Shape
	sensitivity = clampf(_number(data.get("sensitivity"), sensitivity), 0.0, SENSITIVITY_MAX)


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else fallback


static func _pair(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array and value.size() == 2:
		return Vector2(_number(value[0], fallback.x), _number(value[1], fallback.y))
	return fallback
