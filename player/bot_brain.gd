class_name BotBrain
extends Node
## Bot AI. Runs only on the host and uses the same controls and Referee as people.
## Patrol -> Chase -> Attack, with Search after losing sight, Retreat when hurt and Flee
## from a danger zone.

enum Mode { PATROL, CHASE, ATTACK, SEARCH, RETREAT, FLEE }

## reaction in seconds, aim error in degrees, shots per burst, turn speed
const LEVELS: Array[Dictionary] = [
	{"reaction": 0.9, "error": 7.0, "burst": 2, "turn": 4.0},
	{"reaction": 0.5, "error": 3.5, "burst": 4, "turn": 7.0},
	{"reaction": 0.25, "error": 1.5, "burst": 6, "turn": 11.0},
]
const THINK_TIME: float = 0.15
const FIELD_OF_VIEW: float = 1.05
const HEARING: float = 6.0
const LOST_TIME: float = 3.0
const SEARCH_TIME: float = 6.0
const SAFE_TIME: float = 4.0
const LOW_HEALTH: int = 30
## Careful bots: health at which they break off, health at which they heal, metres to run.
const WARY_HEALTH: int = 45
const HEAL_BELOW: int = 60
const COVER_WITHIN: float = 24.0
## How much worse careful bots aim near by; metres from which it gets worse, and how fast.
const CAREFUL_AIM: float = 1.7
const SURE_AIM: float = 15.0
const POOR_AIM: float = 30.0
const STUCK_TIME: float = 0.6
## Metres of progress after which being stuck is forgotten.
const FREED: float = 2.0
## Bots always stand.
const EYE: Vector3 = Vector3(0.0, 1.55, 0.0)

var arena: Arena
var fighter: Fighter
var level: Dictionary = LEVELS[1]
var mode: Mode = Mode.PATROL
var target: Fighter

var _sees_target: bool = false
var _seen_for: float = 0.0
var _unseen_for: float = 0.0
var _last_seen: Vector3 = Vector3.ZERO
var _think_clock: float = randf() * THINK_TIME
var _mode_time: float = 0.0
var _path: PackedVector3Array = []
var _stuck: float = 0.0
## How often in a row this bot got stuck, and where.
var _tries: int = 0
var _stuck_at: Vector3 = Vector3.INF
## Above 0 while waiting at the end of a patrol.
var _rest: float = 0.0
## The gun this bot is walking to, or -1. Others then look for another one.
var _claim: int = -1
var _watch: float = 0.0
var _strafe: float = 1.0
var _strafe_clock: float = 0.0
var _burst_left: int = 0
var _burst_wait: float = 0.0


func _physics_process(delta: float) -> void:
	if not fighter.alive or not arena.referee.running:
		fighter.wish = Vector2.ZERO
		_reset()
		return
	_mode_time += delta
	_seen_for = _seen_for + delta if _sees_target else 0.0
	_unseen_for = 0.0 if _sees_target else _unseen_for + delta
	_think_clock -= delta
	if _think_clock <= 0.0:
		_think_clock = THINK_TIME
		_look_around()
		_choose_mode()
	if mode == Mode.ATTACK:
		_fight(delta)
	else:
		_travel(delta)


## Being shot reveals the attacker, like it does for a person.
func on_hurt(attacker: Fighter) -> void:
	if attacker and attacker.alive and not _sees_target \
			and arena.mode.are_enemies(fighter.id, attacker.id):
		target = attacker
		_last_seen = attacker.position
		if mode == Mode.PATROL:
			_enter(Mode.SEARCH)


func _reset() -> void:
	target = null
	_sees_target = false
	_path.clear()
	_tries = 0
	mode = Mode.PATROL


# --- Senses and decisions ----------------------------------------------------

