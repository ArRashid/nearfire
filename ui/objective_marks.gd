class_name ObjectiveMarks
extends Control
## Signs that float over the objectives of a match, with letter and distance. One that is out of
## view waits at the edge of the screen.

const RADIUS: float = 17.0
const FONT_SIZE: int = 20
const SMALL_SIZE: int = 14
## Pixels from the edges of the screen: sides, top, bottom.
const EDGE: Vector3 = Vector3(70.0, 146.0, 110.0)

class Mark:
	var at: Vector3
	var letter: String
	var color: Color
	## 0 to 1: a ring that fills, for example while a point changes hands.
	var progress: float = 0.0
	var progress_color: Color

	func _init(place: Vector3, sign_text: String, tint: Color, share: float = 0.0, share_color: Color = Color.WHITE) -> void:
		at = place
		letter = sign_text
		color = tint
		progress = share
		progress_color = share_color


## The mode replaces these whenever something changes.
var marks: Array[Mark] = []


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if visible and not marks.is_empty():
		queue_redraw()


func clear() -> void:
	marks.clear()
	queue_redraw()


func _draw() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for mark: Mark in marks:
		_draw_mark(mark, place_of(mark.at, camera), camera.global_position.distance_to(mark.at))


## On the screen, kept inside the edges.
func place_of(at: Vector3, camera: Camera3D) -> Vector2:
	var low: Vector2 = Vector2(EDGE.x, EDGE.y)
	var high: Vector2 = Vector2(size.x - EDGE.x, size.y - EDGE.z)
	var seen: Vector3 = camera.global_transform.affine_inverse() * at
	if seen.z < -0.1:
		return camera.unproject_position(at).clamp(low, high)
	return Vector2(low.x if seen.x < 0.0 else high.x, size.y * 0.3) # Behind: turn this way. Above the buttons.


func _draw_mark(mark: Mark, middle: Vector2, away: float) -> void:
	var font: Font = get_theme_default_font()
	draw_circle(middle, RADIUS, Color(0.0, 0.0, 0.0, 0.5), true, -1.0, true)
	draw_arc(middle, RADIUS, 0.0, TAU, 40, Color(mark.color, 0.9), 2.0, true)
	if mark.progress > 0.0:
		draw_arc(middle, RADIUS + 3.5, -PI / 2.0, -PI / 2.0 + TAU * minf(mark.progress, 1.0), 40, mark.progress_color, 4.0, true)
	draw_string(font, middle + Vector2(-RADIUS, 7.0), mark.letter, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, FONT_SIZE, mark.color)
	var text: String = "%d m" % roundi(away)
	draw_string_outline(font, middle + Vector2(-30.0, RADIUS + 18.0), text, HORIZONTAL_ALIGNMENT_CENTER, 60.0, SMALL_SIZE, 4, Color(0.0, 0.0, 0.0, 0.7))
	draw_string(font, middle + Vector2(-30.0, RADIUS + 18.0), text, HORIZONTAL_ALIGNMENT_CENTER, 60.0, SMALL_SIZE, UiTheme.TEXT)
