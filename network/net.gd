extends Node
## Session, roster and match lifecycle. Host-authoritative star over ENet:
## clients only ever talk to the host, and only the host changes the roster.
## Knows nothing about scenes or UI; Flow and the screens listen to its signals.

signal roster_changed
signal joined
signal session_ended(reason: String)
signal match_loading
signal match_started(order: PackedInt32Array)
signal lobby_returned
signal player_left(id: int)
signal snapshot_received(tick: int, ids: PackedInt32Array, states: PackedFloat32Array)
## Host only: something a player wants to do. Not checked yet; the Referee decides.
signal action_requested(id: int, action: Array)
## Every device: something the host decided.
signal event_received(event: Array)

## Host only: the events sent to one client that it has not confirmed. ENet repeats lost messages
## less and less often, so after a gap it would need as long again. A client that comes back asks
## for what it missed, and gets it on the other lane, where nothing old blocks the way.
class Mail:
	var confirmed: int = 0
	var waiting: Array[Array] = []
	var other_lane: bool = false
	var repeated_at: int = 0

	func newest() -> int:
		return confirmed + waiting.size()

	func confirm(number: int) -> void:
		if number > confirmed and number <= newest():
			waiting = waiting.slice(number - confirmed)
			confirmed = number


enum State { OFFLINE, JOINING, LOBBY, LOADING, PLAYING }

var state: State = State.OFFLINE
var solo: bool = false
var roster: Dictionary[int, PlayerInfo] = {}
## The host chooses; clients learn it together with the roster.
var mode_id: StringName = GameModes.DEFAULT
var map_id: StringName = GameMaps.DEFAULT
## Length of the match, 0 for the usual one of the mode.
var minutes: int = 0
## Host-unique token. Discovery uses it to merge replies from several interfaces.
var session_token: int = 0

## Host only. Set by the Referee: (id, state) -> bool, false for an impossible move.
var state_check: Callable

var _join_name: String = ""
## Other addresses of the same host, tried when one does not answer.
var _other_addresses: PackedStringArray = []
var _join_port: int = 0
var _reached_host: bool = false
var _loaded: Dictionary[int, bool] = {}
var _states: Dictionary[int, PackedFloat32Array] = {}
var _tick: int = 0
var _mail: Dictionary[int, Mail] = {}
## Client only: number of the last event, since when newer ones are missing (0 when none is), when
## the host was last heard and asked, and the lane for actions.
var _heard: int = 0
var _behind_since: int = 0
var _last_news: int = 0
var _asked_at: int = 0
var _other_lane: bool = false
var _snapshot_clock: float = 0.0
## Goes up on every session change, so timers from an old session do nothing.
var _epoch: int = 0


func _ready() -> void:
	# Clients must not reach each other directly; everything passes the host's checks.
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_end_session.bind("Could not reach the host."))
	multiplayer.server_disconnected.connect(_end_session.bind("The host left, or the connection was lost."))


func _physics_process(delta: float) -> void:
	if state != State.PLAYING or not is_host():
		return
	_snapshot_clock += delta
	if _snapshot_clock >= NetConfig.SNAPSHOT_INTERVAL:
		_snapshot_clock = fmod(_snapshot_clock, NetConfig.SNAPSHOT_INTERVAL)
		_send_snapshot()


# --- Session ---------------------------------------------------------------

func is_host() -> bool:
	return state != State.OFFLINE and state != State.JOINING and multiplayer.is_server()