func _look_around() -> void:
	var best: Fighter = null
	var best_distance: float = arena.mode.bot_sight(_is_armed())
	for other: Fighter in arena.fighters.values():
		if not other.alive or not arena.mode.are_enemies(fighter.id, other.id):
			continue
		var distance: float = fighter.position.distance_to(other.position)
		# Prefer the current target, so bots do not switch back and forth.
		if other == target:
			distance *= 0.7
		if distance < best_distance and _can_see(other):
			best = other
			best_distance = distance
	_sees_target = best != null
	if best:
		if best != target:
			_seen_for = 0.0
		target = best
		_last_seen = best.position
	elif target and not target.alive:
		target = null


func _can_see(other: Fighter) -> bool:
	var offset: Vector3 = other.position - fighter.position
	var angle: float = absf(angle_difference(fighter.yaw, atan2(-offset.x, -offset.z)))
	if angle > FIELD_OF_VIEW and offset.length() > HEARING:
		return false
	return not arena.referee.wall_between(fighter.position + EYE, other.position + other.chest())


func _choose_mode() -> void:
	if arena.mode.is_danger(fighter.position):
		if mode != Mode.FLEE:
			_enter(Mode.FLEE)
		return
	var careful: bool = arena.mode.bots_careful
	var hurt: bool = fighter.health < (WARY_HEALTH if careful else LOW_HEALTH)
	if careful and fighter.health < HEAL_BELOW and _unseen_for > 1.5 and _weapons().medkits > 0 \
			and not fighter.healing:
		arena.referee.start_healing(fighter.id)
	match mode:
		Mode.FLEE:
			_enter(Mode.PATROL)
		Mode.RETREAT:
			if not hurt or _unseen_for > SAFE_TIME:
				_enter(Mode.PATROL)
		Mode.PATROL, Mode.SEARCH:
			if _sees_target:
				_enter(Mode.CHASE)
			elif mode == Mode.SEARCH and (target == null or _mode_time > SEARCH_TIME):
				_enter(Mode.PATROL)
		Mode.CHASE, Mode.ATTACK:
			if target == null:
				_enter(Mode.PATROL)
			elif hurt and mode == Mode.ATTACK and _mode_time > 1.0 \
					and (_healing_pad() >= 0 or careful and _weapons().medkits > 0):
				_enter(Mode.RETREAT)
			elif _sees_target and _target_distance() < _fight_distance():
				if mode != Mode.ATTACK:
					_enter(Mode.ATTACK)
			elif mode == Mode.ATTACK:
				_enter(Mode.CHASE)
			elif _unseen_for > LOST_TIME:
				_enter(Mode.SEARCH)


func _enter(new_mode: Mode) -> void:
	mode = new_mode
	_mode_time = 0.0
	_rest = 0.0
	_path.clear()


func _goal() -> Vector3:
	match mode:
		Mode.CHASE, Mode.SEARCH:
			return _last_seen if _mode_time < 2.0 or mode == Mode.CHASE \
					else arena.map.path_end_near(_last_seen, 6.0)
		Mode.FLEE:
			return arena.mode.refuge()
		Mode.RETREAT:
			var cover: Vector3 = _cover() if arena.mode.bots_careful else Vector3.INF
			if cover.is_finite():
				return cover
			var pad: int = _healing_pad()
			if pad >= 0:
				return arena.map.pads[pad][1]
	# Patrols visit pickups half of the time, so bots use other weapons too.
	if randf() < 0.5 or not _is_armed():
		var pad: int = randi() % arena.map.bot_pads if _is_armed() else _nearest_gun()
		if pad >= 0 and arena.referee.pad_available(pad) and _is_worth_going(arena.map.pads[pad][1]):
			return arena.map.pads[pad][1]
	for attempt: int in 12:
		var goal: Vector3 = arena.map.waypoints.pick_random()
		if _is_worth_going(goal):
			return goal
	if not arena.mode.is_danger(fighter.position, true): # Few places are close on a large map.
		var near: Vector3 = arena.map.path_end_near(fighter.position, arena.mode.bot_roam())
		if _is_worth_going(near):
			return near
	return arena.mode.refuge() if arena.mode.is_danger(fighter.position, true) else fighter.position


