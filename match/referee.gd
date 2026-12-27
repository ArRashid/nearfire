class_name Referee
extends Node
## Host only. Decides shots, damage, items, respawns and the end of the match.
## Clients send wishes; everything they send is checked here.

const MAX_HEALTH: int = 100
const HIT_RADIUS: float = 0.42
const HEAD_RADIUS: float = 0.2
const TIMING_TOLERANCE: float = 0.1
## Seconds of shots that may arrive together from another device; see WeaponState.try_fire.
const LATE_SHOTS: float = 0.35
## Aiming still counts this long after it ended, for the last shot through a scope.
const AIM_MEMORY: float = 0.3
## How far the length of a direction may be from 1.
const DIRECTION_ERROR: float = 0.05
## Requests a second, and at once, from one player. Real play stays far below it.
const ACTION_RATE: float = 30.0
const ACTION_BURST: float = 60.0
const MAX_ORIGIN_ERROR: float = 2.0
## 12 snapshots is 0.4 s: enough for bad Wi-Fi, too little to abuse.
const MAX_REWIND: int = 12
## Clients draw other fighters about this many snapshots late.
const DRAW_DELAY: int = 2
const PICKUP_DISTANCE: float = 1.2
## For requests from players, whose position here is a little old.
const REACH: float = 2.6
const VEHICLE_REACH: float = 3.4
const HEAL: int = 50
const HEAL_TIME: float = 2.5
const FUSE: float = 2.0
const THROW_INTERVAL: float = 0.8
const THROW_SPEED: float = 13.0
const GRENADE_GRAVITY: float = 14.0
const PATH_POINTS: int = 30
const LOOT_TIME: float = 40.0
const MAX_LOOT: int = 24
## Pads use their index as loot id; everything else starts here.
const FIRST_LOOT: int = 1000
const RAM_DAMAGE: int = 60
const RAM_SPEED: float = 5.0
const BARREL_HEALTH: int = 40
const BARREL_TIME: float = 30.0
## m/s, a little above the fastest vehicle.
const MAX_SPEED: float = 14.0
const GRENADE_SIZE: float = 0.06
## Slow checks run on every 6th physics frame.
const SLOW_CHECK: int = 6
## Seconds between two looks at the clock, for devices that were away.
const CLOCK_EVERY: float = 1.0


class Record:
	var health: int = MAX_HEALTH
	var weapons: WeaponState = WeaponState.new()
	var alive: bool = true
	var respawn_at: float = 0.0
	var protected_until: float = 0.0
	var next_throw: float = 0.0
	## 0 while not healing.
	var healed_at: float = 0.0
	var next_ram: float = 0.0
	var aimed_until: float = -1.0


class Loot:
	var item: int
	var at: Vector3
	var rounds: int = -1
	var parts: Dictionary = {}
	var until: float


## The rules of this match.
var mode: GameMode
var records: Dictionary[int, Record] = {}
var loot: Dictionary[int, Loot] = {}
var running: bool = false

var _arena: Arena
var _now: float = 0.0
var _pad_ready_at: Array[float] = []
## tick -> { id: position }, as sent to the clients.
var _history: Dictionary[int, Dictionary] = {}
var _latest_tick: int = 0
var _next_clock: float = 0.0
## Grenades in the air: [blast time, thrower id, position]
var _grenades: Array[Array] = []
var _next_loot: int = FIRST_LOOT
var _barrel_health: Array[int] = []
var _barrel_back_at: Array[float] = []
## Players whose bag must be sent again, because this device disagreed with them.
var _bags_to_send: Dictionary[int, bool] = {}
## id -> [last accepted position, time, refused in a row]
var _moves: Dictionary[int, Array] = {}
## id -> requests left, and when that was; see ACTION_RATE.
var _budgets: Dictionary[int, Vector2] = {}


