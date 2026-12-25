class_name HitMarks
extends Control
## Tells the player what the own bullets did and where others shoot from:
## a cross in the middle, the damage beside the wound, and wedges that point to attackers.

## Seconds the cross shows, and how long when somebody is out.
const CROSS_TIME: float = 0.32
const OUT_TIME: float = 0.75
## Hits on the same person this soon after each other are added up.
const NUMBER_TIME: float = 1.1
const HURT_TIME: float = 1.6
const POP_TIME: float = 0.12
## From the wound to the number, so that it does not hide the wound.
const NUMBER_AWAY: Vector2 = Vector2(58.0, -34.0)
## Radius of the wedges, compared to the shorter side of the screen.
const HURT_RADIUS: float = 0.27
const MAX_NUMBERS: int = 6


class Number:
	var at: Vector3
	var damage: int = 0
	var text: String
	var color: Color
	var size: int
	var age: float = 0.0


class Hurt:
	var from: Vector3
	var strength: float
	var left: float = HURT_TIME


var arena: Arena

## By id of whoever was hit.
var _numbers: Dictionary[int, Number] = {}
var _hurts: Array[Hurt] = []
var _cross_age: float = INF
var _cross_time: float = CROSS_TIME
var _cross_color: Color
var _cross_length: float
var _cross_width: float
var _out: bool = false
var _font: Font


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_font = get_theme_font("font", "Label")


## Zone is -1 when it was no bullet.
func hit(victim: int, at: Vector3, damage: int, zone: int, out: bool) -> void:
	var head: bool = zone == HitZone.HEAD
	var color: Color = UiTheme.HIT_OUT if out else (UiTheme.HEAD if head else Color.WHITE)
	_show_cross(color, clampf(11.0 + damage * 0.14, 12.0, 21.0) + (5.0 if head or out else 0.0),
			6.5 if head or out else 4.5, out)
	var number: Number = _numbers.get(victim)
	if number == null:
		if _numbers.size() >= MAX_NUMBERS:
			_numbers.erase(_numbers.keys()[0])
		number = Number.new()
		_numbers[victim] = number
	number.at = at
	number.damage += damage
	number.color = color
	number.size = 42 if head or out else 34
	number.text = HitZone.TITLES[zone] if zone >= 0 else ""
	if number.damage > damage:
		number.text += " +%d" % damage
	number.age = 0.0
	if out: # The next life starts a new sum.
		_numbers.erase(victim)
		_numbers[-1000 - victim] = number


## A hit on somebody who cannot be harmed right now.
func blocked(victim: int, at: Vector3) -> void:
	_show_cross(UiTheme.HIT_WEAK, 9.0, 4.0, false)
	var number: Number = Number.new()
	number.at = at
	number.text = "Protected"
	number.color = UiTheme.HIT_WEAK
	_numbers[victim] = number


## Somebody hurt this player from there. Strength is the health lost.
func hurt(from: Vector3, lost: int) -> void:
	var mark: Hurt = null
	for other: Hurt in _hurts:
		if other.from.distance_to(from) < 3.0:
			mark = other
	if mark == null:
		mark = Hurt.new()
		_hurts.append(mark)
	mark.from = from
	mark.strength = clampf(lost / 40.0, 0.35, 1.0)
	mark.left = HURT_TIME


func clear_hurts() -> void:
	_hurts.clear()


func _show_cross(color: Color, length: float, width: float, out: bool) -> void:
	if _out and _cross_age < 0.35 and not out:
		return # The last pellets must not hide that somebody is out.
	_out = out
	_cross_age = 0.0
	_cross_time = OUT_TIME if out else CROSS_TIME
	_cross_color = color
	_cross_length = length
	_cross_width = width


func _process(delta: float) -> void:
	var busy: bool = _cross_age < _cross_time or not _numbers.is_empty() or not _hurts.is_empty()
	_cross_age += delta
	for id: int in _numbers.keys():
		_numbers[id].age += delta
		if _numbers[id].age > NUMBER_TIME:
			_numbers.erase(id)
	for i: int in range(_hurts.size() - 1, -1, -1):
		_hurts[i].left -= delta
		if _hurts[i].left <= 0.0:
			_hurts.remove_at(i)
	if busy:
		queue_redraw()