## A place near by that the enemy does not see, INF without one.
func _cover() -> Vector3:
	if target == null:
		return Vector3.INF
	for attempt: int in 16:
		var place: Vector3 = arena.map.path_end_near(fighter.position, COVER_WITHIN)
		if not arena.mode.is_danger(place) and place.distance_to(target.position) > _target_distance() * 0.8 \
				and arena.referee.wall_between(target.position + EYE, place + EYE):
			return place
	return Vector3.INF


func _is_worth_going(place: Vector3) -> bool:
	return not arena.mode.is_danger(place, true) \
			and (not _is_armed() or fighter.position.distance_to(place) < arena.mode.bot_roam())


func _is_armed() -> bool:
	return _weapons().slots[0] != WeaponState.EMPTY


func _nearest_gun() -> int:
	var taken: Array[int] = []
	for other: Fighter in arena.fighters.values():
		for brain: Node in other.get_children():
			if brain is BotBrain and brain != self and other.alive and not brain._is_armed():
				taken.append(brain._claim)
	_claim = _nearest_pad(func(item: int) -> bool: return Item.is_gun(item), taken)
	return _claim


func _healing_pad() -> int:
	return _nearest_pad(func(item: int) -> bool: return item == ArenaMap.HEALTH_PAD)


## The closest pad with something wanted on it, or -1.
func _nearest_pad(wanted: Callable, except: Array[int] = []) -> int:
	var best: int = -1
	var best_distance: float = INF
	for i: int in arena.map.pads.size():
		if not except.has(i) and wanted.call(arena.map.pads[i][0]) and arena.referee.pad_available(i):
			var distance: float = fighter.position.distance_to(arena.map.pads[i][1])
			if distance < best_distance:
				best_distance = distance
				best = i
	return best


# --- Moving --------------------------------------------------------------------

func _travel(delta: float) -> void:
	if mode == Mode.PATROL and _rest > 0.0:
		_rest -= delta
		fighter.wish = Vector2.ZERO
		_turn_to(Vector3(-sin(_watch), 0.0, -cos(_watch)) + EYE, delta * 0.3)
		if fmod(_rest, 3.0) < delta: # Look somewhere else now and then.
			_watch = randf() * TAU
		return
	if _path.is_empty():
		_stuck = 0.0
		_path = arena.map.path_between(fighter.position, _goal())
	elif _is_stuck(delta):
		_stuck = 0.0
		_get_unstuck()
	while not _path.is_empty() and _flat(_path[0] - fighter.position).length() < 0.6:
		_path.remove_at(0)
		if _path.is_empty() and mode == Mode.PATROL and _weapons().slot != WeaponState.PISTOL_SLOT:
			_rest = arena.mode.bot_rest()
	if _path.is_empty():
		fighter.wish = Vector2.ZERO
		return
	var direction: Vector3 = _flat(_path[0] - fighter.position).normalized()
	var look: Vector3 = _path[mini(4, _path.size() - 1)] - fighter.position
	_turn_to(look + EYE, delta)
	_walk(direction, 1.0 if mode != Mode.PATROL else 0.8)
	var weapons: WeaponState = _weapons()
	if weapons.ammo() < _weapon().magazine / 2:
		_reload()
	elif weapons.slot == WeaponState.PISTOL_SLOT and weapons.slots[0] != WeaponState.EMPTY:
		arena.referee.use_slot(fighter.id, 0)


## First a jump, then around the place, then somewhere else.
func _get_unstuck() -> void:
	if _stuck_at.distance_to(fighter.position) > FREED:
		_tries = 0
		_stuck_at = fighter.position
	_tries += 1
	if _tries % 3 == 1:
		fighter.wants_jump = true
		return
	arena.map.avoid(_path[0])
	if _tries % 3 == 2:
		_path = arena.map.path_between(fighter.position, _path[-1])
	elif mode == Mode.CHASE:
		_enter(Mode.PATROL)
	else:
		_path = arena.map.path_between(fighter.position, _goal())


