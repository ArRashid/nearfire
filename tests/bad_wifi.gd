class_name BadWifi
extends Node
## Passes packets between one client and a host. Silent while `broken`, like a phone that shows
## a call, or Wi-Fi with a gap.

var broken: bool = false

var _front: PacketPeerUDP = PacketPeerUDP.new()
var _back: PacketPeerUDP = PacketPeerUDP.new()


func open(own_port: int, host_port: int) -> void:
	_front.bind(own_port, "127.0.0.1")
	_back.bind(0, "127.0.0.1")
	_back.set_dest_address("127.0.0.1", host_port)


func _process(_delta: float) -> void:
	while _front.get_available_packet_count() > 0:
		var packet: PackedByteArray = _front.get_packet()
		_front.set_dest_address(_front.get_packet_ip(), _front.get_packet_port())
		if not broken:
			_back.put_packet(packet)
	while _back.get_available_packet_count() > 0:
		var packet: PackedByteArray = _back.get_packet()
		if not broken:
			_front.put_packet(packet)
