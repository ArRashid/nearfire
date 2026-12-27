class_name ScreenLobby
extends MenuScreen
## Who is here, and what will be played. Side by side in landscape, so that eight players fit.

const WIDTH: float = 980.0
## Room for the QR card beside it.
const INVITE: float = 340.0 + EDGES + 14.0

var _columns: BoxContainer = BoxContainer.new()
var _left: MenuScreen = MenuScreen.new()
var _right: MenuScreen = MenuScreen.new()
var _status: Label
var _list: GridContainer = GridContainer.new()
var _choice: MatchChoice = MatchChoice.new()
var _bots: HBoxContainer
var _main_button: Button


func _ready() -> void:
	_columns.size_flags_vertical = SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 22)
	add_child(_columns)
	for column: MenuScreen in [_left, _right]:
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		_columns.add_child(column)
	_left.size_flags_stretch_ratio = 0.8
	_left.size_flags_vertical = SIZE_EXPAND_FILL
	_left.add_title("LOBBY")
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left.add_child(scroll)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 6)
	_list.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_list)
	_choice.open.connect(navigate.emit)
	_right.add_child(_choice)
	_status = _right.add_label("")
	_bots = _right.add_bots(0, 0, Net.set_bot_count)
	var row: HBoxContainer = _right.add_row()
	add_button("Leave", back, false, row, &"back").size_flags_stretch_ratio = 0.6
	_main_button = add_button("", _on_main_pressed, true, row, &"confirm")
	Net.roster_changed.connect(_refresh)


func enter() -> void:
	_refresh()


func back() -> void:
	Flow.leave()
	super.back()


func fit(room: float, portrait: bool) -> float:
	_columns.vertical = portrait
	_list.columns = 2 if portrait else 1
	_right.size_flags_vertical = SIZE_FILL if portrait else SIZE_EXPAND_FILL
	# The QR card of a host needs the lower part of an upright screen, or the right of a wide one.
	var hosting: bool = Net.is_host()
	_choice.card.custom_minimum_size.y = (150.0 if hosting else (room - EDGES) * 9.0 / 16.0) if portrait else 120.0
	return room if portrait else minf(WIDTH, room - (INVITE if hosting else 0.0))


func _refresh() -> void:
	if not is_visible_in_tree() or Net.state != Net.State.LOBBY:
		return
	var hosting: bool = Net.is_host()
	_choice.display(Net.mode_id, Net.map_id, Net.minutes, hosting)
	_bots.visible = hosting
	(_bots.get_meta(&"level") as Button).visible = hosting and not Net.bots().is_empty()
	(_bots.get_meta(&"number") as Label).text = str(Net.bots().size())
	_status.text = _host_status() if hosting else "Waiting for the host to start."
	clear(_list)
	for player: PlayerInfo in Net.roster.values():
		_add_player(player)
	if hosting:
		_main_button.text = "Start match"
		_main_button.disabled = not Net.can_start()
	else:
		var me: PlayerInfo = Net.roster.get(Net.my_id())
		_main_button.text = "Not ready" if me and me.ready else "Ready"
		_main_button.disabled = me == null


func _host_status() -> String:
	var addresses: PackedStringArray = LanScanner.local_addresses()
	if addresses.is_empty():
		return "No network found. Connect to Wi-Fi or turn on your hotspot."
	var text: String = "Your IP: %s" % "  or  ".join(addresses)
	if not Flow.discoverable:
		text += "\nAutomatic search is blocked here. Others can join by IP."
	elif Net.roster.size() < 2:
		text += "\nWaiting for players, or add a bot."
	return text


func _add_player(player: PlayerInfo) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"RowPanel"
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	panel.add_child(row)
	var swatch: ColorRect = ColorRect.new()
	swatch.color = player.look.tag_color()
	swatch.custom_minimum_size = Vector2(10.0, 28.0)
	row.add_child(swatch)
	var you: String = " (you)" if player.id == Net.my_id() else ""
	var title: Label = add_label(player.name + you, false, row)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var tag: Label = add_label("", true, row)
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	tag.size_flags_horizontal = SIZE_SHRINK_END
	if player.is_bot():
		tag.text = "Bot"
	elif player.is_host():
		tag.text = "Host"
	else:
		tag.text = "Ready" if player.ready else "Not ready"


func _on_main_pressed() -> void:
	if Net.is_host():
		Net.start_match()
	else:
		Net.set_ready(not (Net.roster[Net.my_id()] as PlayerInfo).ready)