func _walk(direction: Vector3, speed: float) -> void:
	fighter.wish = Vector2(direction.x, direction.z).rotated(fighter.yaw) * speed


func _is_stuck(delta: float) -> bool:
	var moving: bool = Vector2(fighter.velocity.x, fighter.velocity.z).length() > 0.5
	_stuck = 0.0 if moving else _stuck + delta
	return _stuck > STUCK_TIME


## Turns yaw and pitch towards an offset from the feet. Returns the remaining angle.
func _turn_to(offset: Vector3, delta: float) -> float:
	var from_eye: Vector3 = offset - EYE
	var yaw: float = atan2(-from_eye.x, -from_eye.z)
	var pitch: float = atan2(from_eye.y, _flat(from_eye).length())
	var weight: float = minf(float(level["turn"]) * delta, 1.0)
	fighter.yaw = lerp_angle(fighter.yaw, yaw, weight)
	fighter.pitch = lerpf(fighter.pitch, pitch, weight)
	return absf(angle_difference(fighter.yaw, yaw))


# --- Fighting --------------------------------------------------------------------

func _fight(delta: float) -> void:
	if target == null:
		return
	var offset: Vector3 = target.position - fighter.position
	var off_angle: float = _turn_to(offset + target.chest(), delta)
	_strafe_clock -= delta
	if _strafe_clock <= 0.0 or _is_stuck(delta):
		_strafe_clock = randf_range(0.6, 1.5)
		_strafe = -_strafe
		_stuck = 0.0
	var forward: Vector3 = _flat(offset).normalized()
	var wanted: float = minf(_fight_distance() * 0.47, 14.0 * arena.map.bot_reach)
	var approach: float = clampf((offset.length() - wanted) / 4.0, -1.0, 1.0)
	_walk((forward * approach + forward.cross(Vector3.UP) * _strafe).limit_length(), 0.85)
	_burst_wait -= delta
	if _sees_target and _seen_for > float(level["reaction"]) and off_angle < 0.15 and _burst_wait <= 0.0:
		_shoot()


func _shoot() -> void:
	if _burst_left <= 0:
		_burst_left = int(level["burst"])
	if _weapons().ammo() <= 0:
		# A second weapon is faster than a reload, for bots as for people.
		if _weapons().slot != WeaponState.PISTOL_SLOT:
			arena.referee.use_slot(fighter.id, WeaponState.PISTOL_SLOT)
		else:
			_reload()
		return
	var origin: Vector3 = fighter.position + EYE
	var direction: Vector3 = origin.direction_to(target.position + target.chest())
	var error: float = deg_to_rad(float(level["error"]))
	if arena.mode.bots_careful:
		error *= CAREFUL_AIM + clampf((_target_distance() - SURE_AIM) / POOR_AIM, 0.0, 1.5)
	direction = direction.rotated(Vector3.UP, randfn(0.0, error * 0.5))
	direction.y += randfn(0.0, error * 0.35)
	if arena.referee.fire(fighter.id, _weapons().current(), origin, direction):
		_burst_left -= 1
		if _burst_left <= 0:
			_burst_wait = randf_range(0.35, 0.8)


func _reload() -> void:
	Net.action_requested.emit(fighter.id, [Messages.Action.RELOAD])


func _weapons() -> WeaponState:
	return arena.referee.records[fighter.id].weapons


func _weapon() -> Weapon:
	return Weapon.of(_weapons().current())


## On large maps people shoot from farther away, as far as the gun is worth it.
func _fight_distance() -> float:
	return maxf(_weapon().bot_reach, minf(_weapon().bot_reach * arena.map.bot_reach, _weapon().reach * 0.6))


func _target_distance() -> float:
	return fighter.position.distance_to(target.position)


func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)