func start(arena: Arena) -> void:
	_arena = arena
	mode = arena.mode
	for id: int in arena.fighters:
		records[id] = _new_record(id)
		records[id].protected_until = mode.protection_time
	_pad_ready_at.resize(arena.map.pads.size())
	for i: int in _pad_ready_at.size():
		_pad_ready_at[i] = _first_pad_time(i)
	_barrel_health.resize(arena.map.barrels.size())
	_barrel_health.fill(BARREL_HEALTH)
	_barrel_back_at.resize(arena.map.barrels.size())
	_barrel_back_at.fill(INF)
	Net.action_requested.connect(_on_action)
	Net.snapshot_received.connect(_remember)
	Net.state_check = accepts_state
	running = true


func _exit_tree() -> void:
	Net.state_check = Callable()


func remove_player(id: int) -> void:
	_leave_vehicle(id)
	records.erase(id)
	_moves.erase(id)
	_budgets.erase(id)


func is_alive(id: int) -> bool:
	return records.has(id) and records[id].alive


func pad_available(index: int) -> bool:
	return _pad_ready_at[index] <= _now


func _new_record(id: int) -> Record:
	var record: Record = Record.new()
	record.weapons.endless = id < 0
	mode.equip_player(id, record.weapons)
	return record


## INF for things that this mode does not have.
func _first_pad_time(index: int) -> float:
	return 0.0 if mode.has_pad(_arena.map.pads[index][0]) else INF


func _physics_process(delta: float) -> void:
	if not running:
		return
	_now += delta
	for id: int in records.keys():
		var record: Record = records[id]
		record.weapons.update(_now)
		if id > 1 and _arena.fighters[id].aiming:
			record.aimed_until = _now + AIM_MEMORY
		if not record.alive and mode.respawns and _now >= record.respawn_at:
			_respawn(id)
		elif record.healed_at > 0.0 and _now >= record.healed_at:
			_finish_healing(id)
	_check_grenades()
	mode.tick(self, delta)
	if Engine.get_physics_frames() % SLOW_CHECK == 0:
		_check_pads()
		_check_loot()
		_check_barrels()
		_check_vehicles()
		_open_doors_for_bots()
		for id: int in _bags_to_send:
			_send_bag(id)
		_bags_to_send.clear()
		_check_end()
		if _now >= _next_clock:
			_next_clock = _now + CLOCK_EVERY
			Net.send_event([Messages.Event.CLOCK, _arena.time_left, _latest_tick])


# --- Requests ----------------------------------------------------------------

func _on_action(id: int, action: Array) -> void:
	if not running or not is_alive(id) or not action[0] is int or _arena.fighters[id].is_dropping():
		return # In the air there is nothing to do but to fall.
	if not _can_afford(id):
		if action[0] == Messages.Action.FIRE: # Counted, or the ammo would never agree again.
			records[id].weapons.shots += 1
		_bags_to_send[id] = true
		return
	var whole: bool = action.slice(1).all(func(value: Variant) -> bool: return value is int)
	match action[0]:
		Messages.Action.FIRE:
			if action.size() == 5 and action[1] is int and action[2] is Vector3 \
					and action[3] is Vector3 and action[4] is int:
				records[id].weapons.shots += 1
				if not fire(id, action[1], action[2], action[3], action[4]):
					_bags_to_send[id] = true
		Messages.Action.RELOAD:
			records[id].weapons.start_reload(_now)
		Messages.Action.USE_SLOT:
			if action.size() == 2 and whole:
				use_slot(id, action[1])
		Messages.Action.THROW:
			if action.size() == 2 and action[1] is Vector3:
				throw_grenade(id, action[1])
				_bags_to_send[id] = true # Also after a good one: an older bag may be on its way.
		Messages.Action.PICK:
			if action.size() == 2 and whole:
				pick(id, action[1])
		Messages.Action.ARRANGE:
			if action.size() == 4 and whole:
				arrange(id, action[1], action[2], action[3])
		Messages.Action.HEAL:
			start_healing(id)
		Messages.Action.DOOR:
			if action.size() == 2 and whole:
				use_door(id, action[1])
		Messages.Action.VEHICLE:
			if action.size() == 2 and whole:
				use_vehicle(id, action[1])
		Messages.Action.USE:
			if action.size() == 1:
				mode.on_use(self, id)


