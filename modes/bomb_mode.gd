class_name BombMode
extends TeamMode
## Two teams, one life per round. One attacker carries a bomb to A or B and plants it; the
## defenders stop them or defuse it. The sides change once. BombHost decides, BombBots plays for
## bots, and BombView shows it.

enum Phase { ROUND, PLANTED, OVER }
enum Work { NONE, PLANT, DEFUSE }
## How a round ends.
enum End { ATTACKERS_OUT, DEFENDERS_OUT, TIME, EXPLODED, DEFUSED }
## What the host tells: always [News, player id, number, place, seconds left in the match when
## it ends]. What a kind does not need is 0.
enum News {
	ROUND, ## carrier, number of the round from 0, -, end of the preparation
	TAKEN, ## new carrier
	DROPPED, ## -, -, where
	WORK, ## who or 0 when it stopped, Work, where, when it is done
	PLANTED, ## who, site, where, explosion
	OVER, ## -, End, -, start of the next round
}

const PREPARATION: float = 5.0
const ROUND_TIME: float = 105.0
const FUSE: float = 40.0
const PAUSE: float = 5.0
## The last round is followed by the result a little sooner.
const LAST_PAUSE: float = 3.0
const PLANT_TIME: float = 4.0
const DEFUSE_TIME: float = 6.0
const SITE_RADIUS: float = 4.0
const DEFUSE_REACH: float = 1.8
const TAKE_REACH: float = 1.5
## Nobody plants on top of a container or takes a bomb from there.
const SAME_FLOOR: float = 0.7
## How far somebody may be pushed during the work.
const STAND_STILL: float = 0.7
const BLAST_REACH: float = 12.0
const BLAST_DAMAGE: float = 220.0
## Part of the blast that comes through a wall.
const BEHIND_WALL: float = 0.35
const MINUTES_PER_WIN: float = 3.0
## How often a person gets the bomb although there are bots.
const PERSON_FIRST: float = 0.5

var phase: Phase = Phase.ROUND
## From 0; -1 before the first one.
var round_index: int = -1
var attackers: int = 0
## 0 while nobody carries the bomb.
var carrier: int = 0
## On the ground, INF while it is carried.
var bomb_at: Vector3 = Vector3.INF
## Where it is planted: 0 for A, 1 for B.
var site: int = -1
var worker: int = 0
var work: Work = Work.NONE
var result: End = End.TIME

var _arena: Arena
var _view: BombView
var _bots: BombBots
## All of these are seconds left in the match, which is the same on every device.
var _starts: float = 0.0
var _ends: float = 0.0
var _work_ends: float = 0.0
## Decides; only used on the host.
var _host: BombHost


func _init() -> void:
	super._init()
	title = "Bomb"
	respawns = false
	reveals_others = false
	bots_careful = true
	set_minutes(15)


func description() -> String:
	return "Plant the bomb, or stop them. One life a round, first to %d rounds." % limit


func set_minutes(minutes: int) -> void:
	super.set_minutes(minutes)
	limit = maxi(roundi(minutes / MINUTES_PER_WIN), 2)


func set_up(arena: Arena) -> void:
	super.set_up(arena)
	_arena = arena
	_view = BombView.new()
	_view.mode = self
	_view.arena = arena
	arena.add_child(_view)
	_bots = BombBots.new(self, arena)
	_host = BombHost.new(self, arena, _bots)


## Also says what the first round is about.
func _introduce() -> void:
	if is_instance_valid(_match) and _match.is_inside_tree() and not _match.finished and round_index == 0:
		_match.announce("Team %s. %s" % [NAMES[_my_team()], _view.order()])


# --- Sides and places --------------------------------------------------------------

## They change before the round in which somebody can win at the earliest.
func attackers_in(number: int) -> int:
	return 0 if number < limit - 1 else 1


## The spawns next to the bomb sites belong to the defenders, the far ones to the attackers.
func side_spawns(map: ArenaMap, attacking: bool) -> Array[int]:
	var middle: Vector3 = Vector3.ZERO
	for place: Vector3 in map.bomb_sites:
		middle += place / map.bomb_sites.size()
	var all: Array[int] = []
	all.assign(range(map.spawns.size()))
	all.sort_custom(func(a: int, b: int) -> bool:
		# Rounded: every device must come to the same order.
		var far_a: int = roundi(map.spawns[a].origin.distance_to(middle) * 10.0)
		var far_b: int = roundi(map.spawns[b].origin.distance_to(middle) * 10.0)
		return far_a < far_b or far_a == far_b and a < b)
	var half: int = all.size() / 2
	return all.slice(half) if attacking else all.slice(0, half)


func start_spawn(map: ArenaMap, order: PackedInt32Array, index: int) -> int:
	var ids: Array[int] = []
	ids.assign(order)
	return _places(map, ids, 0)[order[index]]


func _places(map: ArenaMap, ids: Array[int], number: int) -> Dictionary[int, int]:
	var places: Dictionary[int, int] = {}
	for team: int in teams:
		var own: Array[int] = side_spawns(map, team == attackers_in(number))
		var count: int = number # Not always the same place.
		for id: int in ids:
			if team_of(id) == team:
				places[id] = own[count % own.size()]
				count += 1
	return places


