class_name StatusPanel
extends Control
## The clock with one number on each side, and one line of news below. A tap opens the
## score list.

const SIZE: Vector2 = Vector2(300.0, 50.0)
const HURRY: float = 30.0

## [number, title, number, title], see GameMode.status.
var _values: Array[String] = ["", "", "", ""]
var _clock: String = ""
var _hurry: bool = false
var _news: String = ""


func show_status(values: Array[String], seconds: float, news: String) -> void:
	var whole: int = ceili(seconds)
	var clock: String = "%d:%02d" % [whole / 60, whole % 60]
	if values == _values and clock == _clock and news == _news:
		return
	_values = values
	_clock = clock
	_hurry = seconds < HURRY
	_news = news
	queue_redraw()


func _draw() -> void:
	draw_style_box(UiTheme.box(UiTheme.HUD_BACK, 8), Rect2(Vector2.ZERO, SIZE))
	draw_rect(Rect2(98.0, 8.0, 1.5, 34.0), UiTheme.HUD_LINE)
	draw_rect(Rect2(200.0, 8.0, 1.5, 34.0), UiTheme.HUD_LINE)
	_write(_clock, 100.0, 34.0, 26, UiTheme.DANGER if _hurry else UiTheme.TEXT)
	for side: int in 2:
		_write(_values[side * 2], side * 200.0, 26.0, 24, UiTheme.TEXT)
		_write(_values[side * 2 + 1], side * 200.0, 43.0, 13, UiTheme.MUTED)
	if _news:
		var wide: float = ThemeDB.fallback_font.get_string_size(_news, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
		draw_style_box(UiTheme.box(UiTheme.HUD_BACK, 6), Rect2(SIZE.x / 2.0 - wide / 2.0 - 12.0, 55.0, wide + 24.0, 25.0))
		draw_string(ThemeDB.fallback_font, Vector2(SIZE.x / 2.0 - wide / 2.0, 73.0), _news,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, UiTheme.HEAD)


## In the middle of a third of the panel; long names are cut.
func _write(text: String, x: float, y: float, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x + 4.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, 92.0, font_size, color)
