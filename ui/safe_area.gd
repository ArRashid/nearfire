class_name SafeArea
extends MarginContainer
## Keeps controls clear of camera cut-outs and rounded corners.

const EDGE: int = 24


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_update)
	_update()


func _update() -> void:
	var insets: Vector4 = insets_of(get_viewport())
	var sides: Array[String] = ["margin_left", "margin_top", "margin_right", "margin_bottom"]
	for i: int in sides.size():
		add_theme_constant_override(sides[i], EDGE + int(insets[i]))


## Left, top, right and bottom that cut-outs cover, in units of the interface.
static func insets_of(viewport: Viewport) -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var window: Vector2 = Vector2(DisplayServer.window_get_size())
	var safe: Rect2 = Rect2(DisplayServer.get_display_safe_area())
	var ratio: float = viewport.get_visible_rect().size.x / maxf(window.x, 1.0)
	return (Vector4(safe.position.x, safe.position.y, window.x - safe.end.x, window.y - safe.end.y) * ratio).max(Vector4.ZERO)