## 0 for A, 1 for B, -1 for neither.
func site_at(place: Vector3) -> int:
	for i: int in _arena.map.bomb_sites.size():
		if _is_near(place, _arena.map.bomb_sites[i], SITE_RADIUS):
			return i
	return -1


func _is_near(a: Vector3, b: Vector3, reach: float) -> bool:
	return absf(a.y - b.y) < SAME_FLOOR and Vector2(a.x - b.x, a.z - b.z).length() < reach


# --- What everybody may do ------------------------------------------------------------

func is_preparing() -> bool:
	return round_index < 0 or phase == Phase.ROUND and _arena.time_left > _starts


func is_attacker(id: int) -> bool:
	return team_of(id) == attackers


func is_busy(id: int) -> bool:
	return is_preparing() or worker == id


## What this player could do with the bomb here and now. The host and the button ask the same.
func work_for(fighter: Fighter) -> Work:
	if is_preparing() or worker != 0 or not fighter.alive or fighter.driving:
		return Work.NONE
	var at: Vector3 = fighter.network_position()
	if phase == Phase.ROUND and carrier == fighter.id and site_at(at) >= 0:
		return Work.PLANT
	if phase == Phase.PLANTED and not is_attacker(fighter.id) and _is_near(at, bomb_at, DEFUSE_REACH) \
			and not _is_wall_between(at + Vector3.UP * 0.8, bomb_at + Vector3.UP * 0.3):
		return Work.DEFUSE
	return Work.NONE


func _is_wall_between(from: Vector3, to: Vector3) -> bool:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, 1)
	return not _arena.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func offer(fighter: Fighter) -> String:
	if worker == fighter.id:
		return "Cancel"
	return ["", "Plant bomb", "Defuse bomb"][work_for(fighter)]


## Seconds of the current part of the round.
func clock(arena: Arena) -> float:
	var end: float = _ends
	if is_preparing():
		end = _starts
	return clampf(arena.time_left - end, 0.0, arena.time_left)


## 0 to 1.
func work_share() -> float:
	if worker == 0:
		return 0.0
	return clampf(1.0 - (_arena.time_left - _work_ends) / work_time(work), 0.0, 1.0)


static func work_time(kind: Work) -> float:
	return PLANT_TIME if kind == Work.PLANT else DEFUSE_TIME


func winner_of(end: End) -> int:
	return attackers if end == End.DEFENDERS_OUT or end == End.EXPLODED else 1 - attackers


func news_line() -> String:
	return _view.news_line()


func death_note(_arena_of: Arena) -> String:
	if phase == Phase.OVER and result == End.EXPLODED:
		return "Caught by the bomb"
	return "You are back in the next round" if phase != Phase.OVER else ""


func bot_task(id: int) -> Vector3:
	return _bots.task(id)


func bot_insists(id: int) -> bool:
	return phase != Phase.OVER and bot_task(id).is_finite()


func update_view(_arena_of: Arena, delta: float) -> void:
	_view.update(delta)


## Whoever was still fighting must not go on with it in the next round.
func on_spawned(arena: Arena, id: int) -> void:
	if arena._brains.has(id):
		arena._brains[id]._reset()


# --- Every device: what the host said ---------------------------------------------------

func on_told(_arena_of: Arena, news: Array) -> void:
	if news.size() != 5 or not (news[0] is int and news[1] is int and news[2] is int
			and news[3] is Vector3 and news[4] is float):
		return
	var id: int = news[1]
	var number: int = news[2]
	if news[0] != News.TAKEN and news[0] != News.DROPPED: # Everything else ends the work.
		_view.stop_work()
		worker = 0
		work = Work.NONE
	match news[0]:
		News.ROUND:
			round_index = number
			attackers = attackers_in(number)
			phase = Phase.ROUND
			carrier = id
			bomb_at = Vector3.INF
			site = -1
			_starts = news[4]
			_ends = _starts - ROUND_TIME
		News.TAKEN:
			carrier = id
			bomb_at = Vector3.INF
		News.DROPPED:
			carrier = 0
			bomb_at = news[3]
		News.WORK:
			worker = id
			work = clampi(number, Work.NONE, Work.DEFUSE) as Work
			_work_ends = news[4]
		News.PLANTED:
			phase = Phase.PLANTED
			carrier = 0
			bomb_at = news[3]
			site = clampi(number, 0, _arena.map.bomb_sites.size() - 1)
			_ends = news[4]
		News.OVER:
			phase = Phase.OVER
			result = clampi(number, 0, End.DEFUSED) as End
			team_score[winner_of(result)] += 1
			_ends = news[4]
	_view.show_news(news[0], id)


# --- Host only ------------------------------------------------------------------------

func is_over(referee: Referee, _score: ScoreBoard) -> bool:
	return is_team_gone(referee) or is_decided() and _arena.time_left <= _ends + PAUSE - LAST_PAUSE


func is_decided() -> bool:
	return phase == Phase.OVER and team_score.max() >= limit


func tick(referee: Referee, delta: float) -> void:
	_host.tick(referee, delta)


## Somebody pressed the button, or stops when it is pressed again.
func on_use(referee: Referee, id: int) -> void:
	if worker == id:
		_host.stop_work(referee)
	else:
		_host.start_work(referee, id)
