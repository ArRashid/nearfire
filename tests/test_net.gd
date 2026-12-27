extends TestCase
## Several Net nodes in one process, talking over real local sockets.

const PORT: int = 24610
const NET: GDScript = preload("res://network/net.gd")

var _branches: Array[Node] = []


func _make_net() -> Node:
	var branch: Node = Node.new()
	tree.root.add_child(branch)
	tree.set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var net: Node = NET.new()
	net.name = "Net"
	branch.add_child(net)
	_branches.append(branch)
	return net


func _join(host: Node, player_name: String) -> Node:
	var client: Node = _make_net()
	client.join_game("127.0.0.1", player_name, PORT)
	await until(func() -> bool: return client.state == client.State.LOBBY, player_name + " joins")
	equal(client.roster.size(), host.roster.size(), "same roster size")
	return client


func after_each() -> void:
	for branch: Node in _branches:
		branch.get_node("Net").leave()
	await tree.process_frame
	for branch: Node in _branches:
		tree.set_multiplayer(null, branch.get_path())
		branch.free()


func test_join_ready_and_start() -> void:
	var host: Node = _make_net()
	equal(host.host_game("Host", PORT), OK, "host opens")
	check(not host.can_start(), "cannot start alone")
	var client: Node = await _join(host, "  Ann\n ")
	var id: int = client.my_id()
	equal(host.roster[id].name, "Ann", "name is cleaned by the host")
	check(not host.can_start(), "waits for ready")
	client.set_ready(true)
	await until(func() -> bool: return host.can_start(), "ready reaches host")
	host.start_match()
	await until(func() -> bool: return client.state == client.State.LOADING, "client loads")
	host.notify_loaded()
	await tree.create_timer(0.2).timeout
	equal(host.state, host.State.LOADING, "host waits for the slow client")
	client.notify_loaded()
	await until(func() -> bool: return client.state == client.State.PLAYING, "match begins")
	host.return_to_lobby()
	await until(func() -> bool: return client.state == client.State.LOBBY, "back to lobby")
	await until(func() -> bool: return not client.roster[id].ready, "ready is reset")


func test_snapshots_and_ownership() -> void:
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	host.set_bot_count(1)
	var ann: Node = await _join(host, "Ann")
	var bob: Node = await _join(host, "Bob")
	for client: Node in [ann, bob]:
		client.set_ready(true)
	await until(func() -> bool: return host.can_start(), "all ready")
	host.start_match()
	await until(func() -> bool: return ann.state == ann.State.LOADING \
			and bob.state == bob.State.LOADING, "all loading")
	for net: Node in [host, ann, bob]:
		net.notify_loaded()
	await until(func() -> bool: return ann.state == ann.State.PLAYING \
			and bob.state == bob.State.PLAYING, "all playing")
	var seen: Dictionary = {}
	bob.snapshot_received.connect(func(_tick: int, ids: PackedInt32Array,
			values: PackedFloat32Array) -> void:
		for i: int in ids.size():
			seen[ids[i]] = values[i * NetConfig.STATE_SIZE])
	host.publish_state(1, PackedFloat32Array([1, 0, 0, 0, 0, 1, 0]))
	host.publish_state(-1, PackedFloat32Array([2, 0, 0, 0, 0, 1, 0]))
	ann.publish_state(-1, PackedFloat32Array([3, 0, 0, 0, 0, 1, 0]))
	await until(func() -> bool: return seen.size() == 3, "bob sees host, bot and ann")
	equal(seen.get(-1), 2.0, "a client cannot move a bot")
	equal(seen.get(ann.my_id()), 3.0, "ann's state counts as ann's")
	ann.publish_state(0, PackedFloat32Array([NAN, 0, 0, 0, 0, 1, 0]))
	ann.publish_state(0, PackedFloat32Array([5]))
	await tree.create_timer(0.3).timeout
	equal(seen.get(ann.my_id()), 3.0, "bad packets are ignored")
	var ann_id: int = ann.my_id()
	var asked: Array = []
	var told: Array = []
	host.action_requested.connect(func(id: int, action: Array) -> void: asked.append([id, action]))
	bob.event_received.connect(func(event: Array) -> void: told.append(event))
	ann.send_event([9]) # Only the host may announce events.
	ann.send_action([1, 2, 3, 4, 5, 6]) # Too long.
	ann.send_action([7])
	host.send_event([8])
	await until(func() -> bool: return asked.size() > 0 and told.size() > 0, "messages arrive")
	equal(asked, [[ann_id, [7]]], "host learns who asked")
	equal(told, [[8]], "only the host's event arrives")
	ann.leave()
	await until(func() -> bool: return not bob.roster.has(ann_id), "bob learns that ann left")