func _can_afford(id: int) -> bool:
	var budget: Vector2 = _budgets.get(id, Vector2(ACTION_BURST, _now))
	budget = Vector2(minf(budget.x + (_now - budget.y) * ACTION_RATE, ACTION_BURST), _now)
	var enough: bool = budget.x >= 1.0
	_budgets[id] = Vector2(budget.x - 1.0, _now) if enough else budget
	return enough


static func _is_direction(way: Vector3) -> bool:
	return way.is_finite() and absf(way.length() - 1.0) < DIRECTION_ERROR


## Called by Net for every position a client reports. Refuses impossible jumps, so a
## player cannot appear somewhere else; allows for messages lost on bad Wi-Fi. Falling and
## gliding only count for those who are really on their way down; see AirDrop.accepts.
func accepts_state(id: int, state: PackedFloat32Array) -> bool:
	var at: Vector3 = Vector3(state[0], state[1], state[2])
	var drop: Fighter.Drop = Fighter.drop_in(state[6])
	if not records.has(id) or not records[id].alive:
		return drop == Fighter.Drop.NONE
	if not _moves.has(id):
		_moves[id] = [_arena.fighters[id].network_position(), _now, 0]
	var last: Array = _moves[id]
	var fine: bool = drop == Fighter.Drop.NONE and at.distance_to(last[0]) <= MAX_SPEED * (_now - last[1]) + 1.5
	if mode.airdrop and mode.airdrop.is_up(id):
		fine = mode.airdrop.accepts(self, id, at, drop, last[0], _now - last[1])
	if not fine:
		last[2] += 1
		if last[2] % 15 == 0:
			Net.send_event([Messages.Event.PLACE, id, last[0]])
		return false
	_moves[id] = [at, _now, 0]
	return true


func _allow_jump(id: int, to: Vector3) -> void:
	_moves[id] = [to, _now, 0]


## For modes: puts somebody somewhere, even if their device does not answer.
func place(id: int, at: Vector3, yaw: float) -> void:
	_allow_jump(id, at)
	Net.publish_state(id, PackedFloat32Array([at.x, at.y, at.z, yaw, 0.0, 1.0, 0.0]))


func use_slot(id: int, index: int) -> void:
	records[id].weapons.use_slot(index, _now)
	_cancel_healing(id)
	# Always answer, so a device that guessed wrong is corrected.
	_show_weapon(id)


func _show_weapon(id: int) -> void:
	var weapons: WeaponState = records[id].weapons
	Net.send_event([Messages.Event.WEAPON, id, weapons.current(), weapons.scope_item()])


func _send_bag(id: int) -> void:
	if records.has(id) and id > 0:
		Net.send_event_to(id, [Messages.Event.BAG, id, records[id].weapons.pack()])


func arrange(id: int, move: int, a: int, b: int) -> void:
	if not mode.can_arrange:
		return
	var weapons: WeaponState = records[id].weapons
	var before: Vector2i = Vector2i(weapons.current(), weapons.scope_item())
	var dropped: Variant = weapons.arrange(move, a, b)
	if dropped is Array and not dropped.is_empty():
		var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _arena.fighters[id].yaw) * 0.8
		_drop(dropped, _arena.fighters[id].network_position() + ahead)
	_send_bag(id)
	if Vector2i(weapons.current(), weapons.scope_item()) != before:
		_show_weapon(id)


# --- Shots -------------------------------------------------------------------

