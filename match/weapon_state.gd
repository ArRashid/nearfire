class_name WeaponState
extends RefCounted
## Weapons, ammo and bag of one fighter. The player's device runs one for instant
## feedback; the host runs its own and that one counts.

## Arrange operations; a and b say what they apply to.
enum Move {
	ATTACH, ## bag index, weapon slot
	DETACH, ## weapon slot, part
	SWAP, ## nothing
	DROP_GUN, ## weapon slot
	DROP_PART, ## bag index
	DROP_MEDKIT, ## nothing
	DROP_GRENADE, ## nothing
}

const EMPTY: int = -1
## Two main weapons and the pistol, which cannot be lost and never runs out.
const PISTOL_SLOT: int = 2
const SWAP_TIME: float = 0.3
const START_MAGAZINES: int = 3
const MAX_MAGAZINES: int = 6
const MAX_MEDKITS: int = 3
const MAX_GRENADES: int = 3
const BAG_SIZE: int = 6
const MAX_BLOOM: float = 2.0
## Degrees per second, after a pause longer than the fastest weapon needs between shots.
const BLOOM_RECOVERY: float = 6.0
const BLOOM_PAUSE: float = 0.22

var slots: Array[int] = [Weapon.Id.RIFLE, EMPTY, Weapon.Id.PISTOL]
var slot: int = 0
var magazines: Array[int] = []
## Weapon.Id -> rounds not in the magazine
var reserve: Dictionary = {}
## Per weapon slot: Item.Part -> item
var parts: Array[Dictionary] = []
var bag: Array[int] = []
var medkits: int = 1
var grenades: int = 2
var reloading: bool = false
## Bots do not collect ammo.
var endless: bool = false
## Trigger pulls so far, so the player's device can tell which ones the host has counted.
var shots: int = 0

var _next_shot: float = 0.0
## Until then a weapon that was just taken in hand is still coming up.
var _swapped_at: float = 0.0
var _reload_done: float = 0.0
var _bloom: float = 0.0
var _bloom_at: float = 0.0


func _init() -> void:
	reset()


func reset() -> void:
	slots = [Weapon.Id.RIFLE, EMPTY, Weapon.Id.PISTOL]
	slot = 0
	parts = [{}, {}, {}]
	magazines = [Weapon.of(Weapon.Id.RIFLE).magazine, 0, Weapon.of(Weapon.Id.PISTOL).magazine]
	reserve = {Weapon.Id.RIFLE: Weapon.of(Weapon.Id.RIFLE).magazine * START_MAGAZINES}
	bag = []
	medkits = 1
	grenades = 2
	reloading = false
	shots = 0 # The host starts every life at 0 as well; see unpack().
	_next_shot = 0.0
	_swapped_at = 0.0
	_reload_done = 0.0
	_bloom = 0.0
	_bloom_at = 0.0


## Only the pistol is left.
func strip() -> void:
	slots = [EMPTY, EMPTY, Weapon.Id.PISTOL]
	slot = PISTOL_SLOT
	magazines[0] = 0
	reserve = {}
	medkits = 0
	grenades = 0


func current() -> int:
	return slots[slot]


func ammo() -> int:
	return magazines[slot]


func spare() -> int:
	return 999 if slot == PISTOL_SLOT or endless else int(reserve.get(current(), 0))


func has_gun(gun: int) -> bool:
	return slots.has(gun)


func magazine_size(index: int = slot) -> int:
	var size: int = Weapon.of(slots[index]).magazine
	return size * 3 / 2 if parts[index].has(Item.Part.MAGAZINE) else size


## The scope mounted on the weapon in hand, or EMPTY.
func scope_item() -> int:
	return parts[slot].get(Item.Part.SCOPE, EMPTY)


## True when the scope button shows a lens, and not just the iron sights.
func has_optic() -> bool:
	return Weapon.of(current()).optic or scope_item() != EMPTY


## The 4x scope doubles the scope that the sniper already has.
func scope_zoom() -> float:
	match scope_item():
		Item.SCOPE_2X:
			return 2.5
		Item.SCOPE_4X:
			return 8.0 if Weapon.of(current()).optic else 4.0
	return Weapon.of(current()).scope


func recoil() -> float:
	return 0.65 if parts[slot].has(Item.Part.MUZZLE) else 1.0


