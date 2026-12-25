class_name LayoutEditor
extends CanvasLayer
## "Customize controls": a full-screen editor that can open over the menu or a match.
## It takes all input while open, so nothing here can move or fire in the game.

signal closed

const LAYER: int = 20
const FADE: float = 0.12
const SHARE_FILE: String = "user://share/nearfire-controls.json"
const FILE_FILTER: String = "*.json;Control layout;application/json,text/plain,application/octet-stream"
const GAP: float = 8.0

static var active: LayoutEditor

var canvas: EditorCanvas = EditorCanvas.new()
var history: EditorHistory

var _store: ControlStore = ControlStore.shared()
var _root: Control = Control.new()
var _panels: Control = Control.new()
var _toolbar: PanelContainer = PanelContainer.new()
var _inspector: ControlInspector = ControlInspector.new()
var _undo: Button
var _redo: Button
var _popup: PanelContainer
var _toast: Label = Label.new()
var _toast_tween: Tween
var _panel_tween: Tween


static func open(parent: Node) -> LayoutEditor:
	if active == null:
		active = LayoutEditor.new()
		parent.add_child(active)
	return active


static func close_active() -> void:
	if active:
		active.close()


func _ready() -> void:
	layer = LAYER
	history = EditorHistory.new(_store)
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.03, 0.05, 0.09, 0.62)
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe: SafeArea = SafeArea.new()
	_root.add_child(safe)
	safe.add_child(canvas)
	# A plain Control in the same margins, so panels can be placed freely.
	_panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(_panels)
	_build_toolbar()
	_panels.add_child(_inspector)
	_inspector.hide()
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.PANEL, 8, 12.0))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	_panels.add_child(_toast)
	canvas.selection_changed.connect(_on_selected)
	canvas.changed.connect(_on_canvas_changed)
	canvas.message.connect(say)
	_inspector.changed.connect(_on_inspector_changed)
	_inspector.resize_wanted.connect(canvas.resize_selected)
	_inspector.hide_wanted.connect(func() -> void:
		canvas.hide_control(canvas.selected)
		_commit())
	_panels.resized.connect(_place_panels)
	# Its real height is only known after its first layout.
	_inspector.minimum_size_changed.connect(_place_panels, CONNECT_DEFERRED)
	_refresh.call_deferred()
	say.call_deferred("Tap a control to change it. Drag to move, pull a corner to resize.")


func _exit_tree() -> void:
	if active == self:
		history.commit()
		active = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back.call_deferred() # After the menu and match have seen that the editor is open.
	elif what == NOTIFICATION_APPLICATION_PAUSED and history:
		history.commit()


# Before anything else sees it: the same key closes the pause panel behind.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
	elif event is InputEventKey and event.pressed and event.is_command_or_control_pressed():
		if event.keycode == KEY_Z:
			_step(event.shift_pressed)
		elif event.keycode == KEY_Y:
			_step(true)


func _back() -> void:
	if _popup:
		_close_popup()
	else:
		close()


func close() -> void:
	history.commit()
	_store.save()
	active = null
	closed.emit()
	queue_free()


func say(text: String) -> void:
	_toast.text = text
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_place_panels()
	_toast_tween = _toast.create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4).set_delay(3.0)


# --- Changes -------------------------------------------------------------------

func _commit() -> void:
	history.commit()
	_refresh()


func _step(forward: bool) -> void:
	if forward:
		history.redo()
	else:
		history.undo()
	_refresh()


func _refresh() -> void:
	_undo.disabled = not history.can_undo()
	_redo.disabled = not history.can_redo()
	_inspector.visible = not canvas.selected.is_empty() and _popup == null
	if _inspector.visible:
		_inspector.show_item(canvas.selected, canvas.layout())
	_place_panels()


func _on_selected(_id: StringName) -> void:
	_refresh()


func _on_canvas_changed(done: bool) -> void:
	_fade_panels(not done)
	if _inspector.visible:
		_inspector.read_item()
	if done:
		_commit()


func _on_inspector_changed(done: bool) -> void:
	if done:
		canvas.preview.refresh()
	canvas.update_selected()
	if done:
		_commit()


