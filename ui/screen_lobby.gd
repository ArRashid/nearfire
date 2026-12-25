class_name ScreenLobby
extends MenuScreen

var _status: Label
var _list: VBoxContainer
var _mode: VBoxContainer
var _bots: HBoxContainer
var _level: Button
var _main_button: Button


func _ready() -> void:
	add_title("LOBBY")
	_status = add_label("")
	_list = add_list()
	_mode = add_match_choice(func() -> void:
		Net.set_mode(Settings.game_mode)
		Net.set_map(Settings.game_map), true)
	_bots = add_stepper("Bots", 0, 0, NetConfig.MAX_PLAYERS - 1, Net.set_bot_count)
	# In the same row as the number of bots, to leave room for the players.
	var level_row: HBoxContainer = add_bot_level()
	_level = level_row.get_child(1)
	_level.reparent(_bots)
	level_row.hide()
	var row: HBoxContainer = add_row()
	add_button("Leave", back, false, row, &"back").size_flags_stretch_ratio = 0.6
	_main_button = add_button("", _on_main_pressed, true, row, &"confirm")
	Net.roster_changed.connect(_refresh)


func enter() -> void:
	_refresh()


func back() -> void:
	Flow.leave()
	super.back()


func _refresh() -> void:
	if not is_visible_in_tree() or Net.state != Net.State.LOBBY:
		return
	var hosting: bool = Net.is_host()
	_mode.visible = hosting
	_bots.visible = hosting
	_level.visible = hosting and not Net.bots().is_empty()
	(_bots.get_meta(&"number") as Label).text = str(Net.bots().size())
	var mode: GameMode = GameModes.create(Net.mode_id)
	_status.text = "%s on %s: %s\n%s" % [mode.title, GameMaps.title(Net.map_id), mode.description(),
			_host_status() if hosting else "Waiting for the host to start."]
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
	_list.add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	panel.add_child(row)
	var swatch: ColorRect = ColorRect.new()
	swatch.color = player.look.tag_color()
	swatch.custom_minimum_size = Vector2(10.0, 28.0)
	row.add_child(swatch)
	var you: String = " (you)" if player.id == Net.my_id() else ""
	add_label(player.name + you, false, row)
	var tag: Label = add_label("", true, row)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
