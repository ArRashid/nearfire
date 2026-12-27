class_name BattleRoyale
extends GameMode
## Everybody jumps from a plane with a pistol and one life. A storm closes in; the last one
## alive wins.

## What the host tells the others, as [News, ...].
enum News {
	STAGE, ## stage, circle it starts from, circle it leads to (x, z, radius), time left when it began
	PLANE, ## from, to, seconds until the door opens, time left when it started; see AirDrop
	LANDED, ## id, position; the host put somebody on the ground who did not answer
}

## seconds until the storm moves, seconds it moves, damage per second. Together they last
## PLANNED_TIME; other lengths stretch or shrink them. The radii are in ArenaMap.circles.
const STAGES: Array[Array] = [
	[120.0, 45.0, 2],
	[90.0, 40.0, 4],
	[75.0, 40.0, 6],
	[60.0, 40.0, 9],
	[45.0, 45.0, 14],
]
const PLANNED_TIME: float = 600.0
## Bots look for trouble more and more, so matches neither end at once nor drag on.
const BOT_SIGHT: Array[float] = [8.0, 11.0, 15.0, 22.0, 34.0]
## With only the pistol, bots look for a weapon first.
const UNARMED_SIGHT: float = 5.0
const BOT_ROAM: Array[float] = [5.0, 8.0, 12.0, 20.0, 40.0]
const BOT_REST: Array[float] = [70.0, 45.0, 25.0, 12.0, 3.0]
## Seconds after the drop in which nobody can be hurt, to find a weapon.
const PEACE: float = 15.0
## Seconds until bots notice others from as far away as the map says.
const NOTICE_TIME: float = 260.0
const WARN_EVERY: float = 3.0

## For tests and pictures: everybody starts on the ground.
static var skip_drop: bool = false

## x, z, radius: where the current stage starts, and where it leads.
var from_zone: Vector3 = Vector3(0.0, 0.0, INF)
var to_zone: Vector3 = Vector3(0.0, 0.0, INF)
var stage: int = -1

var _arena: Arena
var _map: ZoneMap
## Time left in the match when this stage began.
var _began: float = 0.0
var _announced: bool = false
var _hurt_clock: float = 0.0
var _warn_clock: float = 0.0


func _init() -> void:
	title = "Battle Royale"
	home_map = &"valley"
	match_time = PLANNED_TIME
	respawns = false
	reveals_others = false
	protection_time = PEACE
	pad_time = INF
	bots_careful = true


func description() -> String:
	return "One life. Jump, find weapons, stay out of the storm. %d minutes at most." % int(match_time / 60.0)


func equip(weapons: WeaponState) -> void:
	weapons.strip()


func set_up(arena: Arena) -> void:
	_arena = arena
	from_zone.z = arena.map.circles[0]
	to_zone.z = arena.map.circles[0]
	_began = arena.time_left
	var storm: Storm = Storm.new()
	storm.mode = self
	storm.arena = arena
	arena.add_child(storm)
	_map = arena.hud().combat.small_map
	_map.has_zone = true
	if skip_drop:
		return
	airdrop = AirDrop.new(arena)
	airdrop.start()
	protection_time = _peace()
	var view: DropView = DropView.new()
	view.arena = arena
	view.airdrop = airdrop
	arena.add_child(view)


func ranking(score: ScoreBoard) -> Array[int]:
	var ids: Array[int] = score.ranking()
	var places: Dictionary[int, int] = {}
	for i: int in ids.size():
		var out: int = score.fallen.find(ids[i])
		places[ids[i]] = ids.size() + ids.size() - i if out < 0 else out
	ids.sort_custom(func(a: int, b: int) -> bool: return places[a] > places[b])
	return ids


func status(score: ScoreBoard, me: int) -> Array[String]:
	return [str(score.kills.size() - score.fallen.size()), "alive", str(score.kills.get(me, 0)), "eliminated"]


func death_note(arena: Arena) -> String:
	var alive: int = arena.fighters.values().filter(func(f: Fighter) -> bool: return f.alive).size()
	return "Place %d of %d" % [alive + 1, arena.fighters.size()]


func news_line() -> String:
	if stage < 0:
		return ""
	var me: Fighter = _arena.controller.fighter if _arena.controller else null
	if me and me.drop == Fighter.Drop.PLANE:
		var opens: float = airdrop.opens - airdrop.age()
		return "Over the map in %d s" % ceili(opens) if opens > 0.0 \
				else "Jump where you like, %d s left" % ceili(maxf(airdrop.seconds - airdrop.age(), 0.0))
	var peace: float = _peace() - (match_time - _arena.time_left)
	if peace > 0.0:
		return "Peace for %d s, find a weapon" % ceili(peace)
	var wait: float = _wait_time() - _age()
	return "Storm in %d:%02d" % [ceili(wait) / 60, ceili(wait) % 60] if wait > 0.0 else "The storm is moving"


func is_over(_referee: Referee, score: ScoreBoard) -> bool:
	return score.kills.size() - score.fallen.size() <= 1


# --- Storm -----------------------------------------------------------------------

## x, z, radius of the safe circle right now.
func zone() -> Vector3:
	if stage < 0:
		return from_zone
	return from_zone.lerp(to_zone, clampf((_age() - _wait_time()) / _move_time(), 0.0, 1.0))


