class_name LanResponder
extends Node
## Runs on the host. Answers discovery queries with one small JSON packet.

const MAX_PACKETS_PER_FRAME: int = 32

var net: Node

var _socket: PacketPeerUDP = PacketPeerUDP.new()


func open(port: int = NetConfig.DISCOVERY_PORT) -> Error:
	return _socket.bind(port, "0.0.0.0")


func _process(_delta: float) -> void:
	if not _socket.is_bound():
		return
	for i: int in mini(_socket.get_available_packet_count(), MAX_PACKETS_PER_FRAME):
		var query: String = _socket.get_packet().get_string_from_utf8()
		if query == NetConfig.DISCOVERY_MAGIC and net.is_host():
			_socket.set_dest_address(_socket.get_packet_ip(), _socket.get_packet_port())
			_socket.put_packet(JSON.stringify(_describe()).to_utf8_buffer())


func _exit_tree() -> void:
	_socket.close()


func _describe() -> Dictionary:
	return {
		"game": NetConfig.DISCOVERY_MAGIC,
		"protocol": NetConfig.PROTOCOL,
		"token": net.session_token,
		"host": (net.roster[1] as PlayerInfo).name,
		"players": net.humans().size(),
		"max": NetConfig.MAX_PLAYERS,
		"open": net.state == net.State.LOBBY,
		"mode": String(net.mode_id),
		"minutes": net.minutes,
	}
