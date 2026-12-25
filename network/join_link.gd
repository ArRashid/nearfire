class_name JoinLink
extends RefCounted
## The text inside a join QR code: nearfire://join/<protocol>/<port>/<ip>,<ip>
## A scanned code comes from a stranger, so parse() accepts only what a host would write.

const PREFIX: String = "nearfire://join/"
const MAX_ADDRESSES: int = 3

var protocol: int = 0
var port: int = 0
var addresses: PackedStringArray = []


static func build(own_addresses: PackedStringArray, own_port: int = NetConfig.GAME_PORT) -> String:
	if own_addresses.is_empty():
		return ""
	return "%s%d/%d/%s" % [PREFIX, NetConfig.PROTOCOL, own_port,
			",".join(own_addresses.slice(0, MAX_ADDRESSES))]


## Returns null when this is not a Nearfire code.
static func parse(text: String) -> JoinLink:
	if not text.begins_with(PREFIX):
		return null
	var parts: PackedStringArray = text.trim_prefix(PREFIX).split("/")
	if parts.size() != 3 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return null
	var link: JoinLink = JoinLink.new()
	link.protocol = int(parts[0])
	link.port = int(parts[1])
	link.addresses = parts[2].split(",")
	if link.port < 1024 or link.port > 65535 or link.addresses.size() > MAX_ADDRESSES:
		return null
	for address: String in link.addresses:
		if not LanScanner.is_private_ipv4(address):
			return null
	return link


## Addresses in this device's own network first: a host can have several.
func ordered_for(own: PackedStringArray) -> PackedStringArray:
	var near: PackedStringArray = []
	var far: PackedStringArray = []
	for address: String in addresses:
		var prefix: String = address.substr(0, address.rfind(".") + 1)
		var same: bool = Array(own).any(func(mine: String) -> bool: return mine.begins_with(prefix))
		(near if same else far).append(address)
	return near + far
