class_name MatchHud
extends CanvasLayer
## Everything drawn over a running match: combat display, touch controls, bag, pause panel.

signal paused_changed(paused: bool)

## Milliseconds in which a second "back" opens the menu, and in which it is still the same one.
const BACK_AGAIN: int = 2500
const SAME_BACK: int = 200
const MENU_ICON: Texture2D = preload("res://assets/touch/icon_menu.png")

var touch: TouchControls = TouchControls.new()
var combat: CombatHud = CombatHud.new()

var _root: Control = Control.new()
var _loading: Label = Label.new()
var _menu_button: Button = Button.new()
var _finished: bool = false
var _last_back: int = -100000
var _center: CenterContainer = CenterContainer.new()
var _pause: PanelContainer = PanelContainer.new()
var _pause_main: MenuScreen = MenuScreen.new()
var _pause_settings: ScreenSettings = ScreenSettings.new()
var _bag: BagPanel = BagPanel.new()
var _arena: Arena
var _scores: ScorePanel = ScorePanel.new()
## Over the clock, which only draws.
var _score_button: Button = Button.new()


func _ready() -> void:
	_root.theme = UiTheme.get_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.text = "Waiting for players..."
	_root.add_child(_loading)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.add_child(combat)
	combat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add_safe_controls()
	_add_pause_panel()
	_center.add_child(_bag)
	_center.add_child(_scores)
	_bag.closed.connect(toggle_bag)
	_show_playing(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and LayoutEditor.active == null:
		_go_back()


## A thumb that starts at the edge of the screen is a "back" swipe for Android. One of them in a
## fight is an accident, two are not. Android can report the same one twice at once.
func _go_back() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_back < SAME_BACK:
		return
	var again: bool = now - _last_back < BACK_AGAIN
	_last_back = now
	if _bag.visible:
		toggle_bag()
	elif combat.visible and not again:
		combat.say("Go back once more for the menu")
	else:
		_toggle_pause()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if OS.has_feature("mobile"):
			_go_back()
		elif _bag.visible:
			toggle_bag()
		else:
			_toggle_pause()
	elif event is InputEventKey and event.keycode == KEY_CAPSLOCK or event is InputEventKey and event.keycode == KEY_T:
		if event.pressed and not event.echo:
			toggle_scores()
	elif event.is_action_pressed("bag") and _bag.visible:
		toggle_bag()
		get_viewport().set_input_as_handled()


func show_match(arena: Arena) -> void:
	_arena = arena
	combat.start(arena)
	arena.controller.bag_toggled.connect(toggle_bag)
	_loading.hide()
	_set_paused(false)


func show_result(arena: Arena) -> void:
	_set_paused(false)
	_finished = true
	_show_playing(false)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size.x = 560.0
	_center.add_child(panel)
	var result: ResultPanel = ResultPanel.new()
	panel.add_child(result)
	result.fill(arena)


## The match goes on behind the bag, like in any battle game. Moving stops, because the
## fingers are busy with the bag.
func toggle_bag() -> void:
	if _finished or _pause.visible or not _bag.visible and not _arena.controller.fighter.alive:
		return
	if _bag.visible:
		_bag.hide()
	else:
		_bag.open(_arena.controller)
	_scores.hide()
	_show_controls(not _bag.visible)


func toggle_scores() -> void:
	if _scores.visible:
		_scores.hide()
	elif combat.visible and not _bag.visible:
		_scores.open(_arena)


func close_bag() -> void:
	if _bag.visible:
		toggle_bag()


func _toggle_pause() -> void:
	if _finished or _loading.visible:
		return
	_set_paused(not _pause.visible)


func _set_paused(paused: bool) -> void:
	LayoutEditor.close_active()
	_bag.hide()
	_scores.hide()
	_pause.visible = paused
	_open_settings(false)
	_show_playing(not paused and not _loading.visible)
	paused_changed.emit(paused)


func _show_playing(playing: bool) -> void:
	combat.visible = playing
	_show_controls(playing)


func _show_controls(playing: bool) -> void:
	_menu_button.visible = playing
	_score_button.visible = playing
	touch.visible = playing and DisplayServer.is_touchscreen_available()
	var capture: bool = playing and not DisplayServer.is_touchscreen_available()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _open_settings(open: bool) -> void:
	_pause_main.visible = not open
	_pause_settings.visible = open
	if open:
		_pause_settings.enter()


func _add_safe_controls() -> void:
	var safe: SafeArea = SafeArea.new()
	_root.add_child(safe)
	safe.add_child(touch)
	_menu_button.icon = MENU_ICON
	_menu_button.custom_minimum_size = Vector2.ONE * UiTheme.TOUCH_HEIGHT
	_menu_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_menu_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_menu_button.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed"]:
		var back: StyleBoxFlat = UiTheme.box(UiTheme.HUD_BACK if state != "pressed" else UiTheme.HUD_LINE, 8)
		_menu_button.add_theme_stylebox_override(state, back)
		_menu_button.add_theme_color_override("icon_%s_color" % state, UiTheme.TEXT)
	_menu_button.pressed.connect(_toggle_pause)
	safe.add_child(_menu_button)
	_score_button.flat = true
	_score_button.custom_minimum_size = Vector2(StatusPanel.SIZE.x, UiTheme.TOUCH_HEIGHT)
	_score_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_score_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_score_button.focus_mode = Control.FOCUS_NONE
	_score_button.pressed.connect(toggle_scores)
	safe.add_child(_score_button)


func _add_pause_panel() -> void:
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.custom_minimum_size = Vector2(560.0, 0.0)
	_pause.hide()
	_center.add_child(_pause)
	_pause.add_child(_pause_main)
	_pause.add_child(_pause_settings)
	_pause_settings.navigate.connect(func(_screen: StringName) -> void: _open_settings(false))
	_pause_main.add_title("PAUSED")
	if not Net.solo:
		_pause_main.add_label("The match keeps running for everyone else.")
	_pause_main.add_button("Resume", _toggle_pause, true)
	_pause_main.add_button("Settings", _open_settings.bind(true))
	if Net.is_host() and not Net.solo:
		_pause_main.add_button("End match for everyone", Net.return_to_lobby)
	_pause_main.add_button("Leave match", Flow.leave_to_menu, false, _pause_main, &"back")