# --- Panels ----------------------------------------------------------------------

func _build_toolbar() -> void:
	_toolbar.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 10, 8.0))
	_panels.add_child(_toolbar)
	var row: MenuScreen = MenuScreen.new()
	var buttons: HBoxContainer = row.add_row()
	buttons.add_theme_constant_override("separation", 6)
	_toolbar.add_child(row)
	_undo = row.add_button("Undo", _step.bind(false), false, buttons)
	_redo = row.add_button("Redo", _step.bind(true), false, buttons)
	row.add_button("Buttons", _show_controls, false, buttons)
	row.add_button("Layouts", _show_layouts, false, buttons)
	row.add_button("Done", close, true, buttons, &"confirm")
	for button: Button in buttons.get_children():
		button.add_theme_font_size_override("font_size", 18) # Fits an upright screen.


## Panels move out of the way of the selected control, and turn faint during a drag.
func _place_panels() -> void:
	var area: Vector2 = _panels.size
	if canvas.layout() == null or area.x <= 0.0:
		return
	_toolbar.reset_size()
	_inspector.reset_size()
	var bar: Vector2 = _toolbar.size
	var at: Vector2 = Vector2.ZERO
	if canvas.selected:
		at = canvas.layout().items[canvas.selected].center(area)
	var bar_place: Rect2 = Rect2(Vector2((area.x - bar.x) / 2.0, 0.0), bar)
	if canvas.selected:
		var item: ControlItem = canvas.layout().items[canvas.selected]
		var box: Rect2 = Rect2(at - Vector2.ONE * item.size / 2.0, Vector2.ONE * item.size).grow(12.0)
		if box.intersects(bar_place):
			bar_place.position.y = area.y - bar.y
	_toolbar.position = bar_place.position
	var at_top: bool = bar_place.position.y == 0.0
	var room: Vector2 = area - _inspector.size
	if area.y > area.x:
		var below: float = bar.y + GAP if at_top else 0.0
		var above: float = room.y if at_top else room.y - bar.y - GAP
		_inspector.position = Vector2(room.x / 2.0, above if at.y < area.y / 2.0 else below)
	else:
		_inspector.position = Vector2(room.x if at.x < area.x / 2.0 else 0.0,
				bar.y + GAP if at_top else maxf(room.y - bar.y - GAP, 0.0))
	_toast.size = Vector2(minf(area.x, 620.0), 0.0)
	_toast.position = Vector2((area.x - _toast.size.x) / 2.0, area.y * 0.62)


func _fade_panels(faint: bool) -> void:
	if _panel_tween:
		_panel_tween.kill()
	_panel_tween = _panels.create_tween()
	_panel_tween.tween_property(_panels, "modulate:a", 0.12 if faint else 1.0, FADE)


func _open_popup(title: String) -> MenuScreen:
	_close_popup()
	var shade: ColorRect = ColorRect.new() # Also stops taps from reaching the canvas.
	shade.color = Color(0.0, 0.0, 0.0, 0.45)
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup = PanelContainer.new()
	_popup.custom_minimum_size.x = 620.0
	_popup.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL, 0.97), 10, 20.0))
	center.add_child(_popup)
	var column: MenuScreen = MenuScreen.new()
	column.add_theme_constant_override("separation", 9)
	_popup.add_child(column)
	column.add_title(title).add_theme_font_size_override("font_size", 32)
	_refresh()
	return column


func _close_popup() -> void:
	if _popup:
		_popup.get_parent().get_parent().queue_free()
		_popup = null
		_refresh()


func _show_controls() -> void:
	var column: MenuScreen = _open_popup("BUTTONS")
	column.add_label("Tap to show or hide.")
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3 if canvas.preview.is_portrait() else 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	for id: StringName in ControlCatalog.TITLES:
		var button: Button = column.add_button(ControlCatalog.TITLES[id], func() -> void: pass,
				canvas.layout().items[id].enabled, grid)
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(func() -> void:
			var item: ControlItem = canvas.layout().items[id]
			if item.enabled:
				canvas.hide_control(id)
			else:
				canvas.show_control(id)
			button.theme_type_variation = &"PrimaryButton" if item.enabled else &""
			_commit())
	column.add_button("Close", _close_popup, false, column, &"back")


