extends MatchCase
## Team Deathmatch, Domination and what all modes with teams share.

const DEATHMATCH: StringName = &"team_deathmatch"
const DOMINATION: StringName = &"domination"
## Metres of way to B that one team may have more than the other, on average.
const FAIR: float = 3.0


func _start_teams(id: StringName, bots: int, map: StringName = &"dock") -> TeamMode:
	Net.start_solo("Me", bots, id, map)
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == bots + 1, "match starts", 20.0)
	_arena = tree.current_scene
	_me = _arena.fighters[1]
	_controller = _arena.controller
	_referee = _arena.referee
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for record: Referee.Record in _referee.records.values():
		record.protected_until = 0.0
	for fighter: Fighter in _arena.fighters.values():
		fighter.wish = Vector2.ZERO
	return _arena.mode as TeamMode


## Out of the way of every point.
func _clear_points(mode: Domination) -> void:
	for id: int in _arena.fighters:
		_put(_arena.fighters[id], _arena.map.spawns[mode.start_spawn(_arena.map, PackedInt32Array([id]), 0)].origin)


func _in_team(mode: TeamMode, team: int) -> Array[int]:
	return _arena.fighters.keys().filter(func(id: int) -> bool: return mode.team_of(id) == team)


func test_teams_are_even_and_start_at_their_own_end() -> void:
	var mode: TeamMode = await _start_teams(DEATHMATCH, 7)
	equal([_in_team(mode, 0).size(), _in_team(mode, 1).size()], [4, 4], "four against four")
	for id: int in _arena.fighters:
		var at: Vector3 = _arena.fighters[id].spawn_point
		var ends: Array[float] = []
		for end: int in 2:
			var near: float = INF
			for spawn: int in TeamMode.end_spawns(_arena.map, end):
				near = minf(near, at.distance_to(_arena.map.spawns[spawn].origin))
			ends.append(near)
		check(ends[mode.team_of(id)] < 0.5, "%d starts at the own end" % id)
	check(mode.news_line().contains("Team Blue"), "the own team is named: %s" % mode.news_line())
	for id: int in _arena.fighters:
		equal(_arena.fighters[id].look_of.team, mode.team_of(id), "the uniform shows the team")
	await until(func() -> bool: return _arena.hud().combat._note.text == "You are in team Blue", "and is announced")


func test_people_are_shared_out_first() -> void:
	var mode: TeamDeathmatch = TeamDeathmatch.new()
	mode.assign(PackedInt32Array([-1, 1, -2, 7, -3]))
	equal([mode.team_of(1), mode.team_of(7)], [0, 1], "two people play against each other")
	equal(mode.sides.values().count(0), 3, "three and two")


func test_friends_do_not_hurt_each_other() -> void:
	var mode: TeamMode = await _start_teams(DEATHMATCH, 3)
	var friend: int = _in_team(mode, 0).filter(func(id: int) -> bool: return id != 1)[0]
	var enemy: int = _in_team(mode, 1)[0]
	_referee.hurt(friend, 1, 60, Weapon.Id.RIFLE)
	equal(_arena.fighters[friend].health, 100, "friend unharmed")
	_referee.hurt(enemy, 1, 60, Weapon.Id.RIFLE)
	equal(_arena.fighters[enemy].health, 40, "enemy hurt")
	check(mode.shows_name(1, friend), "names of friends are shown")
	equal(mode.color_of(Net.roster[friend]), UiTheme.TEAM_COLORS[0], "in the colour of the team")


func test_deathmatch_counts_and_ends() -> void:
	var mode: TeamDeathmatch = await _start_teams(DEATHMATCH, 3)
	var friend: int = _in_team(mode, 0).filter(func(id: int) -> bool: return id != 1)[0]
	var enemy: int = _in_team(mode, 1)[0]
	_referee.hurt(friend, 0, 100, -1)
	_referee.hurt(1, 1, 100, Weapon.Id.GRENADE)
	equal(mode.team_score, [0, 0] as Array[int], "no points for nobody or oneself")
	_referee.hurt(enemy, 1, 0, Weapon.Id.RIFLE)
	_referee.records[enemy].protected_until = 0.0
	_referee.hurt(enemy, 1, 100, Weapon.Id.RIFLE)
	equal(mode.team_score, [1, 0] as Array[int], "a point for the team")
	equal(mode.headline(_arena.score, 1), "YOUR TEAM WINS", "headline")
	equal(mode.headline(_arena.score, enemy), "BLUE WINS", "for the others")
	check(_referee.running, "the match goes on")
	mode.team_score[1] = mode.limit - 1
	var other: int = _in_team(mode, 1)[1]
	await until(func() -> bool: return _referee.is_alive(friend), "comes back")
	_referee.records[friend].protected_until = 0.0
	_referee.hurt(friend, other, 100, Weapon.Id.RIFLE)
	check(_arena.finished, "the limit ends it")
	equal(mode.headline(_arena.score, 1), "ORANGE WINS", "headline of a defeat")
	check(mode.team_of(mode.ranking(_arena.score)[0]) == 1, "the better team is listed first")
	equal(_arena.find_children("*", "TeamHeader", true, false).size(), 2, "two groups in the result")


