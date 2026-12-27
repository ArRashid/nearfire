class_name BombHost
extends RefCounted
## Host only. Runs the rounds of Bomb: who has the bomb, who plants and defuses it, who wins.

var _mode: BombMode
var _arena: Arena
var _bots: BombBots
## Where somebody began to work, and where the carrier was last.
var _work_at: Vector3 = Vector3.ZERO
var _carrier_at: Vector3 = Vector3.ZERO


func _init(mode: BombMode, arena: Arena, bots: BombBots) -> void:
	_mode = mode
	_arena = arena
	_bots = bots


func tick(referee: Referee, delta: float) -> void:
	if _mode.round_index < 0:
		_start_round(referee)
		return
	if _mode.phase == BombMode.Phase.OVER:
		if _arena.time_left <= _mode._ends and not _mode.is_decided() and _arena.time_left > 0.0:
			_start_round(referee)
		return
	_follow_bomb(referee)
	if _mode.is_preparing():
		return
	_check_work(referee)
	_check_round(referee)
	_bots.tick(referee, delta)


func _start_round(referee: Referee) -> void:
	var number: int = _mode.round_index + 1
	if number > 0:
		referee.new_round(_mode._places(_arena.map, referee.records.keys(), number))
	var able: Array = referee.records.keys().filter(func(id: int) -> bool: return _mode.team_of(id) == _mode.attackers_in(number))
	if able.is_empty(): # The match is about to end.
		return
	var people: Array = able.filter(func(id: int) -> bool: return id > 0)
	if people and randf() < BombMode.PERSON_FIRST:
		able = people
	_bots.new_round()
	_say(referee, BombMode.News.ROUND, able.pick_random(), number, Vector3.ZERO, _arena.time_left - BombMode.PREPARATION)


func _say(referee: Referee, what: BombMode.News, id: int, number: int = 0, place: Vector3 = Vector3.ZERO,
		seconds: float = 0.0) -> void:
	referee.tell([what, id, number, place, seconds])


func _follow_bomb(referee: Referee) -> void:
	if _mode.carrier != 0:
		if referee.is_alive(_mode.carrier):
			_carrier_at = _arena.fighters[_mode.carrier].network_position()
		else:
			_say(referee, BombMode.News.DROPPED, 0, 0, _resting_place(_carrier_at))
	elif _mode.phase == BombMode.Phase.ROUND:
		for id: int in referee.records:
			if _mode.is_attacker(id) and referee.is_alive(id) \
					and _mode._is_near(_arena.fighters[id].network_position(), _mode.bomb_at, BombMode.TAKE_REACH):
				_say(referee, BombMode.News.TAKEN, id)
				return


## On the ground, where everybody gets to.
func _resting_place(at: Vector3) -> Vector3:
	var way: PackedVector3Array = _arena.map.path_between(at, at)
	if way and Vector2(way[0].x - at.x, way[0].z - at.z).length() > 1.0:
		at = way[0]
	return Vector3(at.x, _arena.map.floor_at(at), at.z)


func start_work(referee: Referee, id: int) -> void:
	var kind: BombMode.Work = _mode.work_for(_arena.fighters[id])
	if kind == BombMode.Work.NONE:
		return
	referee._cancel_healing(id)
	_work_at = _arena.fighters[id].network_position()
	_say(referee, BombMode.News.WORK, id, kind, _work_at, _arena.time_left - _mode.work_time(kind))


func stop_work(referee: Referee) -> void:
	_say(referee, BombMode.News.WORK, 0)


func _check_work(referee: Referee) -> void:
	if _mode.worker == 0:
		return
	var fighter: Fighter = _arena.fighters.get(_mode.worker)
	if not referee.is_alive(_mode.worker) or fighter == null or fighter.driving \
			or not _mode._is_near(fighter.network_position(), _work_at, BombMode.STAND_STILL):
		stop_work(referee)
	elif _arena.time_left <= _mode._work_ends:
		if _mode.work == BombMode.Work.DEFUSE:
			_end_round(referee, BombMode.End.DEFUSED)
			return
		var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, fighter.yaw) * 0.55
		var chest: Vector3 = _work_at + Vector3.UP * 0.5
		var at: Vector3 = _work_at + (Vector3.ZERO if _mode._is_wall_between(chest, chest + ahead * 1.5) else ahead)
		_say(referee, BombMode.News.PLANTED, _mode.worker, _mode.site_at(_work_at), Vector3(at.x, _arena.map.floor_at(at), at.z),
				_arena.time_left - BombMode.FUSE)


func _check_round(referee: Referee) -> void:
	if _mode.phase == BombMode.Phase.OVER:
		return
	var alive: Array[int] = [0, 0]
	for id: int in referee.records:
		if referee.is_alive(id):
			alive[_mode.team_of(id)] += 1
	if _mode.phase == BombMode.Phase.ROUND and alive[_mode.attackers] == 0:
		_end_round(referee, BombMode.End.ATTACKERS_OUT)
	elif alive[1 - _mode.attackers] == 0:
		_end_round(referee, BombMode.End.DEFENDERS_OUT)
	elif _arena.time_left <= _mode._ends:
		_end_round(referee, BombMode.End.EXPLODED if _mode.phase == BombMode.Phase.PLANTED else BombMode.End.TIME)


func _end_round(referee: Referee, how: BombMode.End) -> void:
	_say(referee, BombMode.News.OVER, 0, how, Vector3.ZERO, _arena.time_left - BombMode.PAUSE)
	if how != BombMode.End.EXPLODED:
		return
	var from: Vector3 = _mode.bomb_at + Vector3.UP * 0.5
	for id: int in referee.records.keys():
		var body: Vector3 = _arena.fighters[id].network_position() + _arena.fighters[id].chest()
		var strength: float = 1.0 - from.distance_to(body) / BombMode.BLAST_REACH
		if strength > 0.0:
			if _mode._is_wall_between(from, body):
				strength *= BombMode.BEHIND_WALL
			referee.hurt(id, 0, ceili(BombMode.BLAST_DAMAGE * strength), -1)