func _show_layouts() -> void:
	var column: MenuScreen = _open_popup("LAYOUTS")
	var row: HBoxContainer = column.add_row()
	for i: int in ControlStore.SLOTS:
		column.add_button("Layout %d" % (i + 1), _use_slot.bind(i), i == _store.active, row)
	column.add_label("Start again from")
	row = column.add_row()
	for i: int in ControlCatalog.PRESETS.size():
		column.add_button(ControlCatalog.PRESETS[i], _use_preset.bind(i), false, row)
	row = column.add_row()
	_add_switch(column, row, "Left-handed", _store.is_left_handed(), _store.set_left_handed)
	_add_switch(column, row, "Overlap", _store.allow_overlap,
			func(yes: bool) -> void: _store.allow_overlap = yes)
	row = column.add_row()
	_add_switch(column, row, "Snap to grid", _store.snap, func(yes: bool) -> void: _store.snap = yes)
	_add_switch(column, row, "Vibration", _store.vibration,
			func(yes: bool) -> void: _store.vibration = yes)
	row = column.add_row()
	column.add_button("Share file", _share, false, row)
	column.add_button("Open file", _open_file, false, row)
	row = column.add_row()
	column.add_button("Copy as text", _copy, false, row)
	column.add_button("Paste text", func() -> void: import(DisplayServer.clipboard_get()), false, row)
	row = column.add_row()
	column.add_button("Reset to default", _reset, false, row)
	column.add_button("Close", _close_popup, true, row, &"back")


func _add_switch(column: MenuScreen, row: HBoxContainer, text: String, on: bool, apply: Callable) -> void:
	var names: Array[String] = ["%s: off" % text, "%s: on" % text]
	var button: Button = column.add_button(names[int(on)], func() -> void: pass, false, row)
	button.pressed.connect(func() -> void:
		var yes: bool = button.text == names[0]
		button.text = names[int(yes)]
		apply.call(yes)
		_store.save()
		_commit())


func _use_slot(index: int) -> void:
	history.commit()
	var is_new: bool = _store.use_slot(index)
	history.restart()
	canvas.select(&"")
	_close_popup()
	say("Layout %d%s" % [index + 1, " starts as a copy of the last one." if is_new else ""])


func _use_preset(index: int) -> void:
	var left: bool = _store.is_left_handed()
	_store.use_preset(index)
	_store.set_left_handed(left)
	_commit()
	_close_popup()
	say("%s layout. Undo brings the old one back." % ControlCatalog.PRESETS[index])


func _reset() -> void:
	_store.use_preset(0)
	_commit()
	_close_popup()
	say("Default layout. Undo brings the old one back.")


# --- Sharing -----------------------------------------------------------------------

func import(text: String) -> void:
	var error: String = _store.import_text(text)
	_commit()
	_close_popup()
	say(error if error else "Layout imported. Undo brings the old one back.")
	if error:
		Sfx.play(&"error")


func _copy() -> void:
	DisplayServer.clipboard_set(_store.export_text())
	_close_popup()
	say("Copied. Paste it in any chat; your friend copies it and taps Paste text.")


func _share() -> void:
	DirAccess.make_dir_recursive_absolute(SHARE_FILE.get_base_dir())
	var file: FileAccess = FileAccess.open(SHARE_FILE, FileAccess.WRITE)
	var error: String = "The layout could not be saved."
	if file:
		file.store_string(_store.export_text())
		file.close()
		error = QrDevice.share_file(SHARE_FILE, "application/json", "My Nearfire controls", "Share layout")
	if error:
		say(error)


func _open_file() -> void:
	QrDevice.pick_file("Choose a control layout", FILE_FILTER, OS.SYSTEM_DIR_DOCUMENTS,
		# Not a method: the editor may be gone when the phone answers.
		func(path: String, error: String) -> void:
			if active:
				active.read_file(path, error))


func read_file(path: String, error: String) -> void:
	if error:
		say(error)
	elif path:
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		# One byte more than allowed is enough to be refused.
		import(file.get_buffer(ControlStore.MAX_TEXT + 1).get_string_from_utf8() if file else "")
