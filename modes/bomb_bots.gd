class_name BombBots
extends RefCounted
## Host only. Where bots go in Bomb, and when they plant and defuse.

## Metres around a place in which they spread out.
const GUARD_WITHIN: float = 8.0
const ESCORT_WITHIN: float = 7.0
## How many go for a bomb on the ground.
const FETCHERS: int = 2
## Seconds until a guard looks for another spot.
const STAY: float = 14.0
## Enemies this close who can see them keep bots from kneeling down.
const DANGER_WITHIN: float = 26.0
## Seconds left in which they do it anyway.
const LAST_CHANCE: float = 5.0
## Seconds before the explosion at which everybody runs.
const RUN_FROM: float = 6.5
const THINK: float = 0.2
## Seconds the carrier lets the others go ahead.
const HOLD_BACK: float = 5.0

## The site the attackers go to.
var plan: int = 0

var _mode: BombMode
var _arena: Arena
var _clock: float = 0.0
## id -> why this spot, and the spot.
var _reasons: Dictionary[int, Array] = {}
var _spots: Dictionary[int, Vector3] = {}
## Health of a bot when it knelt down.
var _health: int = 0


func _init(mode: BombMode, arena: Arena) -> void:
	_mode = mode
	_arena = arena


func new_round() -> void:
	plan = randi() % maxi(_arena.map.bomb_sites.size(), 1)
	_reasons.clear()


func task(id: int) -> Vector3:
	match _mode.phase:
		BombMode.Phase.ROUND:
			return _attack(id) if _mode.is_attacker(id) else _defend(id)
		BombMode.Phase.PLANTED:
			return _around_planted(id)
	return Vector3.INF


func _attack(id: int) -> Vector3:
	var sites: Array[Vector3] = _arena.map.bomb_sites
	if _mode.carrier == 0:
		var near: Array[int] = _bots_of(_mode.attackers)
		near.sort_custom(func(a: int, b: int) -> bool: return _away(a, _mode.bomb_at) < _away(b, _mode.bomb_at))
		return _mode.bomb_at if near.find(id) < FETCHERS else _spot(id, _mode.bomb_at, ESCORT_WITHIN)
	if _mode.carrier == id:
		var waits: bool = _arena.time_left > _mode._starts - HOLD_BACK
		return _arena.fighters[id].position if waits else sites[plan]
	if _mode.carrier > 0: # A person decides alone where to go.
		for i: int in sites.size():
			if _away(_mode.carrier, sites[i]) < _away(_mode.carrier, sites[plan]) - 6.0:
				plan = i
	return _spot(id, sites[plan], ESCORT_WITHIN)


## Half of them at each site.
func _defend(id: int) -> Vector3:
	var index: int = _bots_of(1 - _mode.attackers).find(id) + _mode.round_index
	var sites: Array[Vector3] = _arena.map.bomb_sites
	return _spot(id, sites[index % sites.size()], GUARD_WITHIN)


func _around_planted(id: int) -> Vector3:
	var left: float = _mode.clock(_arena)
	var attacks: bool = _mode.is_attacker(id)
	if left < RUN_FROM and _mode.worker == 0:
		return _shelter(id)
	if attacks or _mode.worker != 0:
		return _spot(id, _mode.bomb_at, GUARD_WITHIN)
	var near: Array[int] = _bots_of(1 - _mode.attackers)
	near.sort_custom(func(a: int, b: int) -> bool: return _away(a, _mode.bomb_at) < _away(b, _mode.bomb_at))
	return _mode.bomb_at if near.find(id) == 0 else _spot(id, _mode.bomb_at, GUARD_WITHIN)


## A place near by from which the middle is seen, the same one for a while.
func _spot(id: int, middle: Vector3, reach: float) -> Vector3:
	var why: Array = [middle, int((_arena.time_left + absi(id) * 3.0) / STAY)]
	if _reasons.get(id, []) != why:
		_reasons[id] = why
		_spots[id] = middle
		for attempt: int in 8:
			var place: Vector3 = _arena.map.path_end_near(middle, reach)
			if not _arena.referee.wall_between(place + BotBrain.EYE, middle + BotBrain.EYE):
				_spots[id] = place
				break
	return _spots[id]


## The closest place that the explosion does not reach.
func _shelter(id: int) -> Vector3:
	var why: Array = [&"run", _mode.round_index]
	if _reasons.get(id, []) != why:
		_reasons[id] = why
		var best: float = INF
		for place: Vector3 in _arena.map.waypoints:
			if place.distance_to(_mode.bomb_at) > BombMode.BLAST_REACH + 1.0 and _away(id, place) < best:
				best = _away(id, place)
				_spots[id] = place
	return _spots[id]


func _bots_of(team: int) -> Array[int]:
	var found: Array[int] = []
	for id: int in _arena.fighters:
		if id < 0 and _arena.fighters[id].alive and _mode.team_of(id) == team:
			found.append(id)
	return found


func _away(id: int, place: Vector3) -> float:
	return _arena.fighters[id].network_position().distance_to(place)


# --- Planting and defusing ---------------------------------------------------------------

func tick(referee: Referee, delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = THINK
	if _mode.phase == BombMode.Phase.OVER:
		return
	if _mode.worker < 0:
		# Under fire it is better to fight back, unless time is running out.
		if _arena.fighters[_mode.worker].health < _health and not _is_last_chance(_mode.work):
			_mode._host.stop_work(referee)
		return
	for id: int in _bots_of(_mode.attackers if _mode.phase == BombMode.Phase.ROUND else 1 - _mode.attackers):
		var fighter: Fighter = _arena.fighters[id]
		var kind: BombMode.Work = _mode.work_for(fighter)
		if kind == BombMode.Work.NONE or not (_is_clear(id) or _is_last_chance(kind)):
			continue
		if kind == BombMode.Work.PLANT and _away(id, _arena.map.bomb_sites[_mode.site_at(fighter.position)]) > 2.5:
			continue # Not at the very edge.
		if kind == BombMode.Work.DEFUSE and _mode.clock(_arena) < BombMode.DEFUSE_TIME:
			continue # Too late, run.
		_health = fighter.health
		if kind == BombMode.Work.DEFUSE:
			var way: Vector3 = _mode.bomb_at - fighter.position
			fighter.yaw = atan2(-way.x, -way.z)
		_mode._host.start_work(referee, id)
		return


func _is_last_chance(kind: BombMode.Work) -> bool:
	return _mode.clock(_arena) < BombMode.work_time(kind) + LAST_CHANCE


func _is_clear(id: int) -> bool:
	var own: Vector3 = _arena.fighters[id].position + BotBrain.EYE
	for other: Fighter in _arena.fighters.values():
		if other.alive and _mode.are_enemies(id, other.id) and _away(other.id, own) < DANGER_WITHIN \
				and not _arena.referee.wall_between(own, other.position + other.chest()):
			return false
	return true
