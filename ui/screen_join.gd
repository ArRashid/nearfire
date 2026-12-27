class_name ScreenJoin
extends MenuScreen
## Lists hosts found on the network, with typing an address as the fallback.

var _scanner: LanScanner
var _list: VBoxContainer
var _status: Label
var _address: LineEdit
var _join_button: Button


func _ready() -> void:
	add_title("JOIN")
	_status = add_label("")
	_list = add_list()
	add_button("Scan QR code", func() -> void: navigate.emit(&"scan"), true)
	var row: HBoxContainer = add_row()
	_address = LineEdit.new()
	_address.placeholder_text = "Host IP address"
	_address.text = Settings.last_address
	_address.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	_address.max_length = 45
	_address.size_flags_horizontal = SIZE_EXPAND_FILL
	_address.text_submitted.connect(func(_text: String) -> void: _join_typed())
	row.add_child(_address)
	_join_button = add_button("Join IP", _join_typed, false, row)
	_join_button.size_flags_horizontal = SIZE_SHRINK_END
	add_button("Back", back, false, self, &"back")
	Net.joined.connect(func() -> void: navigate.emit(&"lobby"))
	visibility_changed.connect(_on_visibility_changed)


func enter() -> void:
	_stop_scan()
	_scanner = LanScanner.new()
	_scanner.hosts_changed.connect(_refresh)
	add_child(_scanner)
	if _scanner.open() != OK:
		message.emit("Search is unavailable. Type the host's IP address instead.")
	_refresh()


func back() -> void:
	Flow.leave()
	super.back()


func _on_visibility_changed() -> void:
	if not visible:
		_stop_scan()


func _stop_scan() -> void:
	if _scanner:
		_scanner.hosts_changed.disconnect(_refresh) # It still reads answers in this frame.
		_scanner.queue_free()
		_scanner = null


func _refresh() -> void:
	clear(_list)
	var joining: bool = Net.state == Net.State.JOINING
	_join_button.disabled = joining
	if joining:
		_status.text = "Connecting..."
	elif _scanner.hosts.is_empty():
		_status.text = "Searching for games on this network..."
	else:
		_status.text = "Tap a game to join."
	for host: Dictionary in _scanner.hosts.values():
		var note: String = "%d/%d" % [host["players"], host["max"]]
		if GameModes.has(host["mode"]):
			note = "%s   %s" % [GameModes.create(host["mode"]).title, note]
			if int(host.get("minutes", 0)) > 0:
				note += ", %d min" % int(host["minutes"])
		var usable: bool = true
		if host["protocol"] != NetConfig.PROTOCOL:
			note = "other version"
			usable = false
		elif not host["open"]:
			note = "in match"
			usable = false
		elif host["players"] >= host["max"]:
			note = "full"
			usable = false
		var button: Button = add_button("%s's game\n%s" % [host["host"], note],
				_join.bind(host["address"]), usable, _list)
		button.disabled = joining or not usable


func _join_typed() -> void:
	var address: String = _address.text.strip_edges()
	if not address.is_valid_ip_address():
		message.emit("That is not a valid IP address. Example: 192.168.1.20")
		return
	Settings.last_address = address
	Settings.save()
	_join(address)


func _join(address: String) -> void:
	if Net.join_game(address, Settings.player_name) != OK:
		message.emit("Could not start the connection.")
	_refresh()