## True while the storm moves.
func is_closing() -> bool:
	return stage >= 0 and _age() >= _wait_time() and _age() < _wait_time() + _move_time()


## Metres outside the safe circle; negative inside.
func depth(at: Vector3) -> float:
	var now: Vector3 = zone()
	return Vector2(at.x - now.x, at.z - now.y).length() - now.z


## Bots turn back a little before the edge, and do not patrol where the storm will be.
func is_danger(at: Vector3, soon: bool = false) -> bool:
	if soon:
		return Vector2(at.x - to_zone.x, at.z - to_zone.y).length() > to_zone.z
	return depth(at) > -minf(3.0, zone().z * 0.3)


func bot_sight(armed: bool) -> float:
	if match_time - _arena.time_left < _peace():
		return 0.0
	if not armed:
		return UNARMED_SIGHT * _arena.map.bot_reach
	return maxf(BOT_SIGHT[maxi(stage, 0)] * _arena.map.bot_reach,
			_arena.map.bot_notice * clampf((match_time - _arena.time_left) / (NOTICE_TIME * _pace()), 0.0, 1.0))


func bot_roam() -> float:
	return BOT_ROAM[maxi(stage, 0)] * _arena.map.bot_reach


func bot_rest() -> float:
	return BOT_REST[maxi(stage, 0)] * minf(_pace(), 1.5) * randf_range(0.4, 1.0) / (_arena.map.bot_reach if stage > 1 else 1.0)


func refuge() -> Vector3:
	var spot: Vector2 = Vector2.from_angle(randf() * TAU) * randf() * to_zone.z * 0.7
	return _arena.map.on_ground(Vector3(to_zone.x + spot.x, 0.0, to_zone.y + spot.y))


func tick(referee: Referee, delta: float) -> void:
	if airdrop:
		if not airdrop.ready:
			airdrop.watch_over(referee)
			var line: Array = airdrop.pick_line()
			referee.tell([News.PLANE, line[0], line[1], line[2], _arena.time_left])
		airdrop.check_late(referee)
	if stage < 0 or stage < STAGES.size() - 1 and _age() >= _wait_time() + _move_time():
		_start_stage(referee)
	_hurt_clock += delta
	if _hurt_clock < 1.0:
		return
	_hurt_clock -= 1.0
	for id: int in referee.records.keys():
		var fighter: Fighter = _arena.fighters[id]
		if referee.is_alive(id) and depth(fighter.network_position()) > 0.0:
			referee.hurt(id, 0, STAGES[stage][2], -1)


func on_told(arena: Arena, news: Array) -> void:
	match news[0]:
		News.STAGE:
			_enter_stage(arena, news[1], news[2], news[3], news[4])
		News.PLANE:
			airdrop.set_line(news[1], news[2], news[3], news[4])
		News.LANDED:
			if arena.fighters.has(news[1]):
				arena.fighters[news[1]].put_down(news[2])


func _enter_stage(arena: Arena, number: int, start: Vector3, end: Vector3, began: float) -> void:
	stage = number
	from_zone = start
	to_zone = end
	_began = began
	_announced = false
	if stage > 0:
		arena.announce("New safe zone on the map")


## Every device, every frame.
func show(delta: float) -> void:
	var me: Fighter = _arena.controller.viewed
	_map.zone = zone()
	_map.next_zone = to_zone
	_map.closing = is_closing()
	if stage >= 0 and not _announced and _age() >= _wait_time() and _arena.time_left > 0.0:
		_announced = true
		_arena.announce("The storm is moving")
	_warn_clock -= delta
	if _warn_clock <= 0.0 and not me.is_dropping() and me.role == Fighter.Role.LOCAL and me.alive and depth(me.position) > 0.0:
		_warn_clock = WARN_EVERY
		_arena.hud().combat.say("You are in the storm! Follow the map.")


func _start_stage(referee: Referee) -> void:
	var radius: float = _arena.map.circles[stage + 2]
	var middle: Vector2 = Vector2(to_zone.x, to_zone.y)
	# The next circle lies inside this one and never far outside the map.
	middle += Vector2.from_angle(randf() * TAU) * sqrt(randf()) * (minf(to_zone.z, _arena.map.half) - radius)
	middle = middle.limit_length(_arena.map.half * 0.6)
	# The storm does not count the way down.
	var began: float = _arena.time_left - (_drop_time() if stage < 0 else 0.0)
	referee.tell([News.STAGE, stage + 1, to_zone, Vector3(middle.x, middle.y, radius), began])


## Seconds until most people have landed, and until somebody can be hurt.
func _drop_time() -> float:
	return airdrop.total_time() if airdrop else 0.0


func _peace() -> float:
	return _drop_time() + PEACE


## 1 for the planned length, 2 for twice as long. All stages together give the time for the drop.
func _pace() -> float:
	return (match_time - _drop_time()) / PLANNED_TIME


## Seconds until the storm of this stage moves, and seconds it moves.
func _wait_time() -> float:
	return STAGES[stage][0] * _pace()


func _move_time() -> float:
	return STAGES[stage][1] * _pace()


func _age() -> float:
	return _began - _arena.time_left