## Milliseconds to the host and back; 0 on the host.
func ping() -> int:
	var peer: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or state == State.JOINING or multiplayer.is_server():
		return 0
	return int(peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func my_id() -> int:
	return multiplayer.get_unique_id()


func host_game(player_name: String, port: int = NetConfig.GAME_PORT) -> Error:
	leave()
	WifiLink.hold()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: Error = peer.create_server(
			port, NetConfig.MAX_PLAYERS - 1 + NetConfig.SPARE_CONNECTIONS)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	_open_lobby(player_name)
	return OK


func start_solo(player_name: String, bots: int, mode: StringName = GameModes.DEFAULT,
		map: StringName = GameMaps.DEFAULT, length: int = 0) -> void:
	leave()
	solo = true
	_open_lobby(player_name)
	set_mode(mode)
	set_map(map)
	set_minutes(length)
	set_bot_count(bots)
	start_match()


func join_game(address: String, player_name: String, port: int = NetConfig.GAME_PORT) -> Error:
	leave()
	WifiLink.hold()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: Error = peer.create_client(address, port)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	_join_name = player_name
	_join_port = port
	state = State.JOINING
	_after(NetConfig.JOIN_TIMEOUT, func() -> void:
		if state == State.JOINING:
			_end_session("The host did not answer."))
	return OK


## A host can have several addresses, for example Wi-Fi and mobile data.
func join_any(addresses: PackedStringArray, player_name: String, port: int) -> void:
	var error: Error = join_game(addresses[0], player_name, port)
	_other_addresses = addresses.slice(1)
	if error != OK:
		state = State.JOINING
		_end_session("Could not start the connection.")


func leave() -> void:
	_epoch += 1
	_other_addresses = []
	_reached_host = false
	var old_peer: MultiplayerPeer = multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if old_peer is ENetMultiplayerPeer:
		old_peer.close()
	WifiLink.release()
	state = State.OFFLINE
	solo = false
	mode_id = GameModes.DEFAULT
	map_id = GameMaps.DEFAULT
	minutes = 0
	roster.clear()
	_loaded.clear()
	_states.clear()
	_forget_events()


func _open_lobby(player_name: String) -> void:
	session_token = randi()
	state = State.LOBBY
	roster[1] = PlayerInfo.create(1, player_name, 0, true, Settings.look())
	roster_changed.emit()


func _end_session(reason: String) -> void:
	if state == State.OFFLINE:
		return
	# Deferred: this is often called from inside the peer's own poll.
	_finish_session.call_deferred(reason, _epoch)


func _finish_session(reason: String, epoch: int) -> void:
	if epoch != _epoch:
		return
	if state == State.JOINING and not _reached_host and not _other_addresses.is_empty():
		join_any(_other_addresses, _join_name, _join_port)
	else:
		leave()
		session_ended.emit(reason)


func _after(seconds: float, action: Callable) -> void:
	var epoch: int = _epoch
	await get_tree().create_timer(seconds).timeout
	if epoch == _epoch:
		action.call()


# --- Roster ----------------------------------------------------------------

func humans() -> Array[PlayerInfo]:
	return roster.values().filter(func(p: PlayerInfo) -> bool: return not p.is_bot())


func bots() -> Array[PlayerInfo]:
	return roster.values().filter(func(p: PlayerInfo) -> bool: return p.is_bot())


func can_start() -> bool:
	return is_host() and state == State.LOBBY \
			and roster.size() >= GameModes.create(mode_id).min_players \
			and humans().all(func(p: PlayerInfo) -> bool: return p.ready)


func set_mode(id: StringName) -> void:
	if is_host() and state == State.LOBBY and GameModes.has(id):
		mode_id = id
		if not GameMaps.fits(map_id, mode_id):
			map_id = GameMaps.for_mode(mode_id)[0]
		_share_roster()


## A map that the mode cannot be played on is refused.
func set_map(id: StringName) -> void:
	if is_host() and state == State.LOBBY and GameMaps.fits(id, mode_id):
		map_id = id
		_share_roster()


func set_minutes(length: int) -> void:
	if is_host() and state == State.LOBBY and GameModes.is_length(length):
		minutes = length
		_share_roster()


func set_bot_count(count: int) -> void:
	if not is_host() or state != State.LOBBY:
		return
	count = clampi(count, 0, NetConfig.MAX_PLAYERS - humans().size())
	while bots().size() > count:
		roster.erase(bots().back().id)
	while bots().size() < count:
		var id: int = -1
		while roster.has(id):
			id -= 1
		roster[id] = PlayerInfo.create(id, NetConfig.BOT_NAMES[-id - 1], _free_slot(), true)
	_share_roster()


func set_ready(is_ready: bool) -> void:
	if state == State.LOBBY and not is_host():
		_request_ready.rpc_id(1, is_ready)


func _free_slot() -> int:
	var used: Array = roster.values().map(func(p: PlayerInfo) -> int: return p.slot)
	for slot: int in NetConfig.MAX_PLAYERS:
		if not used.has(slot):
			return slot
	return 0


## Everybody has another colour. People keep the one they chose, whoever came first.
func _settle_colors() -> void:
	var taken: Array[int] = []
	for player: PlayerInfo in humans() + bots():
		while taken.has(player.look.color):
			player.look.color = (player.look.color + 1) % PlayerLook.COLORS.size()
		taken.append(player.look.color)


func _share_roster() -> void:
	_settle_colors()
	var rows: Array = roster.values().map(func(p: PlayerInfo) -> Array: return p.to_row())
	for id: int in _client_ids():
		_receive_roster.rpc_id(id, rows, mode_id, map_id, minutes)
	roster_changed.emit()


func _client_ids() -> Array[int]:
	return roster.keys().filter(func(id: int) -> bool: return id > 1)


func _reject(id: int, reason: String) -> void:
	_receive_rejection.rpc_id(id, reason)
	# Give the message time to arrive before the connection drops.
	_after(0.5, _drop.bind(id))


func _drop(id: int) -> void:
	if multiplayer.get_peers().has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)


