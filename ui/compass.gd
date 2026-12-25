class_name Compass
extends Control
## A strip of directions that slides with the view. North is up on the small map.

const NAMES: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
## Degrees that fit into the strip.
const SPAN: float = 130.0

var _heading: float = -1.0


func show_yaw(yaw: float) -> void:
	var heading: float = wrapf(rad_to_deg(-yaw), 0.0, 360.0)
	if absf(heading - _heading) > 0.15:
		_heading = heading
		queue_redraw()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var middle: float = size.x / 2.0
	for step: int in 24:
		var away: float = wrapf(step * 15.0 - _heading, -180.0, 180.0)
		if absf(away) > SPAN / 2.0:
			continue
		var x: float = middle + away / SPAN * size.x
		var shade: Color = Color(1.0, 1.0, 1.0, 1.0 - absf(away) / SPAN * 1.7)
		if step % 3:
			draw_line(Vector2(x, 7.0), Vector2(x, 13.0), shade, 1.5)
			continue
		var text: String = NAMES[step / 3]
		var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15).x
		var at: Vector2 = Vector2(x - wide / 2.0, 16.0)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, 5, Color(0.0, 0.0, 0.0, 0.6 * shade.a))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15,
				Color(UiTheme.HEAD, shade.a) if step == 0 else shade)
	draw_colored_polygon([Vector2(middle - 5.0, 20.0), Vector2(middle + 5.0, 20.0), Vector2(middle, 25.0)], UiTheme.HEAD)
