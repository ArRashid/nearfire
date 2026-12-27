class_name ZoneMap
extends Control
## Small map: the ground, buildings, the safe circle, the next one, and this player. North is up.
## The owner sets the values and calls queue_redraw().

## Metres from the middle to the edge of what is shown of a larger map.
const WINDOW: float = 42.0
const TEXT_SIZE: int = 13
## Milliseconds from ring to ring while the circle closes.
const PULSE_TIME: float = 1100.0

## The world goes from -half to +half on both axes.
var half: float = 24.0
## The ground from above, or null.
var picture: Texture2D
## Where, how far it goes, name.
var places: Array[Array] = []
## Building outlines in metres, x and z.
var plans: Array[Rect2] = []
var covers: Array[Rect2] = []
## x, z, radius of the safe circle right now.
var zone: Vector3 = Vector3.ZERO
## The same for the next circle; nothing is drawn for radius 0.
var next_zone: Vector3 = Vector3.ZERO
## x and z of the player.
var me: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var has_zone: bool = false
## The circle is getting smaller: rings run inwards from its edge.
var closing: bool = false
## Where somebody fired a moment ago, and how strongly the mark still shows.
var shots: Dictionary[Vector2, float] = {}
## Places of this player's team, and their colour.
var friends: PackedVector2Array = []
var friend_color: Color = Color.WHITE
## The whole of a large map instead of the part around the player.
var whole: bool = false
## A line over the map, such as the way of a plane, and what flies there; empty without one.
var way: PackedVector2Array = []
var way_at: Vector2 = Vector2.INF
## Objectives: where (x and z), one letter, colour.
var marks: Array[Array] = []


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


## Large maps are shown around the player, up to their edge.
func _shown() -> float:
	return minf(half, WINDOW) if half > WINDOW * 1.2 and not whole else half


func _middle() -> Vector2:
	var room: float = half - _shown()
	return me.clamp(-Vector2.ONE * room, Vector2.ONE * room)


func to_map(world: Vector2) -> Vector2:
	return ((world - _middle()) / _shown() * 0.5 + Vector2(0.5, 0.5)) * size


func _draw() -> void:
	var all: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(all, UiTheme.MAP_GROUND)
	if picture:
		var corner: Vector2 = to_map(-Vector2.ONE * half)
		draw_texture_rect(picture, Rect2(corner, to_map(Vector2.ONE * half) - corner), false)
	for plan: Rect2 in plans:
		draw_rect(Rect2(to_map(plan.position), to_map(plan.end) - to_map(plan.position)),
				UiTheme.MAP_HOUSE)
	for cover: Rect2 in covers:
		draw_rect(Rect2(to_map(cover.position), to_map(cover.end) - to_map(cover.position)),
				UiTheme.MAP_COVER)
	var per_metre: float = size.x * 0.5 / _shown()
	if has_zone:
		_draw_zone(all, per_metre)
	for spot: Vector2 in shots:
		draw_circle(to_map(spot), 4.0, Color(UiTheme.MAP_SHOT, shots[spot]))
	for friend: Vector2 in friends:
		draw_circle(to_map(friend), 4.0, friend_color)
	for mark: Array in marks:
		_draw_mark(to_map(mark[0]).clamp(Vector2.ONE * 9.0, size - Vector2.ONE * 9.0), mark[1], mark[2])
	if way.size() == 2:
		draw_dashed_line(to_map(way[0]), to_map(way[1]), Color.WHITE, 2.0, 6.0)
		if way_at.is_finite():
			_draw_plane(to_map(way_at), way[0].direction_to(way[1]))
	var ahead: Vector2 = Vector2(-sin(yaw), -cos(yaw))
	var side: Vector2 = ahead.orthogonal() * 4.5
	var at: Vector2 = to_map(me) - ahead * 4.0
	draw_colored_polygon([at + ahead * 11.0, at + side, at - side], UiTheme.MAP_ME)
	_draw_name()
	draw_rect(all, UiTheme.MAP_FRAME, false, 2.0)


func _draw_plane(at: Vector2, ahead: Vector2) -> void:
	var side: Vector2 = ahead.orthogonal()
	draw_line(at - ahead * 7.0, at + ahead * 7.0, Color.WHITE, 3.0)
	draw_line(at - side * 8.0, at + side * 8.0, Color.WHITE, 3.0)
	draw_line(at - ahead * 6.0 - side * 3.5, at - ahead * 6.0 + side * 3.5, Color.WHITE, 2.0)


func _draw_mark(at: Vector2, letter: String, color: Color) -> void:
	draw_circle(at, 9.0, Color(0.0, 0.0, 0.0, 0.6))
	draw_arc(at, 8.5, 0.0, TAU, 20, color, 1.5, true)
	draw_string(get_theme_default_font(), at + Vector2(-9.0, 5.0), letter, HORIZONTAL_ALIGNMENT_CENTER, 18.0, 14, color)


func _draw_zone(all: Rect2, per_metre: float) -> void:
	var centre: Vector2 = to_map(Vector2(zone.x, zone.y))
	var radius: float = zone.z * per_metre
	if radius < 0.5:
		draw_rect(all, UiTheme.MAP_STORM)
	else:
		var width: float = size.x * 1.5 # One thick ring covers everything outside.
		draw_arc(centre, radius + width / 2.0, 0.0, TAU, 64, UiTheme.MAP_STORM, width)
	if radius > 1.0:
		draw_arc(centre, radius, 0.0, TAU, 64, UiTheme.MAP_ZONE, 2.0)
		if closing:
			var share: float = fposmod(Time.get_ticks_msec() / PULSE_TIME, 1.0)
			draw_arc(centre, maxf(radius - share * size.x * 0.09, 0.5), 0.0, TAU, 64, Color(UiTheme.MAP_ZONE, 1.0 - share), 2.5)
	var target: Vector2 = to_map(Vector2(next_zone.x, next_zone.y))
	if next_zone.z > 0.0 and me.distance_to(Vector2(next_zone.x, next_zone.y)) > next_zone.z:
		draw_dashed_line(to_map(me), target, Color.WHITE, 1.5, 5.0) # The way to safety.
	if next_zone.z > 0.0:
		draw_arc(to_map(Vector2(next_zone.x, next_zone.y)), next_zone.z * per_metre, 0.0, TAU, 64,
				Color.WHITE, 1.5)


## Where the player is, along the lower edge.
func _draw_name() -> void:
	for place: Array in places:
		if me.distance_to(place[0]) < place[1]:
			var font: Font = get_theme_default_font()
			var at: Vector2 = Vector2(0.0, size.y - 6.0)
			draw_string_outline(font, at, place[2], HORIZONTAL_ALIGNMENT_CENTER, size.x, TEXT_SIZE, 4, Color.BLACK)
			draw_string(font, at, place[2], HORIZONTAL_ALIGNMENT_CENTER, size.x, TEXT_SIZE)
			return