func _on_peer_connected(id: int) -> void:
	_be_patient(id)
	if multiplayer.is_server():
		_after(NetConfig.REGISTER_TIMEOUT, func() -> void:
			if not roster.has(id):
				_drop(id))


## Both sides need this, because each one decides for itself when the other is gone.
func _be_patient(id: int) -> void:
	var enet: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var peer: ENetPacketPeer = enet.get_peer(id) if enet else null
	if peer:
		var limit: int = int(NetConfig.PATIENCE * 1000.0)
		peer.set_timeout(0, limit, limit)
		# ENet throws positions away while the delay changes. On Wi-Fi it always does.
		peer.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)


func _on_connected_to_server() -> void:
	_reached_host = true
	_register.rpc_id(1, NetConfig.PROTOCOL, _join_name, Settings.look().to_row())


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or not roster.has(id):
		return
	roster.erase(id)
	_states.erase(id)
	_mail.erase(id)
	for other: int in _client_ids():
		_receive_player_left.rpc_id(other, id)
	player_left.emit(id)
	_share_roster()
	_check_all_loaded()


## The look has a default, so that a player with an older version still gets a clear answer.
@rpc("any_peer", "call_remote", "reliable")
func _register(protocol: int, player_name: String, look: PackedInt32Array = []) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or roster.has(id):
		return
	if protocol != NetConfig.PROTOCOL:
		_reject(id, "Different game version. Install the same version on both devices.")
	elif state != State.LOBBY:
		_reject(id, "A match is already running.")
	elif humans().size() >= NetConfig.MAX_PLAYERS:
		_reject(id, "The lobby is full.")
	else:
		if roster.size() >= NetConfig.MAX_PLAYERS:
			roster.erase(bots().back().id) # People take priority over bots.
		roster[id] = PlayerInfo.create(id, player_name, _free_slot(), false, PlayerLook.from_row(look))
		_share_roster()


@rpc("any_peer", "call_remote", "reliable")
func _request_ready(is_ready: bool) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if is_host() and state == State.LOBBY and roster.has(id):
		roster[id].ready = is_ready
		_share_roster()


