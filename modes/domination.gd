class_name Domination
extends TeamMode
## Three points. A team that stands alone at one takes it; points it holds give score.
## The host decides and sends every change; all devices count the progress on by themselves.

enum News {
	POINT, ## index, owner, taker, progress, pace, contested
	SCORE, ## points of both teams
}

const LETTERS: Array[String] = ["A", "B", "C"]
## Metres around the middle that count, and up or down.
const RADIUS: float = 4.0
const HEIGHT: float = 2.0
const CHECK_EVERY: float = 0.2
## Seconds one player needs to take a free point, and to free one of the enemy before that.
const TAKE_TIME: float = 5.0
const FREE_TIME: float = 3.0
## How much every further player helps, and the most that all together reach.
const HELP: float = 0.5
const MAX_PACE: float = 2.0
## Seconds until the work of somebody who left is lost.
const FORGET_TIME: float = 8.0
const SCORE_EVERY: float = 2.0
const PER_MINUTE: float = 30.0
## Seconds between two calls for help from the same point.
const ALARM_EVERY: float = 10.0
## Metres above the ground where the sign floats.
const SIGN_HEIGHT: float = 4.7
## Where bots go, in metres of way: how much a mate who goes there too counts, a point that is
## safe already, one that has a guard, one that is being lost, and where they go now.
const CROWD: float = 14.0
const SAFE: float = 22.0
const GUARDED: float = 40.0
const IN_NEED: float = -4.0
const LOYALTY: float = -6.0
## Smaller teams leave no guard behind.
const GUARD_FROM: int = 3


class Point:
	var at: Vector3
	var owner: int = -1
	## The team whose progress is counted, -1 for none.
	var taker: int = -1
	## 0 to 1: first until the point is free, then until it is taken.
	var progress: float = 0.0
	## Progress per second.
	var pace: float = 0.0
	var contested: bool = false
	var flag: PointFlag
	var sign: ObjectiveMarks.Mark
	var alarm_at: float = -INF

	func is_quiet() -> bool:
		return taker < 0 and not contested


var points: Array[Point] = []

var _check_clock: float = 0.0
var _score_clock: float = 0.0
var _now: float = 0.0
## Bot -> index of a point, the place there, and the state of the points when it was chosen.
var _orders: Dictionary[int, int] = {}
var _places: Dictionary[int, Vector3] = {}
var _planned: Dictionary[int, int] = {}
var _changes: int = 0


func _init() -> void:
	super._init()
	title = "Domination"
	set_minutes(10)


func set_minutes(minutes: int) -> void:
	super.set_minutes(minutes)
	limit = roundi(minutes * PER_MINUTE / 10.0) * 10


func description() -> String:
	return "Two teams, three points. Hold them to score, first to %d, %d minutes at most." % [
			limit, int(match_time / 60.0)]


## Everybody comes back at the end where their team started.
func spawns_for(map: ArenaMap, id: int) -> Array[int]:
	return end_spawns(map, end_of(maxi(team_of(id), 0)))


func set_up(arena: Arena) -> void:
	super.set_up(arena)
	for at: Vector3 in arena.map.points.slice(0, LETTERS.size()):
		var point: Point = Point.new()
		point.at = arena.map.on_ground(at)
		point.flag = PointFlag.new()
		point.flag.radius = RADIUS
		point.flag.position = point.at
		arena.add_child(point.flag)
		arena.map.set_blocked(point.at, PointFlag.CLEARANCE, true)
		point.sign = ObjectiveMarks.Mark.new(point.at + Vector3.UP * SIGN_HEIGHT, LETTERS[points.size()], UiTheme.NEUTRAL)
		arena.hud().combat.objectives.marks.append(point.sign)
		points.append(point)


# --- Host only -----------------------------------------------------------------