func test_limits_follow_the_length() -> void:
	for id: StringName in [DEATHMATCH, DOMINATION]:
		var short: TeamMode = GameModes.create(id, 5)
		var long: TeamMode = GameModes.create(id, 20)
		check(short.limit > 0 and long.limit >= short.limit * 3, "%s: %d, then %d" % [id, short.limit, long.limit])
		check(long.description().contains(str(long.limit)), "the menu says so")
	equal(TeamDeathmatch.new().headline(null, 1), "DRAW", "nobody is ahead")


func test_points_are_open_reachable_and_fair() -> void:
	for id: StringName in GameMaps.for_mode(DOMINATION):
		var map: ArenaMap = GameMaps.create(id)
		tree.root.add_child(map)
		equal(map.points.size(), Domination.LETTERS.size(), "%s has all points" % id)
		var ways: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for i: int in map.points.size():
			var at: Vector3 = map.points[i]
			var name: String = "%s %s" % [id, Domination.LETTERS[i]]
			check(not map._grid.is_point_solid(Vector2i((Vector2(at.x, at.z) / ArenaMap.GRID_CELL).round())), name + " is free")
			for pad: Array in map.pads:
				check(at.distance_to(pad[1]) > 1.2, name + " is not on a pad")
			for barrel: Node3D in map.barrels:
				check(at.distance_to(barrel.position) > 1.5, name + " is not at a barrel")
			for car: Vector3 in map.vehicles:
				check(at.distance_to(car) > 2.0, name + " is not at a car")
			for end: int in 2:
				for spawn: int in TeamMode.end_spawns(map, end):
					var from: Vector3 = map.spawns[spawn].origin
					check(Domination.RADIUS < from.distance_to(at), name + " is not at a spawn")
					var path: PackedVector3Array = map.path_between(from, at)
					check(not path.is_empty() and path[-1].distance_to(at) < 0.6, name + " is reached from every spawn")
					for step: int in range(1, path.size()):
						ways[i * 2 + end] += path[step].distance_to(path[step - 1]) / 4.0
		check(absf(ways[2] - ways[3]) < FAIR, "%s: B is as far for both, %.1f and %.1f" % [id, ways[2], ways[3]])
		check(absf(ways[0] - ways[5]) < FAIR, "%s: home points too, %.1f and %.1f" % [id, ways[0], ways[5]])
		map.free()


func test_taking_a_point() -> void:
	var mode: Domination = await _start_teams(DOMINATION, 3)
	_clear_points(mode)
	var enemy: Fighter = _arena.fighters[_in_team(mode, 1)[0]]
	var point: Domination.Point = mode.points[1]
	_put(_me, point.at + Vector3(1.5, 0.1, 0.0))
	await until(func() -> bool: return point.taker == 0, "one player starts to take it")
	check(is_equal_approx(point.pace, 1.0 / Domination.TAKE_TIME), "alone it takes %.0f s" % Domination.TAKE_TIME)
	await _wait(0.5)
	_put(enemy, point.at + Vector3(-1.5, 0.1, 0.0))
	await until(func() -> bool: return point.contested, "contested")
	var stopped: float = point.progress
	check(stopped > 0.05, "some progress: %.2f" % stopped)
	await _wait(0.4)
	equal(point.progress, stopped, "nobody gets on")
	check(mode.news_line().contains("contested"), "the player is told")
	var friend: Fighter = _arena.fighters[_in_team(mode, 0).filter(func(id: int) -> bool: return id != 1)[0]]
	_put(enemy, _arena.map.spawns[TeamMode.end_spawns(_arena.map, 1)[0]].origin)
	_put(friend, point.at + Vector3(0.0, 0.1, 1.5))
	await until(func() -> bool: return point.pace > 0.0, "it goes on")
	check(is_equal_approx(point.pace, 1.5 / Domination.TAKE_TIME), "two are faster")
	await until(func() -> bool: return point.owner == 0, "taken")
	equal(mode.held_by(0), 1, "one point is held")
	check(_arena.hud().combat._note.text == "Your team holds B", "and announced: %s" % _arena.hud().combat._note.text)
	await until(func() -> bool: return mode.team_score[0] >= 2, "it gives score")
	equal(mode.team_score[1], 0, "only to its owner")
	_clear_points(mode)
	_put(enemy, point.at + Vector3(0.0, 0.1, 1.5))
	await until(func() -> bool: return point.owner == -1, "the enemy frees it first")
	equal(point.taker, 1, "and goes on taking it")
	await until(func() -> bool: return point.owner == 1, "until it is theirs", 7.0)