@rpc("authority", "call_remote", "reliable")
func _receive_rejection(reason: String) -> void:
	_end_session(reason)


@rpc("authority", "call_remote", "reliable")
func _receive_roster(rows: Array, mode: StringName, map: StringName, length: int) -> void:
	if not GameModes.has(mode) or not GameModes.is_length(length) or not GameMaps.fits(map, mode):
		_end_session("This match needs a newer version of the game.")
		return
	mode_id = mode
	map_id = map
	minutes = length
	roster.clear()
	for row: Variant in rows:
		var info: PlayerInfo = PlayerInfo.from_row(row) if row is Array else null
		if info:
			roster[info.id] = info
	if state == State.JOINING:
		state = State.LOBBY
		joined.emit()
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_player_left(id: int) -> void:
	roster.erase(id)
	player_left.emit(id)


# --- Match -----------------------------------------------------------------

func start_match() -> void:
	if not can_start():
		return
	for id: int in _client_ids():
		_receive_load.rpc_id(id)
	_loaded.clear()
	_states.clear()
	_receive_load()
	_after(NetConfig.LOAD_TIMEOUT, _drop_slow_loaders)


## Every device calls this once its arena is ready.
func notify_loaded() -> void:
	if is_host():
		_loaded[1] = true
		_check_all_loaded()
	elif state == State.LOADING:
		_request_loaded.rpc_id(1)


## Host only: bring everyone back to the lobby.
func return_to_lobby() -> void:
	if not is_host() or solo:
		return
	for id: int in _client_ids():
		roster[id].ready = false
		_receive_lobby.rpc_id(id)
	_receive_lobby()
	_share_roster()


## Report a character this device simulates: its own player, or a bot on the host.
func publish_state(id: int, values: PackedFloat32Array) -> void:
	if state != State.PLAYING:
		return
	if is_host():
		_states[id] = values
	else:
		_request_state.rpc_id(1, values)


## Ask the host to do something for this device's own player.
func send_action(action: Array) -> void:
	if state != State.PLAYING:
		return
	if is_host():
		action_requested.emit(1, action)
	elif _other_lane:
		_request_action_again.rpc_id(1, action)
	else:
		_request_action.rpc_id(1, action)


## Host only: tell every device what happened.
func send_event(event: Array) -> void:
	if not is_host() or state != State.PLAYING:
		return
	for id: int in _client_ids():
		_post(id, event)
	event_received.emit(event)


## Host only: tell one player something the others do not need to know.
func send_event_to(id: int, event: Array) -> void:
	if not is_host() or state != State.PLAYING:
		return
	if id == 1:
		event_received.emit(event)
	elif roster.has(id):
		_post(id, event)


func _post(id: int, event: Array) -> void:
	var mail: Mail = _mail.get_or_add(id, Mail.new())
	if mail.waiting.size() >= NetConfig.MAX_WAITING_EVENTS: # Never confirmed anything.
		_drop(id)
		return
	mail.waiting.append(event)
	_hand_over(id, mail, mail.newest())


func _hand_over(id: int, mail: Mail, number: int) -> void:
	var event: Array = mail.waiting[number - mail.confirmed - 1]
	if mail.other_lane:
		_receive_event_again.rpc_id(id, number, event)
	else:
		_receive_event.rpc_id(id, number, event)


func _forget_events() -> void:
	_mail.clear()
	_heard = 0
	_behind_since = 0
	_last_news = 0
	_other_lane = false


func _check_all_loaded() -> void:
	if state != State.LOADING or not is_host():
		return
	for player: PlayerInfo in humans():
		if not _loaded.has(player.id):
			return
	var order: PackedInt32Array = PackedInt32Array(roster.keys())
	for id: int in _client_ids():
		_receive_begin.rpc_id(id, order)
	_receive_begin(order)


func _drop_slow_loaders() -> void:
	if state != State.LOADING:
		return
	for id: int in _client_ids():
		if not _loaded.has(id):
			_reject(id, "Loading took too long.")


