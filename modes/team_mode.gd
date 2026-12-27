class_name TeamMode
extends GameMode
## Base of all modes with two teams: who starts where, the score of the teams, who wins.

const NAMES: Array[String] = ["Blue", "Orange"]

## Seconds at the start in which the line below the clock names the team.
const INTRO: float = 12.0

## Points that win the match, 0 for none.
var limit: int = 0
## Points of each team. Change them the same way on every device: in on_died or on_told.
var team_score: Array[int] = [0, 0]

var _match: Arena


func _init() -> void:
	teams = 2


## The half of the spawns at one end of the map: end 0 lies around the first spawn, 1 opposite.
static func end_spawns(map: ArenaMap, end: int) -> Array[int]:
	var way: Vector3 = map.spawns[0].origin
	var all: Array[int] = []
	all.assign(range(map.spawns.size()))
	all.sort_custom(func(a: int, b: int) -> bool:
		return map.spawns[a].origin.dot(way) > map.spawns[b].origin.dot(way))
	var middle: int = all.size() / 2
	return all.slice(0, middle) if end == 0 else all.slice(middle)


## Which end of the map a team starts at; modes with changing sides override this.
func end_of(team: int) -> int:
	return team


func set_up(arena: Arena) -> void:
	_match = arena
	# A moment later, when the loading screen is gone.
	arena.get_tree().create_timer(1.0).timeout.connect(_introduce)


func _introduce() -> void:
	if is_instance_valid(_match) and _match.is_inside_tree() and not _match.finished:
		_match.announce("You are in team %s" % NAMES[_my_team()])


func _my_team() -> int:
	return maxi(team_of(Net.my_id()), 0)


func start_spawn(map: ArenaMap, order: PackedInt32Array, index: int) -> int:
	var team: int = team_of(order[index])
	var before: int = 0
	for i: int in index:
		if team_of(order[i]) == team:
			before += 1
	var own: Array[int] = end_spawns(map, end_of(team))
	return own[before % own.size()]


## -1 while both have the same.
func leading_team() -> int:
	return -1 if team_score[0] == team_score[1] else (0 if team_score[0] > team_score[1] else 1)


## The better team first; team 0 while both have the same.
func by_rank() -> Array[int]:
	var best: int = maxi(leading_team(), 0)
	return [best, 1 - best]


## Players of the better team first.
func ranking(score: ScoreBoard) -> Array[int]:
	var ids: Array[int] = score.ranking()
	var best: int = maxi(leading_team(), 0)
	return ids.filter(func(id: int) -> bool: return team_of(id) == best) \
			+ ids.filter(func(id: int) -> bool: return team_of(id) != best)


func headline(_score: ScoreBoard, me: int) -> String:
	var best: int = leading_team()
	if best < 0:
		return "DRAW"
	return "YOUR TEAM WINS" if best == team_of(me) else "%s WINS" % NAMES[best].to_upper()


## The own team on the left.
func status(_score: ScoreBoard, me: int) -> Array[String]:
	var own: int = maxi(team_of(me), 0)
	return [str(team_score[own]), "your team", str(team_score[1 - own]), NAMES[1 - own]]


func status_bars(me: int) -> Array[Array]:
	var own: int = maxi(team_of(me), 0)
	var bars: Array[Array] = []
	for team: int in [own, 1 - own]:
		bars.append([UiTheme.TEAM_COLORS[team], team_score[team] / float(limit) if limit > 0 else 0.0])
	return bars


func news_line() -> String:
	if _match == null or match_time - _match.time_left > INTRO:
		return ""
	return "Team %s" % NAMES[_my_team()] + (", first to %d" % limit if limit > 0 else "")


## A whole team left the game.
func is_team_gone(referee: Referee) -> bool:
	for team: int in teams:
		if not referee.records.keys().any(func(id: int) -> bool: return team_of(id) == team):
			return true
	return false


func is_over(referee: Referee, _score: ScoreBoard) -> bool:
	return limit > 0 and team_score.max() >= limit or is_team_gone(referee)
