extends TestCase

const PORT: int = 24620
const DISCOVERY: int = 24621
const NET: GDScript = preload("res://network/net.gd")

var _nodes: Array[Node] = []
var _plain: Array[Node] = []


func _add(node: Node) -> Node:
	tree.root.add_child(node)
	_nodes.append(node)
	return node


func after_each() -> void:
	for node: Node in _nodes:
		if node is not LanScanner and node is not LanResponder:
			node.leave()
		node.queue_free()
	for node: Node in _plain:
		node.queue_free()
	await tree.process_frame


func test_finds_host_then_forgets_it() -> void:
	var net: Node = _add(NET.new())
	net.host_game("Ann", PORT)
	var responder: LanResponder = LanResponder.new()
	responder.net = net
	_add(responder)
	equal(responder.open(DISCOVERY), OK, "responder opens")
	var scanner: LanScanner = _add(LanScanner.new())
	equal(scanner.open(DISCOVERY), OK, "scanner opens")
	if not await until(func() -> bool: return scanner.hosts.size() == 1, "host is found"):
		return
	var host: Dictionary = scanner.hosts.values()[0]
	equal(host["host"], "Ann", "host name")
	equal(host["players"], 1, "player count")
	check(host["open"], "lobby is open")
	equal(host["mode"], GameModes.DEFAULT, "game mode")
	net.set_bot_count(1)
	net.start_match()
	await until(func() -> bool: return not scanner.hosts.values()[0]["open"], "match shows as running")
	responder.queue_free()
	_nodes.erase(responder)
	await until(func() -> bool: return scanner.hosts.is_empty(), "closed host disappears",
			LanScanner.HOST_EXPIRY + 3.0)


func test_ignores_garbage() -> void:
	var scanner: LanScanner = _add(LanScanner.new())
	for text: String in ["", "hello", "[]", "{}", '{"game":"nearfire"}',
			'{"game":"nearfire","protocol":"x","token":1,"players":1,"max":8}']:
		scanner._add_reply(text, "192.168.1.5")
	equal(scanner.hosts.size(), 0, "no host from bad replies")


func test_addresses() -> void:
	check(LanScanner.is_private_ipv4("192.168.43.1"), "hotspot address")
	check(LanScanner.is_private_ipv4("172.20.0.4"), "172.16/12")
	check(not LanScanner.is_private_ipv4("172.32.0.4"), "outside 172.16/12")
	check(not LanScanner.is_private_ipv4("8.8.8.8"), "public")
	check(not LanScanner.is_private_ipv4("fe80::1"), "IPv6")
	var targets: PackedStringArray = LanScanner.subnet_targets("10.1.2.77")
	equal(targets.size(), 254, "whole /24")
	equal(targets[0], "10.1.2.1", "first address")


func test_longest_name_fits_the_join_screen() -> void:
	var menu: Node = load("res://ui/menu.tscn").instantiate()
	_plain.append(menu)
	tree.root.add_child(menu)
	menu.show_screen(&"join")
	await tree.process_frame
	var screen: ScreenJoin = menu.screens[&"join"]
	var before: float = screen.size.x
	screen._scanner._add_reply(JSON.stringify({"game": NetConfig.DISCOVERY_MAGIC,
			"protocol": NetConfig.PROTOCOL, "token": 7, "host": "WWWWWWWWWWWWWW", "players": 1,
			"max": 8, "open": true, "mode": String(GameModes.DEFAULT)}), "192.168.1.5")
	await tree.process_frame
	var row: Button = null
	for button: Button in screen._list.get_children():
		if button.text.begins_with("WWWWWWWWWWWWWW"):
			row = button
	check(row != null and row.text.contains("Free for All"), "row shows name and mode")
	if row:
		check(row.get_combined_minimum_size().x <= screen.size.x, "row fits: %s in %s" % [
				row.get_combined_minimum_size().x, screen.size.x])
	equal(screen.size.x, before, "the panel does not grow")