func tick(referee: Referee, delta: float) -> void:
	_advance(delta)
	_check_clock += delta
	if _check_clock >= CHECK_EVERY:
		_check_clock = 0.0
		for i: int in points.size():
			_judge(referee, i)
	_score_clock += delta
	if _score_clock >= SCORE_EVERY:
		_score_clock -= SCORE_EVERY
		var held: Array[int] = [held_by(0), held_by(1)]
		if held.max() > 0:
			referee.tell([News.SCORE, mini(team_score[0] + held[0], limit), mini(team_score[1] + held[1], limit)])


## Works out what happens at a point now, and tells everybody when that is new.
func _judge(referee: Referee, index: int) -> void:
	var point: Point = points[index]
	var here: Array[int] = [0, 0]
	for id: int in referee.records:
		var fighter: Fighter = _match.fighters[id]
		if referee.is_alive(id) and not fighter.driving and is_at(point, fighter.network_position()):
			here[team_of(id)] += 1
	var owner: int = point.owner
	var taker: int = point.taker
	var progress: float = point.progress
	if taker >= 0 and progress >= 1.0:
		progress = 0.0
		if owner >= 0:
			owner = -1
		else:
			owner = taker
			taker = -1
	elif progress <= 0.0 and point.pace < 0.0:
		taker = -1
	var contested: bool = here[0] > 0 and here[1] > 0
	var pace: float = 0.0
	if not contested:
		var team: int = 0 if here[0] > 0 else (1 if here[1] > 0 else -1)
		var strength: float = minf(1.0 + HELP * (here.max() - 1), MAX_PACE)
		if team >= 0 and team != owner and (taker < 0 or taker == team):
			taker = team
			pace = strength / (TAKE_TIME if owner < 0 else FREE_TIME)
		elif taker >= 0:
			pace = -1.0 / FORGET_TIME if team < 0 else -strength / FREE_TIME
	if [owner, taker, contested] != [point.owner, point.taker, point.contested] or not is_equal_approx(pace, point.pace):
		referee.tell([News.POINT, index, owner, taker, progress, pace, contested])


func held_by(team: int) -> int:
	return points.filter(func(point: Point) -> bool: return point.owner == team).size()


static func is_at(point: Point, at: Vector3) -> bool:
	return absf(at.y - point.at.y) < HEIGHT and Vector2(at.x - point.at.x, at.z - point.at.z).length() < RADIUS


# --- Bots ------------------------------------------------------------------------

## A new order only when the points changed, so nobody runs to and fro.
func bot_task(id: int) -> Vector3:
	if points.is_empty() or team_of(id) < 0:
		return Vector3.INF
	if not _orders.has(id) or _planned[id] != _changes and _has_nothing_to_do(id):
		_give_order(id)
	_planned[id] = _changes
	return _places[id]


func _has_nothing_to_do(id: int) -> bool:
	var point: Point = points[_orders[id]]
	return point.owner == team_of(id) and point.is_quiet()


func _give_order(id: int) -> void:
	var team: int = team_of(id)
	var from: Vector3 = _match.fighters[id].position
	var mates: Array[int] = []
	for other: int in _match.fighters:
		if other != id and team_of(other) == team and _match.fighters[other].alive:
			mates.append(other)
	var best: int = 0
	var best_cost: float = INF
	for i: int in points.size():
		var point: Point = points[i]
		var going: int = mates.filter(func(mate: int) -> bool:
			return _orders[mate] == i if _orders.has(mate) else is_at(point, _match.fighters[mate].position)).size()
		var cost: float = from.distance_to(point.at) + going * CROWD
		if point.owner == team:
			if not point.is_quiet():
				cost += IN_NEED
			else:
				cost += SAFE + (GUARDED if going > 0 or mates.size() + 1 < GUARD_FROM else 0.0)
		if _orders.get(id, -1) == i:
			cost += LOYALTY
		if cost < best_cost:
			best_cost = cost
			best = i
	if _orders.get(id, -1) != best:
		_orders[id] = best
		_places[id] = _place_at(points[best])


