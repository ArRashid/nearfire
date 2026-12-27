class_name Messages
## Array layouts sent through Net.send_action and Net.send_event.
## Bump NetConfig.PROTOCOL when one changes.

enum Action {
	FIRE, ## weapon, origin: Vector3, direction: Vector3, tick: int
	RELOAD, ## nothing
	USE_SLOT, ## weapon slot
	THROW, ## direction: Vector3
	PICK, ## loot id
	ARRANGE, ## WeaponState.Move, a, b
	HEAL, ## nothing
	DOOR, ## door index
	VEHICLE, ## vehicle index, or -1 to get out
	USE, ## nothing; the button that GameMode.offer() labelled
}

enum Event {
	SPAWN, ## id, spawn index
	SHOT, ## id, weapon, ends: PackedVector3Array, hits: PackedInt32Array with victim id (0 for
	## none) and HitZone (-1 when it does no harm) for every end
	HEALTH, ## id, health, attacker id (0 when healed), HitZone
	DIED, ## victim id, killer id, weapon
	WEAPON, ## id, weapon in hand, scope on it or WeaponState.EMPTY
	PICKUP, ## id, item taken
	PAD, ## pad index, available
	END, ## nothing
	THROWN, ## id, path: PackedVector3Array, evenly spaced over Referee.FUSE seconds
	BLAST, ## thrower id, position
	BAG, ## id, WeaponState.pack(); only sent to that player
	LOOT, ## loot id, item, position
	LOOT_GONE, ## loot id
	HEALING, ## id, started: bool
	DOOR, ## door index, open
	BARREL, ## barrel index, present
	VEHICLE, ## vehicle index, driver id or 0, position, yaw
	PLACE, ## id, position; the host refused an impossible move
	MODE, ## Array from Referee.tell(), for GameMode.on_told()
	CLOCK, ## seconds left in the match, tick when that was
	ROUND, ## nothing; everybody appears again after it
}