func _draw() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if arena == null or arena.controller == null or camera == null:
		return
	for mark: Hurt in _hurts:
		_draw_hurt(mark, arena.controller.fighter)
	if _cross_age < _cross_time:
		_draw_cross()
	for number: Number in _numbers.values():
		if not camera.is_position_behind(number.at):
			_draw_number(number, camera.unproject_position(number.at))


## Every stroke has a dark edge, so that it is seen on sky and on snow alike.
func _draw_cross() -> void:
	var pop: float = 1.0 + 0.45 * (1.0 - minf(_cross_age / POP_TIME, 1.0))
	var fade: float = 1.0 - smoothstep(0.6, 1.0, _cross_age / _cross_time)
	var gap: float = (16.0 if _out else 13.0) * pop # Room to see who was hit.
	for dark: bool in [true, false]:
		var color: Color = UiTheme.HIT_EDGE if dark else _cross_color
		color.a *= fade
		var more: float = 2.0 if dark else 0.0
		for way: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			way = way.normalized()
			draw_line(size / 2.0 + way * (gap - more), size / 2.0 + way * (gap + _cross_length * pop + more),
					color, _cross_width + more * 2.0, true)


func _draw_number(number: Number, at: Vector2) -> void:
	var fade: float = 1.0 - smoothstep(0.7, 1.0, number.age / NUMBER_TIME)
	var pop: float = 1.0 + 0.3 * (1.0 - minf(number.age / POP_TIME, 1.0))
	at += NUMBER_AWAY
	# Clear of the cross, and inside the screen or the lens.
	at = at.clamp(size / 2.0 + Vector2(-size.x * 0.4, -size.y * 0.32), size / 2.0 + Vector2(size.x * 0.4, size.y * 0.3))
	var off: Vector2 = at - size / 2.0
	if absf(off.x) < 50.0 and absf(off.y) < 50.0:
		at.x = size.x / 2.0 + 50.0
	if number.damage > 0:
		var big: int = roundi(number.size * pop)
		_draw_text(at, str(number.damage), big, Color(number.color, fade))
		at.y += 23.0
	_draw_text(at, number.text, 20, Color(number.color, fade))


func _draw_text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 9,
			Color(UiTheme.HIT_EDGE, UiTheme.HIT_EDGE.a * color.a))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


## A curved wedge, thick in the middle, on the side the shot came from.
func _draw_hurt(mark: Hurt, me: Fighter) -> void:
	var away: Vector3 = mark.from - me.position
	var middle: float = -angle_difference(me.yaw, atan2(-away.x, -away.z)) - PI / 2.0
	var radius: float = minf(size.x, size.y) * HURT_RADIUS
	var fade: float = minf(mark.left / 0.5, 1.0)
	var fresh: float = maxf(mark.left - HURT_TIME + 0.2, 0.0) * 5.0
	for dark: bool in [true, false]:
		var half: float = 0.24 + 0.2 * mark.strength + (0.02 if dark else 0.0)
		var thick: float = (11.0 + 13.0 * mark.strength) * (1.0 + 0.4 * fresh) + (2.5 if dark else 0.0)
		var outer: PackedVector2Array = []
		var inner: PackedVector2Array = []
		for i: int in 17:
			var share: float = i / 8.0 - 1.0
			var way: Vector2 = Vector2.from_angle(middle + share * half)
			var wide: float = thick * (1.0 - share * share) + 1.0
			outer.append(size / 2.0 + way * (radius + wide))
			inner.append(size / 2.0 + way * (radius - (2.0 if dark else 0.0)))
		inner.reverse()
		outer.append_array(inner)
		draw_colored_polygon(outer, Color(UiTheme.HIT_EDGE, 0.55 * fade) if dark else Color(UiTheme.HIT_OUT, 0.92 * fade))