func test_height_and_death_count() -> void:
	var mode: Domination = await _start_teams(DOMINATION, 1)
	var point: Domination.Point = mode.points[0]
	check(Domination.is_at(point, point.at + Vector3(3.5, 0.5, 0.0)), "inside")
	check(not Domination.is_at(point, point.at + Vector3(3.5, 0.0, 3.5)), "outside")
	check(not Domination.is_at(point, point.at + Vector3(0.0, 3.0, 0.0)), "on a roof")
	mode.respawn_time = 60.0
	_put(_me, point.at + Vector3(1.5, 0.1, 0.0))
	await until(func() -> bool: return point.pace > 0.0, "taking")
	_referee.hurt(1, 0, 100, -1)
	await until(func() -> bool: return point.pace < 0.0, "the dead take nothing")
	await until(func() -> bool: return point.taker == -1 and point.pace == 0.0, "and it is forgotten")


func test_domination_ends_at_the_limit() -> void:
	var mode: Domination = await _start_teams(DOMINATION, 1)
	_clear_points(mode)
	mode.points[2].owner = 1
	mode.team_score.assign([0, mode.limit - 1])
	await until(func() -> bool: return _arena.finished, "the limit ends it")
	equal(mode.team_score[1], mode.limit, "not above the limit")
	equal(mode.headline(_arena.score, 1), "ORANGE WINS", "headline")


## A client builds the same picture from the news alone, and strange news change nothing.
func test_news_are_checked_and_repeatable() -> void:
	var mode: Domination = await _start_teams(DOMINATION, 1)
	_clear_points(mode)
	_referee.running = false
	for bad: Array in [[], [Domination.News.POINT, 9, 0, -1, 0.0, 0.0, false], [Domination.News.POINT, 0, 5, -1, 0.0, 0.0, false],
			[Domination.News.SCORE, "1", 2], [Domination.News.POINT, 0, 0, -1, NAN, 0.0, false], [7, 1, 2]]:
		mode.on_told(_arena, bad)
	equal([mode.held_by(0), mode.team_score], [0, [0, 0] as Array[int]], "nothing happened")
	mode.on_told(_arena, [Domination.News.POINT, 0, -1, 1, 0.5, 0.2, false])
	var referee: Referee = _arena.referee
	_arena.referee = null # As on another device.
	mode.update_view(_arena, 1.0)
	_arena.referee = referee
	check(is_equal_approx(mode.points[0].progress, 0.7), "a client counts on: %.2f" % mode.points[0].progress)
	check(is_equal_approx(mode.points[0].sign.progress, 0.7), "and shows it")
	equal(_arena.hud().combat.small_map.marks.size(), 3, "all on the small map")


func test_bots_share_the_points() -> void:
	var mode: Domination = await _start_teams(DOMINATION, 7)
	for team: int in 2:
		var goals: Array[int] = []
		for id: int in _in_team(mode, team).filter(func(one: int) -> bool: return one < 0):
			var place: Vector3 = mode.bot_task(id)
			check(Domination.is_at(mode.points[mode._orders[id]], place), "the place counts")
			equal(mode.bot_task(id), place, "the order stays")
			if not goals.has(mode._orders[id]):
				goals.append(mode._orders[id])
		check(goals.size() >= 2, "team %d goes to %d points" % [team, goals.size()])
