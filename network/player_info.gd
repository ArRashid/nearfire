class_name PlayerInfo
extends RefCounted
## One roster row. Humans use their peer id (host is 1); bots use negative ids.

var id: int = 0
var name: String = ""
var slot: int = 0
var ready: bool = false
var look: PlayerLook = PlayerLook.new()


func is_bot() -> bool:
	return id < 0


func is_host() -> bool:
	return id == 1


func to_row() -> Array:
	return [id, name, slot, ready, look.to_row()]


static func create(new_id: int, new_name: String, new_slot: int, is_ready: bool,
		new_look: PlayerLook = null) -> PlayerInfo:
	var info: PlayerInfo = PlayerInfo.new()
	info.id = new_id
	info.name = NetConfig.clean_name(new_name)
	info.slot = clampi(new_slot, 0, NetConfig.MAX_PLAYERS - 1)
	info.ready = is_ready
	info.look = new_look if new_look else PlayerLook.for_slot(info.slot)
	return info


static func from_row(row: Array) -> PlayerInfo:
	if row.size() != 5 or not (row[0] is int and row[1] is String and row[2] is int and row[3] is bool
			and row[4] is PackedInt32Array):
		return null
	return create(row[0], row[1], row[2], row[3], PlayerLook.from_row(row[4]))