func _send_snapshot() -> void:
	var ids: PackedInt32Array = PackedInt32Array(_states.keys())
	var values: PackedFloat32Array = []
	for id: int in ids:
		values.append_array(_states[id])
	_tick += 1
	for id: int in _client_ids():
		_receive_snapshot.rpc_id(id, _tick, ids, values, _mail[id].newest() if _mail.has(id) else 0)
	snapshot_received.emit(_tick, ids, values)


@rpc("authority", "call_remote", "reliable")
func _receive_load() -> void:
	state = State.LOADING
	match_loading.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_loaded() -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if is_host() and roster.has(id):
		_loaded[id] = true
		_check_all_loaded()


@rpc("authority", "call_remote", "reliable")
func _receive_begin(order: PackedInt32Array) -> void:
	_forget_events()
	state = State.PLAYING
	match_started.emit(order)


@rpc("authority", "call_remote", "reliable")
func _receive_lobby() -> void:
	state = State.LOBBY
	lobby_returned.emit()


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _request_state(values: PackedFloat32Array) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	# The sender id decides whose state this is, so nobody can move another player.
	if is_host() and state == State.PLAYING and roster.has(id) and NetConfig.is_valid_state(values) \
			and (not state_check.is_valid() or state_check.call(id, values)):
		_states[id] = values


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_snapshot(tick: int, ids: PackedInt32Array, states: PackedFloat32Array, newest: int) -> void:
	if state == State.PLAYING and states.size() == ids.size() * NetConfig.STATE_SIZE:
		_check_events(newest)
		snapshot_received.emit(tick, ids, states)


## Client only: newest is the number of the last event the host sent.
func _check_events(newest: int) -> void:
	var now: int = Time.get_ticks_msec()
	if _last_news > 0 and now - _last_news > NetConfig.GAP:
		_other_lane = not _other_lane # Old actions may block the lane for a long time.
	_last_news = now
	if newest <= _heard:
		_behind_since = 0
	elif _behind_since == 0:
		_behind_since = now
	var missing: bool = _behind_since > 0 and now - _behind_since > NetConfig.GAP / 2
	if now - _asked_at > NetConfig.GAP:
		_asked_at = now
		_confirm_events.rpc_id(1, _heard, missing)


@rpc("any_peer", "call_remote", "unreliable")
func _confirm_events(number: int, missing: bool) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if not is_host() or state != State.PLAYING or not roster.has(id) or not _mail.has(id):
		return
	var mail: Mail = _mail[id]
	mail.confirm(number)
	var now: int = Time.get_ticks_msec()
	if missing and number == mail.confirmed and now - mail.repeated_at > NetConfig.GAP / 2:
		mail.repeated_at = now
		mail.other_lane = not mail.other_lane
		for next: int in range(mail.confirmed + 1, mail.newest() + 1):
			_hand_over(id, mail, next)


@rpc("any_peer", "call_remote", "reliable")
func _request_action(action: Array) -> void:
	_take_action(action)


@rpc("any_peer", "call_remote", "reliable", 1)
func _request_action_again(action: Array) -> void:
	_take_action(action)


func _take_action(action: Array) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if is_host() and state == State.PLAYING and roster.has(id) \
			and not action.is_empty() and action.size() <= NetConfig.MAX_ACTION_SIZE:
		action_requested.emit(id, action)


@rpc("authority", "call_remote", "reliable")
func _receive_event(number: int, event: Array) -> void:
	_take_event(number, event)


@rpc("authority", "call_remote", "reliable", 1)
func _receive_event_again(number: int, event: Array) -> void:
	_take_event(number, event)


## Everything arrives once and in order, whatever lane it came on.
func _take_event(number: int, event: Array) -> void:
	if state == State.PLAYING and number == _heard + 1:
		_heard = number
		event_received.emit(event)
