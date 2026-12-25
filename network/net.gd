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

enum State { OFFLINE, JOINING, LOBBY, LOADING, PLAYING }

var state: State = State.OFFLINE
var solo: bool = false
var roster: Dictionary[int, PlayerInfo] = {}
## The host chooses; clients learn it together with the roster.
var mode_id: StringName = GameModes.DEFAULT
var map_id: StringName = GameMaps.DEFAULT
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
	multiplayer.server_disconnected.connect(_end_session.bind("The host closed the game."))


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
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: Error = peer.create_server(
			port, NetConfig.MAX_PLAYERS - 1 + NetConfig.SPARE_CONNECTIONS)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	_open_lobby(player_name)
	return OK


func start_solo(player_name: String, bots: int, mode: StringName = GameModes.DEFAULT,
		map: StringName = GameMaps.DEFAULT) -> void:
	leave()
	solo = true
	_open_lobby(player_name)
	set_mode(mode)
	set_map(map)
	set_bot_count(bots)
	start_match()


func join_game(address: String, player_name: String, port: int = NetConfig.GAME_PORT) -> Error:
	leave()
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
	state = State.OFFLINE
	solo = false
	mode_id = GameModes.DEFAULT
	map_id = GameMaps.DEFAULT
	roster.clear()
	_loaded.clear()
	_states.clear()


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
		_receive_roster.rpc_id(id, rows, mode_id, map_id)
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
	if multiplayer.is_server():
		_after(NetConfig.REGISTER_TIMEOUT, func() -> void:
			if not roster.has(id):
				_drop(id))


func _on_connected_to_server() -> void:
	_reached_host = true
	_register.rpc_id(1, NetConfig.PROTOCOL, _join_name, Settings.look().to_row())


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or not roster.has(id):
		return
	roster.erase(id)
	_states.erase(id)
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
func _receive_roster(rows: Array, mode: StringName, map: StringName) -> void:
	if not GameModes.has(mode) or not GameMaps.fits(map, mode):
		_end_session("This match needs a newer version of the game.")
		return
	mode_id = mode
	map_id = map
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
	else:
		_request_action.rpc_id(1, action)


## Host only: tell every device what happened.
func send_event(event: Array) -> void:
	if not is_host() or state != State.PLAYING:
		return
	for id: int in _client_ids():
		_receive_event.rpc_id(id, event)
	event_received.emit(event)


## Host only: tell one player something the others do not need to know.
func send_event_to(id: int, event: Array) -> void:
	if not is_host() or state != State.PLAYING:
		return
	if id == 1:
		event_received.emit(event)
	elif roster.has(id):
		_receive_event.rpc_id(id, event)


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
		_receive_snapshot.rpc_id(id, _tick, ids, values)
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
func _receive_snapshot(tick: int, ids: PackedInt32Array, states: PackedFloat32Array) -> void:
	if state == State.PLAYING and states.size() == ids.size() * NetConfig.STATE_SIZE:
		snapshot_received.emit(tick, ids, states)


@rpc("any_peer", "call_remote", "reliable")
func _request_action(action: Array) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if is_host() and state == State.PLAYING and roster.has(id) \
			and not action.is_empty() and action.size() <= NetConfig.MAX_ACTION_SIZE:
		action_requested.emit(id, action)


@rpc("authority", "call_remote", "reliable")
func _receive_event(event: Array) -> void:
	if state == State.PLAYING:
		event_received.emit(event)
