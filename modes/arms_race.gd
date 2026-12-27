class_name ArmsRace
extends GameMode
## Everybody alone, everybody with the same gun first. Every elimination gives the next gun of
## the ladder; whoever is done with the last one wins. The gun stands in the place of the pistol:
## it is the only one, cannot be dropped and never runs out of ammo.

## Title, gun, attachments; easy ones first. Neighbours are different guns, so that everybody
## notices the change.
const LADDER: Array[Array] = [
	["Rifle, all extras", Weapon.Id.RIFLE, [Item.SCOPE_2X, Item.COMPENSATOR, Item.GRIP, Item.LONG_MAGAZINE]],
	["Shotgun, long magazine", Weapon.Id.SCATTER, [Item.GRIP, Item.LONG_MAGAZINE]],
	["Rifle, 4x scope", Weapon.Id.RIFLE, [Item.SCOPE_4X, Item.COMPENSATOR]],
	["Sniper", Weapon.Id.MARKSMAN, [Item.COMPENSATOR]],
	["Pistol, 2x scope", Weapon.Id.PISTOL, [Item.SCOPE_2X, Item.GRIP]],
	["Shotgun", Weapon.Id.SCATTER, []],
	["Rifle, long magazine", Weapon.Id.RIFLE, [Item.GRIP, Item.LONG_MAGAZINE]],
	["Pistol, long magazine", Weapon.Id.PISTOL, [Item.COMPENSATOR, Item.LONG_MAGAZINE]],
	["Rifle, iron sights", Weapon.Id.RIFLE, []],
	["Sniper, 8x scope", Weapon.Id.MARKSMAN, [Item.SCOPE_4X]],
	["Pistol", Weapon.Id.PISTOL, []],
]
## Eliminations needed for each minute of the match.
const PER_MINUTE: float = 1.4
## With this many players eliminations come so fast that every gun takes twice as many.
const CROWD: int = 5

## Eliminations for the whole ladder.
var goal: int = 0
## The part of the ladder that is played.
var steps: Array[Array] = []

## Player id -> steps done, and eliminations on the current one.
var _done: Dictionary[int, int] = {}
var _hits: Dictionary[int, int] = {}
## Own blast: said when the player is back.
var _fell_back: bool = false


func _init() -> void:
	title = "Arms Race"
	drops_belongings = false
	can_arrange = false
	set_minutes(8)


## A short match skips the first steps; in a long one some steps take several eliminations.
func set_minutes(minutes: int) -> void:
	super.set_minutes(minutes)
	goal = roundi(minutes * PER_MINUTE)
	steps = LADDER.slice(maxi(LADDER.size() - goal, 0))


func assign(order: PackedInt32Array) -> void:
	super.assign(order)
	if order.size() >= CROWD:
		goal *= 2


func description() -> String:
	var text: String = "Every elimination gives the next gun, every second one with %d or more players." % CROWD
	if goal > steps.size():
		text = "Eliminations give the next gun, %d in all, twice as many with %d or more players." % [goal, CROWD]
	return "%s %d guns, the last one wins. %d minutes at most." % [text, steps.size(), int(match_time / 60.0)]


## Index in steps, of the last one at most.
func step_of(id: int) -> int:
	return mini(_done.get(id, 0), steps.size() - 1)


## Eliminations that a step takes. The first ones take more when it does not come out even.
func needed(step: int) -> int:
	return goal / steps.size() + int(step < goal % steps.size())


func equip(weapons: WeaponState) -> void:
	_give(weapons, 0)


func equip_player(id: int, weapons: WeaponState) -> void:
	_give(weapons, step_of(id))


func _give(weapons: WeaponState, step: int) -> void:
	weapons.strip()
	weapons.slots[WeaponState.PISTOL_SLOT] = steps[step][1]
	weapons.parts = [{}, {}, {}]
	for item: int in steps[step][2]:
		weapons.parts[WeaponState.PISTOL_SLOT][Item.part(item)] = item
	weapons.magazines[WeaponState.PISTOL_SLOT] = weapons.magazine_size(WeaponState.PISTOL_SLOT)


func has_pad(item: int) -> bool:
	return item == ArenaMap.HEALTH_PAD


func ranking(score: ScoreBoard) -> Array[int]:
	var ids: Array[int] = score.ranking()
	var place: Dictionary[int, int] = {}
	for i: int in ids.size():
		place[ids[i]] = i
	ids.sort_custom(func(a: int, b: int) -> bool:
		if _done.get(a, 0) != _done.get(b, 0):
			return _done.get(a, 0) > _done.get(b, 0)
		return place[a] < place[b])
	return ids


func status(score: ScoreBoard, me: int) -> Array[String]:
	var leader: int = ranking(score)[0]
	var info: PlayerInfo = Net.roster.get(leader)
	return ["%d / %d" % [step_of(me) + 1, steps.size()], "your step",
			str(step_of(leader) + 1), "you lead" if leader == me else (info.name if info else "leader")]


func news_line() -> String:
	var me: int = Net.my_id()
	var step: int = step_of(me)
	var left: int = needed(step) - _hits.get(me, 0)
	var more: String = "" if left == 1 else "%d more, " % left
	if step == steps.size() - 1:
		return more + ("then you win" if more else "One more and you win")
	return "%s%s: %s" % [more, "then" if more else "Next", steps[step + 1][0]]


func is_over(_referee: Referee, _score: ScoreBoard) -> bool:
	return _done.values().any(func(done: int) -> bool: return done >= steps.size())


func on_died(arena: Arena, victim: int, killer: int, weapon: int) -> void:
	if killer == victim:
		_fall_back(victim)
	elif arena.fighters.has(killer) and weapon != Weapon.Id.RAM: # Running people over needs no gun.
		_count(arena, killer)


## The next life begins with the gun before.
func _fall_back(id: int) -> void:
	_fell_back = _fell_back or id == Net.my_id() and step_of(id) > 0
	_done[id] = maxi(step_of(id) - 1, 0)
	_hits[id] = 0


func _count(arena: Arena, id: int) -> void:
	_hits[id] = _hits.get(id, 0) + 1
	if _hits[id] < needed(step_of(id)):
		return
	_hits[id] = 0
	_done[id] = _done.get(id, 0) + 1
	if _done[id] >= steps.size():
		return
	var mine: bool = id == Net.my_id()
	if arena.fighters[id].alive: # Others get the gun when they come back.
		if mine:
			arena.controller.rearm()
		if arena.referee:
			arena.referee.rearm(id)
	if mine:
		_say_step(arena)
	elif _done[id] == steps.size() - 1:
		arena.announce("%s has the last gun" % (Net.roster[id] as PlayerInfo).name)


func on_spawned(arena: Arena, id: int) -> void:
	if id == Net.my_id():
		_say_step(arena, "Back to step" if _fell_back else "Step")
		_fell_back = false


func _say_step(arena: Arena, start: String = "Step") -> void:
	var step: int = step_of(Net.my_id())
	arena.hud().combat.say("%s %d of %d: %s" % [start, step + 1, steps.size(), steps[step][0]])