func test_second_address_is_tried() -> void:
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	var client: Node = _make_net()
	client.join_any(["127.0.0.9", "127.0.0.1"], "Ann", PORT + 5) # Nobody is there.
	client._join_port = PORT
	await until(func() -> bool: return client.state == client.State.LOBBY, "second address works",
			NetConfig.JOIN_TIMEOUT + 3.0)


func test_leaving_while_loading_does_not_block_others() -> void:
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	var ann: Node = await _join(host, "Ann")
	ann.set_ready(true)
	await until(func() -> bool: return host.can_start(), "ready")
	host.start_match()
	host.notify_loaded()
	ann.leave()
	await until(func() -> bool: return host.state == host.State.PLAYING, "host starts anyway")


func test_rejections() -> void:
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	host.set_bot_count(1)
	host.start_match()
	var reasons: Array[String] = []
	var late: Node = _make_net()
	late.session_ended.connect(func(reason: String) -> void: reasons.append(reason))
	late.join_game("127.0.0.1", "Late", PORT)
	await until(func() -> bool: return reasons.size() == 1, "late player is told why")
	equal(reasons, ["A match is already running."], "reason")
	equal(late.state, late.State.OFFLINE, "late player is offline")
	equal(host.roster.size(), 2, "late player never entered the roster")


func test_people_replace_bots_and_full_lobby() -> void:
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	host.set_bot_count(99)
	equal(host.roster.size(), NetConfig.MAX_PLAYERS, "bots fill the lobby")
	for i: int in NetConfig.MAX_PLAYERS - 1:
		await _join(host, "P%d" % i)
	equal(host.bots().size(), 0, "people replaced every bot")
	var slots: Dictionary = {}
	for player: PlayerInfo in host.roster.values():
		slots[player.slot] = true
	equal(slots.size(), NetConfig.MAX_PLAYERS, "colours are unique")
	var reasons: Array[String] = []
	var extra: Node = _make_net()
	extra.session_ended.connect(func(reason: String) -> void: reasons.append(reason))
	extra.join_game("127.0.0.1", "Extra", PORT)
	await until(func() -> bool: return reasons.size() == 1, "ninth player is refused")
	equal(reasons, ["The lobby is full."], "reason")


func test_host_closing_and_no_host() -> void:
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	var ann: Node = await _join(host, "Ann")
	var reasons: Array[String] = []
	ann.session_ended.connect(func(reason: String) -> void: reasons.append(reason))
	host.leave()
	await until(func() -> bool: return reasons.size() == 1, "client hears the host leave")
	equal(reasons, ["The host left, or the connection was lost."], "reason")
	ann.join_game("127.0.0.1", "Ann", PORT)
	await until(func() -> bool: return reasons.size() == 2, "missing host is reported",
			NetConfig.JOIN_TIMEOUT + 2.0)
	equal(ann.state, ann.State.OFFLINE, "offline after a failed join")