## Tolerance lets the host accept shots that the network delivered a little early.
## Credit is for shots that a lost message held up, so that they arrive together: at most two
## early ones, and never more than that many seconds. Both only shift the start: every shot
## still adds a whole interval, so the average rate stays that of the weapon.
func try_fire(now: float, tolerance: float = 0.0, credit: float = 0.0) -> bool:
	update(now + tolerance)
	var early: float = maxf(tolerance, minf(credit, Weapon.of(current()).interval * 2.0 + 0.001))
	if reloading or ammo() <= 0 or now + tolerance < _swapped_at or now + early < _next_shot:
		return false
	magazines[slot] -= 1
	_next_shot = maxf(_next_shot, now) + Weapon.of(current()).interval
	_bloom = minf(bloom(now) + Weapon.of(current()).bloom, MAX_BLOOM)
	_bloom_at = now
	return true


func bloom(now: float) -> float:
	return maxf(_bloom - maxf(now - _bloom_at - BLOOM_PAUSE, 0.0) * BLOOM_RECOVERY, 0.0)


## Spread in degrees for the next shot. Used for shots and for the crosshair.
## Was_aiming counts like aiming, for a host that hears of the shot late.
func spread(now: float, fighter: Fighter, was_aiming: bool = false) -> float:
	var weapon: Weapon = Weapon.of(current())
	var steady: bool = fighter.aiming or was_aiming or endless
	var degrees: float = weapon.spread * fighter.unsteadiness() + bloom(now)
	if steady:
		degrees *= weapon.aim_spread
	return degrees * (0.75 if parts[slot].has(Item.Part.GRIP) else 1.0)


func start_reload(now: float) -> bool:
	if reloading or ammo() >= magazine_size() or spare() <= 0:
		return false
	reloading = true
	_reload_done = now + Weapon.of(current()).reload
	return true


func update(now: float) -> void:
	if not reloading or now < _reload_done:
		return
	reloading = false
	var wanted: int = mini(magazine_size() - ammo(), spare())
	magazines[slot] += wanted
	if slot != PISTOL_SLOT and not endless:
		reserve[current()] -= wanted


func use_slot(index: int, now: float) -> bool:
	if index < 0 or index >= slots.size() or index == slot or slots[index] == EMPTY:
		return false
	slot = index
	reloading = false
	_bloom = 0.0
	_swapped_at = now + SWAP_TIME
	_next_shot = _swapped_at
	return true


## The slot the weapon button leads to.
func next_slot() -> int:
	for step: int in range(1, slots.size()):
		var index: int = (slot + step) % slots.size()
		if slots[index] != EMPTY:
			return index
	return slot


# --- Collecting ------------------------------------------------------------------

## Would picking this up help? Automatic pickup never throws anything away.
func wants(item: int) -> bool:
	if Item.is_gun(item):
		return slots[0] == EMPTY or slots[1] == EMPTY if not has_gun(item) else _has_room(item)
	match item:
		Item.AMMO:
			return _has_room(slots[0]) or _has_room(slots[1])
		Item.MEDKIT:
			return medkits < MAX_MEDKITS
		Weapon.Id.GRENADE:
			return grenades < MAX_GRENADES
	return bag.size() < BAG_SIZE


## Takes a weapon into a free slot, or in exchange for a main weapon.
## Returns what falls to the ground for it, like Referee.add_loot expects, or nothing.
func take(gun: int, rounds: int = -1, attached: Dictionary = {}) -> Array:
	if has_gun(gun):
		_add_rounds(gun, Weapon.of(gun).magazine if rounds < 0 else rounds)
		return []
	var index: int = slots.find(EMPTY)
	if index < 0:
		index = slot if slot != PISTOL_SLOT else 0
	var dropped: Array = [] if slots[index] == EMPTY else _remove_gun(index)
	slots[index] = gun
	parts[index] = attached.duplicate()
	slot = index
	magazines[index] = magazine_size(index) if rounds < 0 else mini(rounds, magazine_size(index))
	if rounds < 0:
		_add_rounds(gun, Weapon.of(gun).magazine * 2)
	reloading = false
	return dropped


