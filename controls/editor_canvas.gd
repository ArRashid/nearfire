class_name EditorCanvas
extends Control
## Drag, resize and select controls on a grid. Shows the real controls, so what is
## seen here is what appears in a match.

signal selection_changed(id: StringName)
## While dragging or resizing, and once more at the end with done = true.
signal changed(done: bool)
signal message(text: String)

enum Drag { NONE, MOVE, RESIZE }

const GRID: float = 20.0
## A tap may wobble this much before it counts as a drag.
const WOBBLE: float = 6.0
const HANDLE: float = 9.0
const HANDLE_REACH: float = 34.0
const GRID_COLOR: Color = Color(1.0, 1.0, 1.0, 0.07)
const HUD_HINT: Vector2 = Vector2(400.0, 72.0)

var selected: StringName = &""
var preview: TouchControls = TouchControls.new()

var _drag: Drag = Drag.NONE
var _moved: bool = false
var _press: Vector2 = Vector2.ZERO
var _grab: Vector2 = Vector2.ZERO
var _origin: Vector2 = Vector2.ZERO
var _overlay: Control = Control.new()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	preview.editing = true
	add_child(preview)
	preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	ControlStore.shared().changed.connect(_on_store_changed)
	resized.connect(_on_store_changed)


func layout() -> ControlLayout:
	return preview.layout


func select(id: StringName) -> void:
	selected = id
	_overlay.queue_redraw()
	selection_changed.emit(id)


func is_dragging() -> bool:
	return _drag != Drag.NONE and _moved


## Shows a change made outside the canvas, for example with a slider.
func update_selected() -> void:
	preview.update_item(selected)
	_overlay.queue_redraw()


## Resizing keeps the middle in place and stops where another control begins.
func resize_selected(wanted: float) -> void:
	var item: ControlItem = layout().items[selected]
	var at: Vector2 = item.center(size)
	var old: float = item.size
	item.size = clampf(wanted, ControlItem.SIZE_MIN, minf(ControlItem.SIZE_MAX, minf(size.x, size.y)))
	if item.size > old and not ControlStore.shared().allow_overlap:
		while item.size > old and not layout().is_free(selected, item.clamp_center(at, size), size):
			item.size = maxf(item.size - 2.0, old)
	item.move_to(at, size)
	update_selected()


func show_control(id: StringName) -> void:
	var item: ControlItem = layout().items[id]
	item.enabled = true
	_settle(id, item.center(size))
	preview.update_item(id)
	select(id)


func hide_control(id: StringName) -> void:
	layout().items[id].enabled = false
	preview.update_item(id)
	select(&"")


# One finger edits at a time. Godot turns the first finger into mouse events, so this
# works the same with a mouse, and a second finger cannot disturb a drag.
func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_start(button.position)
		else:
			_finish()
	elif event is InputEventMouseMotion and _drag != Drag.NONE:
		_move((event as InputEventMouseMotion).position)


func _start(at: Vector2) -> void:
	_press = at
	_moved = false
	_drag = Drag.NONE
	if selected and layout().items[selected].enabled and _handle_at(at):
		_drag = Drag.RESIZE
	else:
		var id: StringName = layout().at_point(at, size)
		if id != selected:
			select(id)
		if id:
			_drag = Drag.MOVE
	if _drag != Drag.NONE:
		_origin = layout().items[selected].center(size)
		_grab = at - _origin


func _move(at: Vector2) -> void:
	if not _moved and at.distance_to(_press) < WOBBLE:
		return
	_moved = true
	var item: ControlItem = layout().items[selected]
	if _drag == Drag.RESIZE:
		var out: Vector2 = (at - _origin).abs()
		var start: Vector2 = _grab.abs()
		resize_selected(item.size + (maxf(out.x, out.y) - maxf(start.x, start.y)) * 2.0)
		_grab = at - _origin
		_origin = item.center(size)
	else:
		var to: Vector2 = at - _grab
		if ControlStore.shared().snap:
			to = (to / GRID).round() * GRID
		item.move_to(to, size)
		update_selected()
	changed.emit(false)


