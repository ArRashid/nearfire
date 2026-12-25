class_name TouchControls
extends Control
## Shows the player's control layout and turns fingers into game input.
## Every finger belongs to what it first touched: the joystick, a button or the view.
## That keeps moving, turning and shooting apart, however many fingers are down.

signal pressed(id: StringName)
## The last finger left the button.
signal released(id: StringName)
signal look_dragged(motion: Vector2)

const PAD: Texture2D = preload("res://assets/touch/stick_pad.png")
const NUB: Texture2D = preload("res://assets/touch/stick_nub.png")
const DEAD_ZONE: float = 0.12
## Part of the screen width, on the joystick's side, where a finger starts walking.
const STICK_ZONE: float = 0.45
## Pushing the stick this far past its edge, forward, starts sprinting.
const SPRINT_PUSH: float = 1.7
const VIBRATION_MS: int = 12
const LOOK: StringName = &""

## Same axes as Fighter.wish.
var move: Vector2 = Vector2.ZERO
var firing: bool = false
## The editor shows a layout without playing with it.
var editing: bool = false
var layout: ControlLayout
var buttons: Dictionary[StringName, TouchButton] = {}

## finger -> control id, or LOOK
var _fingers: Dictionary[int, StringName] = {}
var _stick_center: Vector2 = Vector2.ZERO
var _sprint_sent: bool = false
var _hidden: Array[StringName] = []


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visibility_changed.connect(release_all)
	resized.connect(refresh)
	if not editing:
		ControlStore.shared().changed.connect(refresh)
	refresh()


func _notification(what: int) -> void:
	# Android may never report the release when another app or a call takes over.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		release_all()


func is_portrait() -> bool:
	return size.y > size.x


func refresh() -> void:
	release_all()
	layout = ControlStore.shared().layout(is_portrait())
	for id: StringName in ControlCatalog.ICONS:
		if not buttons.has(id):
			buttons[id] = TouchButton.new()
			add_child(buttons[id])
		buttons[id].setup(id, layout.items[id], size)
		buttons[id].visible = layout.items[id].enabled and not _hidden.has(id)
	queue_redraw()


## Moves the drawing of one control after a change to its item.
func update_item(id: StringName) -> void:
	if buttons.has(id):
		buttons[id].show_item(layout.items[id], size)
		buttons[id].visible = layout.items[id].enabled
	queue_redraw()


## Contextual controls, such as Interact, only exist while they can do something.
func set_available(id: StringName, yes: bool) -> void:
	if yes == not _hidden.has(id):
		return
	if yes:
		_hidden.erase(id)
	else:
		_hidden.append(id)
	buttons[id].visible = yes and layout.items[id].enabled


func release_all() -> void:
	for finger: int in _fingers.keys():
		_release(finger)
	move = Vector2.ZERO
	firing = false
	queue_redraw()


# Moves and releases are read before the interface sees them: a finger that slides
# onto the menu button must still be able to let go of the joystick.
func _input(event: InputEvent) -> void:
	if editing or not is_visible_in_tree():
		return
	if event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventScreenTouch and not event.pressed:
		_on_touch(event)


# Presses are read last, so a tap on the interface never moves or fires.
func _unhandled_input(event: InputEvent) -> void:
	if not editing and is_visible_in_tree() and event is InputEventScreenTouch and event.pressed:
		_on_touch(event)


func _on_touch(event: InputEventScreenTouch) -> void:
	_release(event.index)
	if not event.pressed:
		return
	var at: Vector2 = event.position - global_position
	var skip: Array[StringName] = _hidden.duplicate()
	skip.append(ControlCatalog.JOYSTICK)
	var id: StringName = layout.at_point(at, size, skip)
	if id == LOOK and _is_stick_area(at) and not _fingers.values().has(ControlCatalog.JOYSTICK):
		id = ControlCatalog.JOYSTICK
		_stick_center = at
		queue_redraw()
	_fingers[event.index] = id
	if buttons.has(id):
		buttons[id].set_pressed(true)
		firing = firing or _is_fire(id)
		if ControlStore.shared().vibration:
			Input.vibrate_handheld(VIBRATION_MS)
		pressed.emit(id)


func _release(finger: int) -> void:
	if not _fingers.has(finger):
		return
	var id: StringName = _fingers[finger]
	_fingers.erase(finger)
	if id == ControlCatalog.JOYSTICK:
		move = Vector2.ZERO
		_sprint_sent = false
		queue_redraw()
	elif buttons.has(id) and not _fingers.values().has(id):
		buttons[id].set_pressed(false)
		firing = _fingers.values().any(_is_fire)
		released.emit(id)


func _on_drag(event: InputEventScreenDrag) -> void:
	if not _fingers.has(event.index):
		return
	var id: StringName = _fingers[event.index]
	if id == ControlCatalog.JOYSTICK:
		_push_stick(event.position - global_position)
	elif id == LOOK:
		look_dragged.emit(event.relative)
	else: # A finger that holds a button can also aim, for example while firing.
		look_dragged.emit(event.relative * layout.items[id].sensitivity)


func _push_stick(at: Vector2) -> void:
	var item: ControlItem = layout.items[ControlCatalog.JOYSTICK]
	var pull: Vector2 = (at - _stick_center) / (item.size / 2.0) * maxf(item.sensitivity, 0.3) \
			* Settings.move_sensitivity
	var strength: float = inverse_lerp(DEAD_ZONE, 1.0, minf(pull.length(), 1.0))
	move = pull.normalized() * strength if strength > 0.0 else Vector2.ZERO
	if move.y < -0.8 and pull.length() > SPRINT_PUSH and not _sprint_sent:
		_sprint_sent = true
		pressed.emit(&"sprint_push")
	queue_redraw()


func _is_stick_area(at: Vector2) -> bool:
	if not layout.items[ControlCatalog.JOYSTICK].enabled or at.y < size.y * (0.4 if is_portrait() else 0.0):
		return false
	var left: bool = layout.items[ControlCatalog.JOYSTICK].center(size).x < size.x / 2.0
	return at.x < size.x * STICK_ZONE if left else at.x > size.x * (1.0 - STICK_ZONE)


func _is_fire(id: StringName) -> bool:
	return id == ControlCatalog.FIRE or id == ControlCatalog.FIRE_LEFT


func _draw() -> void:
	var item: ControlItem = layout.items[ControlCatalog.JOYSTICK]
	if not item.enabled:
		return
	var active: bool = _fingers.values().has(ControlCatalog.JOYSTICK)
	var center: Vector2 = _stick_center if active else item.center(size)
	var tint: Color = Color(item.color, minf(item.opacity + 0.25, 1.0) if active else item.opacity)
	var full: Vector2 = Vector2.ONE * item.size
	draw_texture_rect(PAD, Rect2(center - full / 2.0, full), false, tint)
	draw_texture_rect(NUB, Rect2(center + move * item.size * 0.35 - full * 0.23, full * 0.46), false, tint)