func test_mode_reaches_clients() -> void:
	const OTHER: StringName = &"other"
	GameModes._modes[OTHER] = FreeForAll
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	var ann: Node = await _join(host, "Ann")
	equal(ann.mode_id, GameModes.DEFAULT, "mode on joining")
	host.set_mode(&"nonsense")
	equal(host.mode_id, GameModes.DEFAULT, "unknown mode is refused")
	ann.set_mode(OTHER)
	equal(ann.mode_id, GameModes.DEFAULT, "a client cannot choose")
	host.set_mode(OTHER)
	await until(func() -> bool: return ann.mode_id == OTHER, "change arrives")
	equal(ann.minutes, 0, "usual length")
	host.set_minutes(7)
	equal(host.minutes, 0, "a length that is not offered is refused")
	ann.set_minutes(20)
	equal(ann.minutes, 0, "a client cannot choose the length")
	host.set_minutes(20)
	await until(func() -> bool: return ann.minutes == 20, "length arrives")
	host.start_match()
	equal(host.state, host.State.LOBBY, "still waiting for ready")
	var reasons: Array[String] = []
	ann.session_ended.connect(func(reason: String) -> void: reasons.append(reason))
	ann._receive_roster([], &"from_the_future", GameMaps.DEFAULT, 0)
	await until(func() -> bool: return reasons.size() == 1, "a mode this version lacks is explained")
	GameModes._modes.erase(OTHER)


## A phone that shows a call, or Wi-Fi with a gap, is silent for a while. Nobody may lose their match.
func test_a_long_gap_does_not_end_the_match() -> void:
	const GAP: float = 9.0
	var host: Node = _make_net()
	host.host_game("Host", PORT)
	var wifi: BadWifi = BadWifi.new()
	tree.root.add_child(wifi)
	wifi.open(PORT + 1, PORT)
	var ann: Node = _make_net()
	ann.join_game("127.0.0.1", "Ann", PORT + 1)
	await until(func() -> bool: return ann.state == ann.State.LOBBY, "ann joins")
	ann.set_ready(true)
	await until(func() -> bool: return host.can_start(), "ready")
	host.start_match()
	await until(func() -> bool: return ann.state == ann.State.LOADING, "loading")
	host.notify_loaded()
	ann.notify_loaded()
	await until(func() -> bool: return ann.state == ann.State.PLAYING, "playing")
	host.publish_state(1, PackedFloat32Array([1, 0, 0, 0, 0, 1, 0]))
	var reasons: Array[String] = []
	ann.session_ended.connect(func(reason: String) -> void: reasons.append(reason))
	var told: Array = []
	ann.event_received.connect(func(event: Array) -> void: told.append(event))
	wifi.broken = true
	host.send_event([1])
	host.send_event([2])
	await tree.create_timer(GAP).timeout
	equal(reasons, [], "ann stays")
	equal(host.roster.size(), 2, "the host keeps ann")
	wifi.broken = false
	var start: int = Time.get_ticks_msec()
	var news: Array[int] = [0]
	ann.snapshot_received.connect(func(_tick: int, _ids: PackedInt32Array, _values: PackedFloat32Array) -> void:
		news[0] += 1)
	await until(func() -> bool: return news[0] > 0, "positions come back")
	await until(func() -> bool: return told.size() == 2, "news from the gap arrive")
	check(Time.get_ticks_msec() - start < 2500, "soon: %d ms" % (Time.get_ticks_msec() - start))
	var asked: Array = []
	host.action_requested.connect(func(_id: int, action: Array) -> void: asked.append(action))
	ann.send_action([5])
	await until(func() -> bool: return asked == [[5]], "ann can act again", 1.0)
	host.send_event([3])
	await tree.create_timer(GAP).timeout # The repeats of ENet arrive as well.
	equal(told, [[1], [2], [3]], "everything once and in order")
	wifi.queue_free()


func test_discovery_answer_includes_the_match_length() -> void:
	var host: Node = _make_net()
	check(host.host_game("Host", PORT) == OK, "host opens")
	host.set_minutes(15)
	var responder: Node = LanResponder.new()
	responder.net = host
	var body: Dictionary = responder._describe()
	check(body is Dictionary, "a dictionary")
	equal(body["minutes"], 15, "the answer carries the length")
	equal(body["mode"], String(host.mode_id), "and the mode")
	responder.queue_free()
