class_name LanScanner
extends Node
## Finds hosts on the local network. Only the host ever answers, by unicast.
##
## Many Android phones and routers drop UDP broadcast, so besides broadcasting this
## also asks every address of the local /24 directly. That works on a normal router
## and on a phone hotspot, and needs no Android multicast lock.

signal hosts_changed

const QUERY_INTERVAL: float = 1.5
const SWEEP_EVERY_QUERIES: int = 3
const SENDS_PER_FRAME: int = 24
const HOST_EXPIRY: float = 5.0
const MAX_HOSTS: int = 32

## token -> { address, host, players, max, open, protocol, mode, seen }
var hosts: Dictionary[int, Dictionary] = {}

var _socket: PacketPeerUDP = PacketPeerUDP.new()
var _port: int = NetConfig.DISCOVERY_PORT
var _queue: PackedStringArray = []
var _clock: float = QUERY_INTERVAL
var _queries: int = 0


func open(port: int = NetConfig.DISCOVERY_PORT) -> Error:
	_port = port
	WifiLink.hold()
	_socket.set_broadcast_enabled(true)
	return _socket.bind(0, "0.0.0.0")


func _process(delta: float) -> void:
	if not _socket.is_bound():
		return
	_clock += delta
	if _clock >= QUERY_INTERVAL:
		_clock = 0.0
		_queue_queries()
	_send_some()
	_read_replies()
	_expire(Time.get_ticks_msec())


func _exit_tree() -> void:
	_socket.close()
	if Net.state == Net.State.OFFLINE:
		WifiLink.release()


## IPv4 addresses that belong to a home network, so other devices can use them.
static func local_addresses() -> PackedStringArray:
	var found: PackedStringArray = []
	for address: String in IP.get_local_addresses():
		if is_private_ipv4(address) and not found.has(address):
			found.append(address)
	return found


static func is_private_ipv4(address: String) -> bool:
	var parts: PackedStringArray = address.split(".")
	if parts.size() != 4 or not address.is_valid_ip_address():
		return false
	return parts[0] == "10" or (parts[0] == "192" and parts[1] == "168") \
			or (parts[0] == "172" and int(parts[1]) >= 16 and int(parts[1]) <= 31)


static func subnet_targets(address: String) -> PackedStringArray:
	var prefix: String = address.substr(0, address.rfind(".") + 1)
	var targets: PackedStringArray = []
	for last: int in range(1, 255):
		targets.append(prefix + str(last))
	return targets


func _queue_queries() -> void:
	var targets: PackedStringArray = ["255.255.255.255", "127.0.0.1"]
	for token: int in hosts:
		targets.append(hosts[token]["address"])
	var sweep: bool = _queries % SWEEP_EVERY_QUERIES == 0
	_queries += 1
	for address: String in local_addresses():
		targets.append(address.substr(0, address.rfind(".") + 1) + "255")
		if sweep:
			targets.append_array(subnet_targets(address))
	# Replace what is left, so the queue cannot grow without limit.
	_queue = targets


func _send_some() -> void:
	var count: int = mini(SENDS_PER_FRAME, _queue.size())
	for i: int in count:
		_socket.set_dest_address(_queue[i], _port)
		# Unreachable addresses are expected during a sweep.
		_socket.put_packet(NetConfig.DISCOVERY_MAGIC.to_utf8_buffer())
	_queue = _queue.slice(count)


func _read_replies() -> void:
	while _socket.get_available_packet_count() > 0:
		var text: String = _socket.get_packet().get_string_from_utf8()
		if text.length() < 512:
			_add_reply(text, _socket.get_packet_ip())


func _add_reply(text: String, address: String) -> void:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var data: Dictionary = json.data
	if data.get("game") != NetConfig.DISCOVERY_MAGIC:
		return
	for key: String in ["protocol", "token", "players", "max"]:
		if not data.get(key) is float:
			return
	var token: int = int(data["token"])
	var known: Dictionary = hosts.get(token, {})
	if known.is_empty() and hosts.size() >= MAX_HOSTS:
		return
	var entry: Dictionary = {
		# Keep the first address that answered, so a card does not flicker between two.
		"address": known.get("address", address),
		"host": NetConfig.clean_name(str(data.get("host", ""))),
		"players": int(data["players"]),
		"max": int(data["max"]),
		"open": data.get("open") == true,
		"protocol": int(data["protocol"]),
		"mode": StringName(str(data.get("mode", ""))),
		"minutes": int(data.get("minutes", 0)),
	}
	var before: Dictionary = known.duplicate()
	before.erase("seen")
	hosts[token] = entry.merged({"seen": Time.get_ticks_msec()})
	if before != entry:
		hosts_changed.emit()


func _expire(now: int) -> void:
	for token: int in hosts.keys():
		if now - int(hosts[token]["seen"]) > HOST_EXPIRY * 1000.0:
			hosts.erase(token)
			hosts_changed.emit()