## Somewhere at the point that can be reached without leaving it, so that mates do not queue.
func _place_at(point: Point) -> Vector3:
	for attempt: int in 8:
		var wish: Vector3 = point.at + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(1.2, RADIUS - 1.2)
		var path: PackedVector3Array = _match.map.path_between(point.at, wish)
		if not path.is_empty() and path.size() * ArenaMap.GRID_CELL < RADIUS * 2.0 \
				and is_at(point, path[-1]) and path[-1].distance_to(point.at) < RADIUS - 0.6:
			return path[-1]
	return point.at


func on_spawned(_from: Arena, id: int) -> void:
	_orders.erase(id)


# --- Every device ----------------------------------------------------------------

func on_told(_from: Arena, news: Array) -> void:
	if not is_news(news, points.size()):
		return
	if news[0] == News.SCORE:
		team_score.assign([news[1], news[2]])
		return
	var point: Point = points[news[1]]
	var before: int = point.owner
	var taker_before: int = point.taker
	point.owner = news[2]
	point.taker = news[3]
	point.progress = clampf(news[4], 0.0, 1.0)
	point.pace = news[5]
	point.contested = news[6]
	_changes += 1
	_report(point, before, taker_before)


static func is_news(news: Array, count: int) -> bool:
	if news.size() == 3:
		return news[0] is int and news[0] == News.SCORE and news[1] is int and news[2] is int
	return news.size() == 7 and news[0] is int and news[0] == News.POINT and news[1] is int \
			and news[1] >= 0 and news[1] < count and news[2] is int and absi(news[2]) <= 1 \
			and news[3] is int and absi(news[3]) <= 1 and news[4] is float and is_finite(news[4]) \
			and news[5] is float and is_finite(news[5]) and news[6] is bool


func _report(point: Point, before: int, taker_before: int) -> void:
	var mine: int = _my_team()
	var letter: String = point.sign.letter
	if point.owner != before and point.owner >= 0:
		_say("Your team holds %s" % letter if point.owner == mine else "%s holds %s" % [NAMES[point.owner], letter],
				point, point.owner == mine)
	elif point.owner != before and before == mine:
		_say("You lost %s" % letter, point, false)
	elif before == mine and point.taker == 1 - mine and taker_before != point.taker and _now > point.alarm_at:
		point.alarm_at = _now + ALARM_EVERY
		_match.announce("%s is under attack" % letter)


## The signal of a point stands for the radio, once that sound is there.
func _say(text: String, point: Point, good: bool) -> void:
	if point.flag.ring(good):
		_match.hud().combat.say(text)
	else:
		_match.announce(text)


func news_line() -> String:
	var me: Fighter = _match.controller.fighter if _match and _match.controller else null
	var mine: int = _my_team()
	for point: Point in points if me and me.alive else ([] as Array[Point]):
		if is_at(point, me.position):
			if point.contested:
				return "%s is contested" % point.sign.letter
			if point.owner != mine:
				return "%s %s" % ["Taking" if point.owner < 0 else "Freeing", point.sign.letter]
			return "Holding %s" % point.sign.letter
	return super.news_line()


func _advance(delta: float) -> void:
	for point: Point in points:
		point.progress = clampf(point.progress + point.pace * delta, 0.0, 1.0)


func update_view(arena: Arena, delta: float) -> void:
	_now += delta
	if arena.referee == null: # The host counts in tick().
		_advance(delta)
	var small: Array[Array] = []
	for point: Point in points:
		var color: Color = UiTheme.TEAM_COLORS[point.owner] if point.owner >= 0 else UiTheme.NEUTRAL
		if point.contested: # Both colours in turn.
			color = color.lerp(UiTheme.DANGER, 0.5 + 0.5 * sin(_now * 7.0))
		point.sign.color = color
		point.sign.progress = point.progress if point.taker >= 0 else 0.0
		point.sign.progress_color = UiTheme.TEAM_COLORS[maxi(point.taker, 0)]
		small.append([Vector2(point.at.x, point.at.z), point.sign.letter, color])
		point.flag.show_state(point.owner, point.taker, point.progress)
	arena.hud().combat.small_map.marks = small