func _finish() -> void:
	if _drag == Drag.MOVE and _moved:
		_settle(selected, layout().items[selected].center(size))
		update_selected()
	var was_moved: bool = _moved
	_drag = Drag.NONE
	_moved = false
	if was_moved:
		changed.emit(true)


## Puts a control where it was dropped, or in the nearest free place.
func _settle(id: StringName, at: Vector2) -> void:
	var item: ControlItem = layout().items[id]
	if ControlStore.shared().allow_overlap:
		item.move_to(at, size)
		return
	var place: Vector2 = layout().free_place(id, at, size)
	if place == Vector2.INF:
		message.emit("No free place there. Make other controls smaller, or allow overlap.")
		place = _origin if _drag == Drag.MOVE else at
	elif place.distance_to(at) > 1.0:
		message.emit("Moved aside so controls do not overlap.")
	item.move_to(place, size)


func _handle_at(at: Vector2) -> bool:
	for corner: Vector2 in _corners():
		if at.distance_to(corner) < HANDLE_REACH:
			# A small control is mostly handles: its middle still has to move it.
			var item: ControlItem = layout().items[selected]
			return at.distance_to(item.center(size)) > item.size * 0.42
	return false


func _corners() -> PackedVector2Array:
	var item: ControlItem = layout().items[selected]
	var box: Rect2 = Rect2(item.center(size) - Vector2.ONE * item.size / 2.0, Vector2.ONE * item.size).grow(5.0)
	return [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]


func _on_store_changed() -> void:
	preview.refresh()
	if selected and not layout().items[selected].enabled:
		select(&"")
	queue_redraw()
	_overlay.queue_redraw()


func _draw() -> void:
	for x: int in range(1, int(size.x / GRID) + 1):
		draw_line(Vector2(x * GRID, 0.0), Vector2(x * GRID, size.y), GRID_COLOR * (2.0 if x % 5 == 0 else 1.0))
	for y: int in range(1, int(size.y / GRID) + 1):
		draw_line(Vector2(0.0, y * GRID), Vector2(size.x, y * GRID), GRID_COLOR * (2.0 if y % 5 == 0 else 1.0))
	var middle: Color = Color(UiTheme.ACCENT, 0.35)
	draw_line(Vector2(size.x / 2.0, 0.0), Vector2(size.x / 2.0, size.y), middle)
	draw_line(Vector2(0.0, size.y / 2.0), Vector2(size.x, size.y / 2.0), middle)
	_draw_fixed(Rect2(size.x - 64.0, 0.0, 64.0, 64.0), "MENU")
	_draw_fixed(Rect2(Vector2((size.x - HUD_HINT.x) / 2.0, size.y - HUD_HINT.y), HUD_HINT), "HEALTH AND AMMO")


func _draw_fixed(place: Rect2, text: String) -> void:
	draw_rect(place, Color(1.0, 1.0, 1.0, 0.08))
	draw_string(UiTheme.BODY_FONT, Vector2(place.position.x, place.get_center().y + 5.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 16, Color(1.0, 1.0, 1.0, 0.45))


func _draw_overlay() -> void:
	for id: StringName in layout().overlaps(size):
		_overlay.draw_arc(layout().items[id].center(size), layout().items[id].size / 2.0 + 3.0, 0.0,
				TAU, 48, UiTheme.DANGER, 3.0, true)
	if selected.is_empty():
		return
	var item: ControlItem = layout().items[selected]
	var at: Vector2 = item.center(size)
	if is_dragging():
		var line: Color = Color(UiTheme.ACCENT, 0.6)
		_overlay.draw_line(Vector2(at.x, 0.0), Vector2(at.x, size.y), line)
		_overlay.draw_line(Vector2(0.0, at.y), Vector2(size.x, at.y), line)
	var corners: PackedVector2Array = _corners()
	corners.append(corners[0])
	_overlay.draw_polyline(corners, UiTheme.ACCENT, 2.0)
	for i: int in 4:
		var box: Rect2 = Rect2(corners[i] - Vector2.ONE * HANDLE, Vector2.ONE * HANDLE * 2.0)
		_overlay.draw_rect(box, Color.WHITE)
		_overlay.draw_rect(box, UiTheme.ACCENT, false, 2.0)