func give(item: int) -> bool:
	if not wants(item):
		return false
	match item:
		Item.AMMO:
			for index: int in PISTOL_SLOT:
				if slots[index] != EMPTY:
					_add_rounds(slots[index], Weapon.of(slots[index]).magazine * 2)
		Item.MEDKIT:
			medkits += 1
		Weapon.Id.GRENADE:
			grenades += 1
		_:
			var index: int = slot if slot != PISTOL_SLOT else 0
			# A 2x scope would make the sniper worse, so that is only done by hand.
			var fits: bool = item != Item.SCOPE_2X or slots[index] == EMPTY or not Weapon.of(slots[index]).optic
			if slots[index] != EMPTY and fits and not parts[index].has(Item.part(item)):
				parts[index][Item.part(item)] = item
			else:
				bag.append(item)
	return true


## Checks and does one change from the bag screen. Returns null when it is not possible,
## otherwise what falls to the ground, or an empty list.
func arrange(move: int, a: int, b: int) -> Variant:
	match move:
		Move.ATTACH:
			if a < 0 or a >= bag.size() or b < 0 or b >= slots.size() or slots[b] == EMPTY:
				return null
			var item: int = bag.pop_at(a)
			var old: int = parts[b].get(Item.part(item), EMPTY)
			parts[b][Item.part(item)] = item
			if old != EMPTY:
				bag.append(old)
			_trim_magazine(b)
			return []
		Move.DETACH:
			if a < 0 or a >= slots.size() or not parts[a].has(b) or bag.size() >= BAG_SIZE:
				return null
			bag.append(parts[a][b])
			parts[a].erase(b)
			_trim_magazine(a)
			return []
		Move.SWAP:
			if slots[0] == EMPTY and slots[1] == EMPTY:
				return null
			for list: Array in [slots, magazines, parts]:
				var first: Variant = list[0]
				list[0] = list[1]
				list[1] = first
			if slot != PISTOL_SLOT:
				slot = 1 - slot
			return []
		Move.DROP_GUN:
			if a < 0 or a >= PISTOL_SLOT or slots[a] == EMPTY:
				return null
			var dropped: Array = _remove_gun(a)
			if slot == a:
				slot = 1 - a if slots[1 - a] != EMPTY else PISTOL_SLOT
				reloading = false
			return dropped
		Move.DROP_PART:
			return [bag.pop_at(a), -1, {}] if a >= 0 and a < bag.size() else null
		Move.DROP_MEDKIT:
			if medkits > 0:
				medkits -= 1
				return [Item.MEDKIT, -1, {}]
		Move.DROP_GRENADE:
			if grenades > 0:
				grenades -= 1
				return [Weapon.Id.GRENADE, -1, {}]
	return null


func _remove_gun(index: int) -> Array:
	var dropped: Array = [slots[index], magazines[index], parts[index]]
	slots[index] = EMPTY
	magazines[index] = 0
	parts[index] = {}
	return dropped


func _has_room(gun: int) -> bool:
	return gun != EMPTY and gun != Weapon.Id.PISTOL \
			and int(reserve.get(gun, 0)) < Weapon.of(gun).magazine * MAX_MAGAZINES


func _add_rounds(gun: int, rounds: int) -> void:
	reserve[gun] = mini(int(reserve.get(gun, 0)) + rounds, Weapon.of(gun).magazine * MAX_MAGAZINES)


## Without the long magazine, the extra rounds go back into the bag.
func _trim_magazine(index: int) -> void:
	var extra: int = magazines[index] - magazine_size(index)
	if extra > 0:
		magazines[index] -= extra
		_add_rounds(slots[index], extra)


# --- Network ---------------------------------------------------------------------

func pack() -> Array:
	return [slots, slot, magazines, reserve, parts, bag, medkits, grenades, shots, reloading]


## The host's version wins, except for shots it has not received yet.
func unpack(data: Array) -> void:
	if data.size() != 10:
		return
	var was: int = current()
	slots.assign(data[0])
	slot = data[1]
	magazines.assign(data[2])
	reserve = data[3].duplicate()
	parts.assign(data[4].map(func(on_gun: Dictionary) -> Dictionary: return on_gun.duplicate()))
	bag.assign(data[5])
	medkits = data[6]
	grenades = data[7]
	magazines[slot] = maxi(magazines[slot] - maxi(shots - int(data[8]), 0), 0)
	if current() != was:
		reloading = false
	elif data[9] and not reloading:
		reloading = true # Finished here a moment early; the host is about to finish.
		_reload_done = 0.0
