class_name Menu
extends Node3D
## Main menu: one panel of screens over a live 3D view of the game's own art.

## Radians the soldier turns per pixel.
const TURN: float = 0.012

var current: StringName = &""
var screens: Dictionary[StringName, MenuScreen] = {}

var _backdrop: MenuBackdrop = MenuBackdrop.new()
var _notice: Label
var _invite: InviteCard
var _side: MarginContainer = MarginContainer.new()
var _panel: PanelContainer = PanelContainer.new()
var _body: BoxContainer = BoxContainer.new()


func _ready() -> void:
	add_child(_backdrop)
	_build_ui()
	Net.session_ended.connect(_on_session_ended)
	show_screen(&"lobby" if Net.state == Net.State.LOBBY else &"home")
	show_notice(Flow.notice)
	Flow.notice = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and LayoutEditor.active == null and not Flow.loading.visible:
		screens[current].back()


func _unhandled_input(event: InputEvent) -> void:
	if Flow.loading.visible:
		return
	if event.is_action_pressed("ui_cancel") and current != &"home":
		screens[current].back()
	elif current == &"player" and event is InputEventMouseMotion \
			and event.button_mask & MOUSE_BUTTON_MASK_LEFT: # Touches arrive as mouse movement too.
		_backdrop.turn(event.relative.x * TURN)


func show_screen(screen: StringName) -> void:
	show_notice("")
	if screens[screen] is ScreenPick and current in screens and not screens[current] is ScreenPick:
		(screens[screen] as ScreenPick).from = current
	current = screen
	for key: StringName in screens:
		screens[key].visible = key == screen
	screens[screen].enter()
	_invite.refresh()
	_fit()


func show_notice(text: String) -> void:
	_notice.text = text
	_notice.visible = not text.is_empty()
	if text:
		Sfx.play(&"error")


func _on_session_ended(reason: String) -> void:
	Flow.leave()
	show_screen(&"join")
	show_notice(reason)


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var safe: SafeArea = SafeArea.new()
	safe.theme = UiTheme.get_theme()
	layer.add_child(safe)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(_body)
	_body.add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	_panel.add_child(column)
	_notice = Label.new()
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_color_override("font_color", UiTheme.DANGER)
	screens = {
		&"home": ScreenHome.new(), &"solo": ScreenSolo.new(), &"join": ScreenJoin.new(),
		&"lobby": ScreenLobby.new(), &"settings": ScreenSettings.new(),
		&"scan": ScreenScan.new(), &"player": ScreenPlayer.new(),
		&"update": ScreenUpdate.new(), &"map": ScreenMap.new(), &"mode": ScreenMode.new(),
	}
	(screens[&"player"] as ScreenPlayer).look_changed.connect(_backdrop.show_look)
	for screen: MenuScreen in screens.values():
		screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
		screen.visible = false
		screen.navigate.connect(show_screen)
		screen.message.connect(show_notice)
		column.add_child(screen)
	column.add_child(_notice)
	_invite = InviteCard.new()
	_invite.message.connect(show_notice)
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.add_child(_invite)
	_body.add_child(_side)
	get_viewport().size_changed.connect(_fit)
	_fit()


## Side by side in landscape, below each other in portrait.
func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var portrait: bool = view.y > view.x
	_body.vertical = portrait
	var edges: Vector4 = SafeArea.insets_of(get_viewport())
	var room: float = view.x - SafeArea.EDGE * 2.0 - edges.x - edges.z
	var width: float = screens[current].fit(room, portrait) if current in screens else 0.0
	_panel.custom_minimum_size.x = 0.0 if portrait else width
	_panel.size_flags_horizontal = Control.SIZE_FILL if portrait else Control.SIZE_SHRINK_BEGIN
	var dressing: bool = current == &"player"
	# Upright, the soldier needs the upper half of the screen.
	_panel.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END if dressing and portrait \
			else Control.SIZE_EXPAND_FILL
	_backdrop.focus(dressing, portrait)
	_side.visible = current == &"lobby"
	_invite.lie_down(portrait)
	_side.size_flags_horizontal = Control.SIZE_FILL if portrait \
			else Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	_side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