## Tick is the last snapshot the shooter had seen, or -1 when shooting on the host.
func fire(id: int, weapon_id: int, origin: Vector3, direction: Vector3, tick: int = -1) -> bool:
	var record: Record = records[id]
	var fighter: Fighter = _arena.fighters[id]
	if not running or not record.alive or fighter.driving or fighter.is_dropping() or mode.is_busy(id) \
			or record.weapons.current() != weapon_id:
		return false
	if not origin.is_finite() or not _is_direction(direction):
		return false
	var eye: Vector3 = fighter.network_position() + fighter.eye()
	if origin.distance_to(eye) > MAX_ORIGIN_ERROR or wall_between(eye, origin):
		return false
	var spread: float = record.weapons.spread(_now, fighter, _now < record.aimed_until)
	if not record.weapons.try_fire(_now, TIMING_TOLERANCE, LATE_SHOTS if id > 1 else 0.0):
		return false
	record.protected_until = 0.0
	_cancel_healing(id)
	var weapon: Weapon = Weapon.of(weapon_id)
	var ends: PackedVector3Array = []
	var hits: PackedInt32Array = []
	var damage: Dictionary[int, float] = {}
	var zones: Dictionary[int, int] = {} # The best one, when pellets hit several.
	for i: int in weapon.pellets:
		var aim: Vector3 = _spread(direction.normalized(), spread)
		var hit: Dictionary = _trace(id, origin, origin + aim * weapon.reach, tick)
		ends.append(hit["end"])
		var distance: float = origin.distance_to(hit["end"])
		var victim: int = hit["id"]
		hits.append(victim)
		hits.append(hit["zone"] if victim != 0 and can_harm(victim, id) else -1)
		if victim != 0:
			damage[victim] = damage.get(victim, 0.0) + HitZone.damage(weapon, distance, hit["zone"])
			zones[victim] = mini(zones.get(victim, HitZone.LEGS), hit["zone"])
		elif hit["barrel"] >= 0:
			_hurt_barrel(hit["barrel"], id, roundi(weapon.damage_at(distance)))
	Net.send_event([Messages.Event.SHOT, id, weapon_id, ends, hits])
	for victim: int in damage:
		hurt(victim, id, roundi(damage[victim]), weapon_id, zones[victim])
	return true


func wall_between(from: Vector3, to: Vector3) -> bool:
	return not _wall_hit(from, to).is_empty()


func _wall_hit(from: Vector3, to: Vector3) -> Dictionary:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, 1)
	return _arena.get_world_3d().direct_space_state.intersect_ray(query)


func _trace(shooter: int, from: Vector3, to: Vector3, tick: int) -> Dictionary:
	var wall: Dictionary = _wall_hit(from, to)
	var end: Vector3 = wall.get("position", to)
	var best: float = from.distance_to(end)
	var result: Dictionary = {"id": 0, "zone": HitZone.CHEST,
			"barrel": _arena.map.barrels.find(wall.get("collider"))}
	for id: int in records:
		if id == shooter or not records[id].alive:
			continue
		var fighter: Fighter = _arena.fighters[id]
		var feet: Vector3 = _position_at(id, tick)
		var middle: Vector3 = feet + fighter.head()
		var near: Vector3 = Geometry3D.get_closest_point_to_segment(middle, from, end)
		var head: bool = near.distance_to(middle) <= HEAD_RADIUS
		var zone: int = HitZone.HEAD
		if not head:
			var body: PackedVector3Array = fighter.body_line(feet)
			var points: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
					from, end, body[0], body[1])
			var away: float = points[0].distance_to(points[1])
			if away > HIT_RADIUS:
				continue
			near = points[0]
			zone = HitZone.of_body(fighter, feet, near, away)
		if from.distance_to(near) < best:
			best = from.distance_to(near)
			result = {"id": id, "zone": zone, "barrel": -1}
	result["end"] = from + (to - from).normalized() * best
	return result


## Where the shooter saw this fighter.
func _position_at(id: int, tick: int) -> Vector3:
	if tick >= 0 and not _history.is_empty():
		var seen: int = clampi(tick - DRAW_DELAY, _latest_tick - MAX_REWIND, _latest_tick)
		var past: Dictionary = _history.get(seen, {})
		if past.has(id):
			return past[id]
	return _arena.fighters[id].position


func _remember(tick: int, ids: PackedInt32Array, states: PackedFloat32Array) -> void:
	var positions: Dictionary = {}
	for i: int in ids.size():
		var at: int = i * NetConfig.STATE_SIZE
		positions[ids[i]] = Vector3(states[at], states[at + 1], states[at + 2])
	_history[tick] = positions
	_latest_tick = tick
	_history.erase(tick - MAX_REWIND - 1)


