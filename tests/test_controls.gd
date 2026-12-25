extends TestCase
## The touch layout: data, storage, playing with it and the editor.

const AREAS: Array[Vector2] = [Vector2(1232, 672), Vector2(1552, 672), Vector2(1232, 912),
		Vector2(672, 1232), Vector2(672, 1552), Vector2(912, 1232)]

var _touch: TouchControls
var _editor: LayoutEditor


func _store() -> ControlStore:
	return ControlStore.shared()


func _show_touch() -> void:
	_touch = TouchControls.new()
	tree.root.add_child(_touch)
	_touch.size = tree.root.get_visible_rect().size


func _open_editor() -> EditorCanvas:
	_editor = LayoutEditor.open(tree.root)
	await tree.process_frame
	await tree.process_frame
	return _editor.canvas


func after_each() -> void:
	if _touch:
		_touch.free()
	LayoutEditor.close_active()
	tree.root.size = Vector2i(1280, 720)
	_store().use_slot(0)
	_store().use_preset(0)
	_store().allow_overlap = false
	_store().snap = true
	_store().save()
	await tree.process_frame


func _finger(index: int, at: Vector2, down: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	tree.root.push_input(event, true)


func _slide(index: int, at: Vector2, by: Vector2) -> void:
	var event: InputEventScreenDrag = InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = by
	tree.root.push_input(event, true)


## A drag inside the editor, sent like Godot sends the first finger.
func _drag(canvas: EditorCanvas, from: Vector2, to: Vector2) -> void:
	_mouse(canvas, from, true)
	for i: int in 8:
		var move: InputEventMouseMotion = InputEventMouseMotion.new()
		move.position = canvas.global_position + from.lerp(to, (i + 1) / 8.0)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		tree.root.push_input(move, true)
	_mouse(canvas, to, false)


func _mouse(canvas: EditorCanvas, at: Vector2, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = canvas.global_position + at
	event.pressed = down
	tree.root.push_input(event, true)


func test_presets_fit_every_screen() -> void:
	for preset: int in ControlCatalog.PRESETS.size():
		for area: Vector2 in AREAS:
			var layout: ControlLayout = ControlCatalog.preset(preset, area.y > area.x)
			for left_handed: bool in [false, true]:
				if left_handed:
					layout.mirror()
				var clash: Array[StringName] = layout.overlaps(area)
				# The mirrored menu button stays in its corner, which no preset uses.
				check(clash.is_empty(), "%s %s left %s: %s" % [ControlCatalog.PRESETS[preset], area,
						left_handed, clash])
	await tree.process_frame


func test_saved_layouts_come_back() -> void:
	var item: ControlItem = _store().layout(false).items[&"jump"]
	item.move_to(Vector2(600, 300), AREAS[0])
	item.size = 120.0
	item.opacity = 0.35
	item.color = Color("3ddc84")
	item.shape = ControlItem.Shape.HEXAGON
	item.sensitivity = 1.5
	item.enabled = false
	var wanted: Dictionary = item.to_dict()
	_store().save()
	var again: ControlStore = ControlStore.new() # Like starting the game again.
	again.load_file()
	equal(again.layout(false).items[&"jump"].to_dict(), wanted, "every value is restored")
	equal(again.layout(true).to_dict(), ControlCatalog.preset(0, true).to_dict(), "portrait is separate")
	check(_store().use_slot(1), "a new slot starts as a copy")
	_store().layout(false).items[&"jump"].size = 200.0
	_store().use_slot(0)
	equal(_store().layout(false).items[&"jump"].size, 120.0, "slots are separate")
	var file: FileAccess = FileAccess.open(ControlStore.path(), FileAccess.WRITE)
	file.store_string("{ broken")
	file.close()
	again.load_file()
	equal(again.layout(false).to_dict(), ControlCatalog.preset(0, false).to_dict(), "broken file: default")
	check(FileAccess.file_exists(ControlStore.path() + ".bad"), "broken file is kept")
	DirAccess.remove_absolute(ControlStore.path() + ".bad")
	await tree.process_frame


func test_import_checks_everything() -> void:
	var text: String = _store().export_text()
	_store().layout(false).items[&"fire"].size = 222.0
	equal(_store().import_text(text), "", "own export")
	equal(_store().layout(false).items[&"fire"].size, 150.0, "is restored")
	for junk: String in ["", "hello", "[]", "{}", '{"format":"other"}', "x".repeat(99999),
			'{"format":"nearfire-controls","version":99,"landscape":{}}',
			'{"format":"nearfire-controls","version":1}']:
		check(not _store().import_text(junk).is_empty(), "refused: %s" % junk.left(30))
	equal(_store().import_text('{"format":"nearfire-controls","version":1,"landscape":{"fire":'
			+ '{"size":1e9,"offset":["a",null],"anchor":[7,-3],"opacity":-5,"color":"zz","shape":44,'
			+ '"on":"yes","sensitivity":[]},"unknown":{"size":3},"jump":5}}'), "", "strange values")
	var fire: ControlItem = _store().layout(false).items[&"fire"]
	check(fire.size == ControlItem.SIZE_MAX and fire.opacity == ControlItem.OPACITY_MIN \
			and fire.enabled and fire.shape == ControlItem.Shape.HEXAGON, "values are limited")
	check(not _store().layout(false).items.has(&"unknown"), "unknown controls are ignored")
	await tree.process_frame


func test_old_layouts_get_the_sights_on_the_main_button() -> void:
	var text: String = '{"format":"nearfire-controls","version":%d,"landscape":{"aim":%s,"scope":%s},"portrait":{}}'
	var load_old: Callable = func(aim: String, scope: String, version: int = 1) -> void:
		equal(_store().import_text(text % [version, aim, scope]), "", "read")
	var aim: Callable = func() -> ControlItem: return _store().layout(false).items[&"aim"]
	var scope: Callable = func() -> ControlItem: return _store().layout(false).items[&"scope"]
	# Classic, Claw, Compact and a mirrored one, as version 1 wrote them.
	for places: Array in [["[1,1]", "[-215,-262]", "[-118,-310]"], ["[1,0]", "[-60,150]", "[-165,110]"],
			["[1,1]", "[-189.2,-230.56]", "[-103.84,-272.8]"], ["[0,1]", "[215,-262]", "[118,-310]"]]:
		load_old.call('{"on":true,"anchor":%s,"offset":%s,"size":92}' % [places[0], places[1]],
				'{"on":true,"anchor":%s,"offset":%s,"size":84}' % [places[0], places[2]])
		check(scope.call().enabled and scope.call().size == 92.0, "sights on the main button %s" % [places])
		var main: Array = JSON.parse_string(places[1])
		check(scope.call().offset.distance_to(Vector2(main[0], main[1])) < 0.01, "at the main place")
		check(not aim.call().enabled, "shoulder aim is off")
	check(not _store().layout(true).items[&"aim"].enabled, "upright as well")
	equal(_store().layout(true).items[&"scope"].offset, Vector2(-215, -372), "with the main place")
	# Moved by hand: the places stay, the sights get the larger one.
	load_old.call('{"on":true,"anchor":[0,0],"offset":[300,200],"size":120}',
			'{"on":true,"anchor":[1,1],"offset":[-118,-310],"size":84}')
	check(aim.call().enabled and scope.call().enabled, "both stay")
	equal([scope.call().offset, scope.call().size], [Vector2(300, 200), 120.0], "sights on the larger one")
	equal([aim.call().offset, aim.call().size], [Vector2(-118, -310), 84.0], "shoulder on the other")
	load_old.call('{"on":true,"anchor":[0,0],"offset":[300,200],"size":70}',
			'{"on":true,"anchor":[0,0],"offset":[500,200],"size":84}')
	equal(scope.call().offset, Vector2(500, 200), "already the larger one")
	# The present version is taken as it is, and survives saving.
	load_old.call('{"on":true,"anchor":[1,1],"offset":[-215,-262],"size":92}',
			'{"on":true,"anchor":[1,1],"offset":[-118,-310],"size":84}', 2)
	check(aim.call().enabled and scope.call().offset == Vector2(-118, -310), "a choice made now stays")
	check(_store().export_text().contains('"version":2'), "export says the version")
	_store().save()
	var again: ControlStore = ControlStore.new()
	again.load_file()
	equal(again.slot_data(), _store().slot_data(), "nothing is swapped twice")
	# The same from a file of version 1.
	var saved: FileAccess = FileAccess.open(ControlStore.path(), FileAccess.WRITE)
	saved.store_string('{"format":"nearfire-controls","version":1,"active":0,"slots":[{"landscape":{},"portrait":{}},null,null]}')
	saved.close()
	again.load_file()
	check(not again.layout(false).items[&"aim"].enabled and again.layout(false).items[&"scope"].size == 92.0, "old file")
	await tree.process_frame


func test_fingers_do_not_disturb_each_other() -> void:
	_show_touch()
	await tree.process_frame
	var turned: Array[Vector2] = []
	var pressed: Array[StringName] = []
	_touch.look_dragged.connect(func(motion: Vector2) -> void: turned.append(motion))
	_touch.pressed.connect(func(id: StringName) -> void: pressed.append(id))
	var place: Callable = func(id: StringName) -> Vector2:
		return _touch.layout.items[id].center(_touch.size)
	_finger(0, Vector2(200, 500), true)
	_slide(0, Vector2(200, 400), Vector2(0, -100))
	_finger(1, place.call(&"fire"), true)
	_finger(2, Vector2(800, 250), true)
	_finger(3, place.call(&"jump"), true)
	equal(_touch.move, Vector2.UP, "walks")
	check(_touch.firing, "and fires")
	equal(pressed, [&"fire", &"jump"] as Array[StringName], "and jumps")
	_slide(2, Vector2(820, 250), Vector2(20, 0))
	equal(turned, [Vector2(20, 0)] as Array[Vector2], "and turns, all at the same time")
	_finger(3, place.call(&"jump"), false)
	check(_touch.firing and _touch.move == Vector2.UP, "releasing one changes nothing else")
	_touch.layout.items[&"fire"].sensitivity = 0.5
	_slide(1, place.call(&"fire") + Vector2(10, 0), Vector2(10, 0))
	equal(turned[-1], Vector2(5, 0), "button sensitivity")
	_finger(1, Vector2(100, 100), false)
	check(not _touch.firing, "released outside the button")
	_slide(0, Vector2(200, 480), Vector2(0, 80))
	check(_touch.move.length() < 0.2 and _touch.move.length() > 0.0, "small push walks slowly")
	_finger(0, Vector2(1000, 100), false)
	equal(_touch.move, Vector2.ZERO, "stick is released anywhere")
	_finger(5, place.call(&"sprint"), true)
	equal(_touch.move, Vector2.ZERO, "a button on the walking side does not walk")
	_touch.set_available(&"reload", false)
	pressed.clear()
	_finger(6, place.call(&"reload"), true)
	check(pressed.is_empty(), "a hidden button cannot be pressed")
	_touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(_touch._fingers.is_empty(), "leaving the app releases everything")


func test_custom_layout_is_used_in_play() -> void:
	_show_touch()
	await tree.process_frame
	_store().set_left_handed(true)
	check(_touch.layout.is_left_handed(), "mirrored")
	_finger(0, Vector2(_touch.size.x - 200.0, 500), true)
	_slide(0, Vector2(_touch.size.x - 200.0, 300), Vector2(0, -200))
	equal(_touch.move, Vector2.UP, "stick works on the right")
	_finger(0, Vector2.ZERO, false)
	_finger(1, Vector2(115, _touch.size.y - 175.0), true)
	check(_touch.firing, "fire works on the left")
	_finger(1, Vector2.ZERO, false)
	_touch.size = Vector2(720, 1280)
	check(_touch.layout == _store().layout(true), "turning the phone changes the layout")


func test_editor_drag_resize_undo() -> void:
	var canvas: EditorCanvas = await _open_editor()
	var place: Callable = func(id: StringName) -> Vector2: return canvas.layout().items[id].center(canvas.size)
	var before: Vector2 = place.call(&"view")
	_drag(canvas, before, Vector2(600, 200))
	equal(canvas.selected, &"view", "selected by touching")
	equal(place.call(&"view"), Vector2(600, 200), "dropped on the grid")
	var saved: ControlStore = ControlStore.new()
	saved.load_file()
	equal(saved.layout(false).items[&"view"].center(canvas.size), Vector2(600, 200), "saved at once")
	var corner: Vector2 = Vector2(600, 200) + Vector2.ONE * 41.0
	_drag(canvas, corner, corner + Vector2.ONE * 30.0)
	equal(canvas.layout().items[&"view"].size, 132.0, "corner handle resizes")
	equal(place.call(&"view"), Vector2(600, 200), "around the middle")
	_editor._step(false)
	equal(canvas.layout().items[&"view"].size, 72.0, "undo resize")
	_editor._step(false)
	equal(place.call(&"view"), before, "undo move")
	check(not _editor.history.can_undo(), "nothing left")
	_editor._step(true)
	equal(place.call(&"view"), Vector2(600, 200), "redo")
	_drag(canvas, place.call(&"view"), place.call(&"fire"))
	check(canvas.layout().overlaps(canvas.size).is_empty(), "a control is moved aside")
	canvas.select(&"jump")
	canvas.resize_selected(250.0)
	check(canvas.layout().overlaps(canvas.size).is_empty(), "growing stops at other controls")
	_store().allow_overlap = true
	_drag(canvas, place.call(&"view"), place.call(&"fire"))
	check(canvas.layout().overlaps(canvas.size).has(&"view"), "overlap is possible when allowed")
	_drag(canvas, place.call(&"bag"), Vector2(-500, 5000))
	check(Rect2(Vector2.ZERO, canvas.size).has_point(place.call(&"bag")), "cannot leave the screen")


func test_editor_panels() -> void:
	var canvas: EditorCanvas = await _open_editor()
	canvas.select(&"fire")
	var panel: ControlInspector = _editor._inspector
	check(panel.visible, "inspector opens")
	panel._opacity.value = 0.3
	equal(snappedf(canvas.preview.buttons[&"fire"].modulate.a, 0.01), 0.3, "opacity shows while sliding")
	panel._size.value = 100.0
	equal(canvas.layout().items[&"fire"].size, 100.0, "size slider")
	panel._shape.pressed.emit()
	equal(canvas.layout().items[&"fire"].shape, ControlItem.Shape.ROUNDED, "shape")
	panel._copy_to_all()
	equal(snappedf(canvas.layout().items[&"bag"].opacity, 0.01), 0.3, "same look for all")
	panel.hide_wanted.emit()
	check(not canvas.layout().items[&"fire"].enabled and not panel.visible, "hidden")
	check(not canvas.preview.buttons[&"fire"].visible, "gone from the screen")
	canvas.show_control(&"fire")
	check(canvas.layout().items[&"fire"].enabled, "shown again")
	_editor._show_controls()
	_editor._show_layouts()
	_editor.import("nonsense")
	check(_editor._toast.text.contains("not a Nearfire"), "says what is wrong")
	_editor._reset()
	equal(_store().slot_data()["landscape"], ControlCatalog.preset(0, false).to_dict(), "reset")
	_editor._step(false)
	equal(canvas.layout().items[&"bag"].opacity, 0.3, "reset can be undone")


func test_editor_panels_fit_every_screen() -> void:
	var canvas: EditorCanvas = await _open_editor()
	for view: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(1280, 960),
			Vector2i(720, 1280), Vector2i(720, 1600)]:
		tree.root.size = view
		await tree.process_frame
		for id: StringName in canvas.layout().items:
			canvas.select(id)
			await tree.process_frame
			var screen: Rect2 = tree.root.get_visible_rect()
			for panel: Control in [_editor._toolbar, _editor._inspector]:
				check(screen.encloses(panel.get_global_rect()), "%s %s: %s in %s" % [view, id,
						panel.get_global_rect(), screen])
				var middle: Vector2 = canvas.global_position + canvas.layout().items[id].center(canvas.size)
				check(not panel.get_global_rect().has_point(middle), "%s %s is covered" % [view, id])
		_editor._show_controls()
		await tree.process_frame
		check(tree.root.get_visible_rect().encloses(_editor._popup.get_global_rect()), "buttons fit %s" % view)
		_editor._show_layouts()
		await tree.process_frame
		check(tree.root.get_visible_rect().encloses(_editor._popup.get_global_rect()), "layouts fit %s" % view)
		_editor._close_popup()


func test_editor_blocks_the_game() -> void:
	_show_touch()
	await _open_editor()
	_finger(0, Vector2(200, 500), true)
	_slide(0, Vector2(200, 300), Vector2(0, -200))
	_finger(1, _touch.layout.items[&"fire"].center(_touch.size), true)
	check(_touch.move == Vector2.ZERO and not _touch.firing, "nothing reaches the game")