func _spread(direction: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return direction
	var side: Vector3 = direction.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT
	var tilt: float = deg_to_rad(degrees) * sqrt(randf())
	return direction.rotated(side, tilt).rotated(direction, randf() * TAU).normalized()


# --- Grenades and barrels ------------------------------------------------------

## The whole flight is worked out at once, so every device shows the same one.
func throw_grenade(id: int, direction: Vector3) -> bool:
	var record: Record = records[id]
	var fighter: Fighter = _arena.fighters[id]
	if not running or not record.alive or fighter.driving or fighter.is_dropping() or mode.is_busy(id) \
			or record.weapons.grenades <= 0 \
			or _now < record.next_throw or not _is_direction(direction):
		return false
	record.weapons.grenades -= 1
	record.next_throw = _now + THROW_INTERVAL
	record.protected_until = 0.0
	_cancel_healing(id)
	var path: PackedVector3Array = flight(fighter.network_position() + fighter.eye(),
			direction.normalized())
	_grenades.append([_now + FUSE, id, path[-1]])
	Net.send_event([Messages.Event.THROWN, id, path])
	return true


func flight(at: Vector3, direction: Vector3) -> PackedVector3Array:
	const STEPS: int = 3
	var step: float = FUSE / (PATH_POINTS * STEPS)
	var velocity: Vector3 = direction * THROW_SPEED + Vector3.UP * 3.0
	var path: PackedVector3Array = [at]
	for i: int in PATH_POINTS * STEPS:
		velocity.y -= GRENADE_GRAVITY * step
		var next: Vector3 = at + velocity * step
		var hit: Dictionary = _wall_hit(at, next)
		if hit:
			velocity = velocity.bounce(hit["normal"]) * 0.45
			next = hit["position"] + hit["normal"] * 0.08
		var soil: float = _arena.map.soil_at(next.x, next.z) + GRENADE_SIZE
		if next.y < soil: # Fast ones slip through a slope between two rays.
			next.y = soil
			if velocity.y < 0.0:
				velocity = velocity.bounce(_arena.map.ground_normal(next.x, next.z)) * 0.45
		at = next
		if i % STEPS == STEPS - 1:
			path.append(at)
	return path


func _check_grenades() -> void:
	while not _grenades.is_empty() and _grenades[0][0] <= _now:
		var grenade: Array = _grenades.pop_front()
		_blast(grenade[1], grenade[2])


func _blast(thrower: int, at: Vector3) -> void:
	Net.send_event([Messages.Event.BLAST, thrower, at])
	var weapon: Weapon = Weapon.of(Weapon.Id.GRENADE)
	var from: Vector3 = at + Vector3.UP * 0.2
	for id: int in records.keys():
		var body: Vector3 = _arena.fighters[id].position + _arena.fighters[id].chest()
		var strength: float = 1.0 - from.distance_to(body) / weapon.reach
		if strength > 0.0 and not wall_between(from, body):
			hurt(id, thrower, ceili(weapon.damage * strength), Weapon.Id.GRENADE)
	for i: int in _barrel_health.size():
		var barrel: Vector3 = _arena.map.barrels[i].position
		if _barrel_health[i] > 0 and from.distance_to(barrel) < weapon.reach * 0.7:
			_hurt_barrel(i, thrower, BARREL_HEALTH)


func _hurt_barrel(index: int, attacker: int, amount: int) -> void:
	if _barrel_health[index] <= 0:
		return
	_barrel_health[index] -= amount
	if _barrel_health[index] <= 0:
		_barrel_back_at[index] = _now + BARREL_TIME
		Net.send_event([Messages.Event.BARREL, index, false])
		_blast(attacker, _arena.map.barrels[index].position + Vector3.UP * 0.4)


func _check_barrels() -> void:
	for i: int in _barrel_health.size():
		if _barrel_health[i] <= 0 and _now >= _barrel_back_at[i] \
				and _nearest_distance(_arena.map.barrels[i].position) > 2.0:
			_barrel_health[i] = BARREL_HEALTH
			Net.send_event([Messages.Event.BARREL, i, true])


# --- Health ------------------------------------------------------------------

## Attacker 0 means nobody, for example a danger zone; weapon_id is then ignored.
func hurt(victim: int, attacker: int, amount: int, weapon_id: int, zone: int = HitZone.CHEST) -> void:
	var record: Record = records[victim]
	if not running or not record.alive or not can_harm(victim, attacker):
		return
	record.health = maxi(record.health - amount, 0)
	Net.send_event([Messages.Event.HEALTH, victim, record.health, attacker, zone])
	if record.health > 0:
		return
	record.alive = false
	record.respawn_at = _now + mode.respawn_time
	record.healed_at = 0.0
	_leave_vehicle(victim)
	Net.send_event([Messages.Event.DIED, victim, attacker, weapon_id])
	if mode.drops_belongings:
		_drop_belongings(victim)
	_check_end()


## Own grenades always hurt.
func can_harm(victim: int, attacker: int) -> bool:
	return _now >= records[victim].protected_until and not _arena.fighters[victim].is_dropping() \
			and (attacker == victim or attacker == 0 or mode.are_enemies(attacker, victim))


func start_healing(id: int) -> void:
	var record: Record = records[id]
	if record.weapons.medkits > 0 and record.health < MAX_HEALTH and record.healed_at == 0.0 \
			and not _arena.fighters[id].driving and not _arena.fighters[id].is_dropping() and not mode.is_busy(id):
		record.healed_at = _now + HEAL_TIME
		Net.send_event([Messages.Event.HEALING, id, true])
	else:
		_cancel_healing(id) # Pressing again stops, like closing a door again.


func _cancel_healing(id: int) -> void:
	if records[id].healed_at > 0.0:
		records[id].healed_at = 0.0
		Net.send_event([Messages.Event.HEALING, id, false])


func _finish_healing(id: int) -> void:
	_cancel_healing(id)
	records[id].weapons.medkits -= 1
	_heal(id)
	_send_bag(id)


func _heal(id: int) -> bool:
	if records[id].health >= MAX_HEALTH:
		return false
	records[id].health = mini(records[id].health + HEAL, MAX_HEALTH)
	Net.send_event([Messages.Event.HEALTH, id, records[id].health, 0, HitZone.CHEST])
	return true


## For modes that change what somebody carries in the middle of a life.
func rearm(id: int) -> void:
	var weapons: WeaponState = records[id].weapons
	var shots: int = weapons.shots # The device of the player counts on; see WeaponState.unpack.
	weapons.reset()
	mode.equip_player(id, weapons)
	weapons.shots = shots
	_cancel_healing(id)
	_show_weapon(id)
	_send_bag(id)


## Everybody appears again, at the given index of map.spawns, and the map is as at the start.
func new_round(places: Dictionary[int, int]) -> void:
	Net.send_event([Messages.Event.ROUND])
	_grenades.clear()
	for loot_id: int in loot.keys():
		_remove_loot(loot_id)
	for i: int in _pad_ready_at.size():
		if _pad_ready_at[i] > 0.0 and _first_pad_time(i) == 0.0:
			_pad_ready_at[i] = 0.0
			Net.send_event([Messages.Event.PAD, i, true])
	for i: int in _arena.map.doors.size():
		if _arena.map.doors[i].is_open:
			Net.send_event([Messages.Event.DOOR, i, false])
	for i: int in _barrel_health.size():
		if _barrel_health[i] <= 0:
			_barrel_back_at[i] = _now # Back as soon as nobody stands there.
	for id: int in records.keys():
		_leave_vehicle(id)
		_cancel_healing(id)
		_respawn(id, places.get(id, -1))


## Spawn -1 takes the safest one.
func _respawn(id: int, spawn: int = -1) -> void:
	if spawn < 0:
		spawn = _safest_spawn(id)
	records[id] = _new_record(id)
	records[id].protected_until = _now + mode.protection_time
	_allow_jump(id, _arena.map.spawns[spawn].origin)
	Net.send_event([Messages.Event.SPAWN, id, spawn])
	_send_bag(id)


## The spawn whose nearest living enemy is farthest away. None is right next to a friend.
func _safest_spawn(id: int) -> int:
	var best: int = 0
	var best_distance: float = -1.0
	for i: int in mode.spawns_for(_arena.map, id):
		var at: Vector3 = _arena.map.spawns[i].origin
		var nearest: float = INF
		for other: int in records:
			if other != id and records[other].alive and mode.are_enemies(id, other):
				nearest = minf(nearest, at.distance_to(_arena.fighters[other].position))
		nearest = minf(nearest, 1000.0)
		if _nearest_distance(at, id) < 1.2:
			nearest *= 0.1
		if nearest > best_distance:
			best_distance = nearest
			best = i
	return best


func _nearest_distance(to: Vector3, skip: int = 0) -> float:
	var nearest: float = INF
	for id: int in records:
		if id != skip and records[id].alive:
			nearest = minf(nearest, to.distance_to(_arena.fighters[id].position))
	return nearest


# --- Items ---------------------------------------------------------------------

func _check_pads() -> void:
	for i: int in _pad_ready_at.size():
		if _pad_ready_at[i] > _now:
			continue
		if _pad_ready_at[i] > 0.0:
			_pad_ready_at[i] = 0.0
			Net.send_event([Messages.Event.PAD, i, true])
		# People ask for items themselves; bots take what they walk over.
		for id: int in records:
			if id < 0 and records[id].alive and _arena.fighters[id].position.distance_to(
					_arena.map.pads[i][1]) < PICKUP_DISTANCE and pick(id, i):
				break


func pick(id: int, loot_id: int) -> bool:
	var is_pad: bool = loot_id >= 0 and loot_id < _pad_ready_at.size()
	if is_pad and not pad_available(loot_id) or not is_pad and not loot.has(loot_id):
		return false
	var thing: Loot = loot.get(loot_id)
	var item: int = _arena.map.pads[loot_id][0] if is_pad else thing.item
	var at: Vector3 = _arena.map.pads[loot_id][1] if is_pad else thing.at
	if _arena.fighters[id].network_position().distance_to(at) > REACH or _arena.fighters[id].driving \
			or _arena.fighters[id].is_dropping():
		return false
	var weapons: WeaponState = records[id].weapons
	var scope: int = weapons.scope_item()
	if item == ArenaMap.HEALTH_PAD:
		if not _heal(id):
			return false
	elif Item.is_gun(item):
		if weapons.has_gun(item) and not weapons.wants(item) or id < 0 and weapons.current() == item:
			return false
		var dropped: Array = weapons.take(item, thing.rounds if thing else -1, thing.parts if thing else {})
		if dropped and id > 0: # Bots would leave a trail of rifles.
			_drop(dropped, _arena.fighters[id].network_position())
	elif id < 0 and (item != Item.MEDKIT or not mode.bots_careful) or not weapons.give(item):
		return false
	if is_pad:
		_pad_ready_at[loot_id] = _now + mode.pad_time
		Net.send_event([Messages.Event.PAD, loot_id, false])
	else:
		_remove_loot(loot_id)
	_cancel_healing(id)
	Net.send_event([Messages.Event.PICKUP, id, item])
	if Item.is_gun(item) or weapons.scope_item() != scope:
		_show_weapon(id)
	_send_bag(id)
	return true


## thing: [item, rounds, parts], as WeaponState gives it back.
func _drop(thing: Array, at: Vector3) -> void:
	if loot.size() >= MAX_LOOT:
		_remove_loot(loot.keys()[0])
	var new: Loot = Loot.new()
	new.item = thing[0]
	new.rounds = thing[1]
	new.parts = thing[2]
	new.at = Vector3(at.x, _arena.map.floor_at(at), at.z)
	# It may lie on top of something.
	new.at.y = (_wall_hit(at + Vector3.UP, new.at + Vector3.DOWN) as Dictionary).get("position", new.at).y
	new.until = _now + LOOT_TIME
	loot[_next_loot] = new
	Net.send_event([Messages.Event.LOOT, _next_loot, new.item, new.at])
	_next_loot += 1


func _remove_loot(loot_id: int) -> void:
	loot.erase(loot_id)
	Net.send_event([Messages.Event.LOOT_GONE, loot_id])


func _check_loot() -> void:
	for loot_id: int in loot.keys():
		if _now > loot[loot_id].until:
			_remove_loot(loot_id)


func _drop_belongings(id: int) -> void:
	var weapons: WeaponState = records[id].weapons
	var at: Vector3 = _arena.fighters[id].network_position()
	if weapons.slot != WeaponState.PISTOL_SLOT:
		_drop([weapons.current(), weapons.ammo(), weapons.parts[weapons.slot]], at)
	_drop([Item.AMMO, -1, {}], at + Vector3(0.7, 0.0, 0.0))


# --- Doors and vehicles ----------------------------------------------------------

func use_door(id: int, index: int) -> void:
	if index < 0 or index >= _arena.map.doors.size():
		return
	var door: Door = _arena.map.doors[index]
	if _arena.fighters[id].network_position().distance_to(door.position) > REACH:
		return
	# A closing door must not trap anybody.
	if not door.is_open or _nearest_distance(door.position) > 0.9:
		Net.send_event([Messages.Event.DOOR, index, not door.is_open])


func _open_doors_for_bots() -> void:
	for i: int in _arena.map.doors.size():
		var door: Door = _arena.map.doors[i]
		if door.is_open:
			continue
		for id: int in records:
			if id < 0 and records[id].alive \
					and _arena.fighters[id].position.distance_to(door.position) < 1.8:
				Net.send_event([Messages.Event.DOOR, i, true])
				break


func use_vehicle(id: int, index: int) -> void:
	if index < 0:
		_leave_vehicle(id)
		return
	if index >= _arena.vehicles.size() or _arena.fighters[id].driving:
		return
	var vehicle: Vehicle = _arena.vehicles[index]
	if vehicle.driver or _arena.fighters[id].network_position().distance_to(vehicle.position) > VEHICLE_REACH:
		return
	_cancel_healing(id)
	_allow_jump(id, vehicle.position)
	_arena.map.set_blocked(vehicle.position, Vehicle.CLEARANCE, false)
	Net.send_event([Messages.Event.VEHICLE, index, id, vehicle.position, vehicle.rotation.y])


func _leave_vehicle(id: int) -> void:
	for i: int in _arena.vehicles.size():
		if _arena.vehicles[i].driver and _arena.vehicles[i].driver.id == id:
			var fighter: Fighter = _arena.fighters[id]
			var at: Vector3 = fighter.network_position()
			_arena.map.set_blocked(at, Vehicle.CLEARANCE, true)
			Net.send_event([Messages.Event.VEHICLE, i, 0, at, fighter.yaw])


func _check_vehicles() -> void:
	for vehicle: Vehicle in _arena.vehicles:
		if vehicle.driver == null or vehicle.speed < RAM_SPEED:
			continue
		for id: int in records.keys():
			var record: Record = records[id]
			if id != vehicle.driver.id and record.alive and _now >= record.next_ram \
					and _arena.fighters[id].position.distance_to(vehicle.position) < 1.7:
				record.next_ram = _now + 1.0
				hurt(id, vehicle.driver.id, RAM_DAMAGE, Weapon.Id.RAM)


## Seconds since the match began, as used for everything here.
func now() -> float:
	return _now


## For modes: send something to every copy of the mode.
func tell(news: Array) -> void:
	Net.send_event([Messages.Event.MODE, news])


func _check_end() -> void:
	if _now >= mode.match_time or mode.is_over(self, _arena.score):
		_end()


func _end() -> void:
	if running:
		running = false
		Net.send_event([Messages.Event.END])
