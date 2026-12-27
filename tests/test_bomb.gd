extends MatchCase
## The mode Bomb: me and bot -2 attack first, bots -1 and -3 defend.

const PRESS: Array = [Messages.Action.USE]
const FAR_AWAY: Vector3 = Vector3(17.0, 0.1, 17.0)

var _mode: BombMode


func _start_bomb(brains: bool = false) -> void:
	Net.start_solo("Me", 3, &"bomb", &"dock")
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == 4, "match starts")
	_arena = tree.current_scene
	_me = _arena.fighters[1]
	_controller = _arena.controller
	_referee = _arena.referee
	_mode = _arena.mode
	if not brains:
		_stop_brains()
	await _frames(3)


func _stop_brains() -> void:
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for fighter: Fighter in _arena.fighters.values():
		fighter.wish = Vector2.ZERO


func _frames(count: int) -> void:
	for i: int in count:
		await tree.physics_frame


## The clock jumps ahead.
func _pass(seconds: float) -> void:
	_arena.time_left -= seconds
	await _frames(3)


## The round is running, everybody can be hurt, and the bomb is with this player.
func _fight_with_bomb_at(id: int) -> void:
	await _pass(BombMode.PREPARATION)
	for record: Referee.Record in _referee.records.values():
		record.protected_until = 0.0
	if _mode.carrier != id:
		_referee.tell([BombMode.News.TAKEN, id, 0, Vector3.ZERO, 0.0])


func _press(id: int) -> void:
	Net.action_requested.emit(id, PRESS)


func _site(index: int) -> Vector3:
	return _arena.map.bomb_sites[index] + Vector3.UP * 0.05


func _out(id: int) -> void:
	_referee.hurt(id, 0, 100, -1)


## Planted by me at A.
func _plant() -> void:
	await _fight_with_bomb_at(1)
	_put(_arena.fighters[-1], FAR_AWAY)
	_put(_arena.fighters[-3], FAR_AWAY + Vector3.LEFT * 3.0)
	_put(_me, _site(0))
	await _frames(3)
	_press(1)
	await _pass(BombMode.PLANT_TIME)
	equal(_mode.phase, BombMode.Phase.PLANTED, "planted")


# --- Rules -------------------------------------------------------------------------------

func test_every_map_has_two_good_sites() -> void:
	var mode: BombMode = BombMode.new()
	for id: StringName in GameMaps.for_mode(&"bomb"):
		var map: ArenaMap = GameMaps.create(id)
		tree.root.add_child(map)
		equal(map.bomb_sites.size(), 2, "%s has A and B" % id)
		check(map.bomb_sites[0].distance_to(map.bomb_sites[1]) > BombMode.SITE_RADIUS * 3.0, "%s: apart" % id)
		var near: Array[int] = mode.side_spawns(map, false)
		var far: Array[int] = mode.side_spawns(map, true)
		check(near.size() == 4 and far.size() == 4, "%s: a place for everybody" % id)
		for place: Vector3 in map.bomb_sites:
			check(map.path_between(place, place)[0].distance_to(place) < 0.5, "%s: %s is free" % [id, place])
			for pad: Array in map.pads:
				check(place.distance_to(pad[1]) > 1.5, "%s: %s is not on a pad" % [id, place])
			for barrel: Node3D in map.barrels:
				check(place.distance_to(barrel.position) > 2.5, "%s: %s is not at a barrel" % [id, place])
			for spawn: int in far:
				check(map.path_between(map.spawns[spawn].origin, place)[-1].distance_to(place) < 1.0,
						"%s: reached from spawn %d" % [id, spawn])
				check(map.spawns[spawn].origin.distance_to(place) > 12.0, "%s: attackers start far away" % id)
		map.free()


func test_longer_matches_have_more_rounds() -> void:
	equal((GameModes.create(&"bomb") as BombMode).limit, 5, "usual length")
	equal((GameModes.create(&"bomb", 5) as BombMode).limit, 2, "short")
	equal((GameModes.create(&"bomb", 30) as BombMode).limit, 10, "long")
	var mode: BombMode = GameModes.create(&"bomb")
	equal([mode.attackers_in(3), mode.attackers_in(4), mode.attackers_in(8)], [0, 1, 1], "sides change once")


func test_preparation_holds_everybody() -> void:
	await _start_bomb()
	equal([_mode.round_index, _mode.attackers], [0, 0], "first round")
	check([1, -2].has(_mode.carrier), "an attacker has the bomb")
	check(_mode.is_busy(1) and _mode.is_busy(-1), "nobody moves")
	check(_mode.news_line().contains("Team Blue, you attack"), "everybody learns their team")
	var before: Vector3 = _me.position
	Input.action_press(&"move_forward")
	_controller.press(&"jump")
	await _wait(0.4)
	check(_me.position.distance_to(before) < 0.1, "held")
	check(not _referee.fire(1, Weapon.Id.RIFLE, _me.position + _me.eye(), Vector3.FORWARD), "no shots")
	var yaw: float = _me.yaw
	_controller._turn(Vector2(0.5, 0.0))
	check(_me.yaw != yaw, "looking around works")
	check(_mode.clock(_arena) <= BombMode.PREPARATION, "the clock shows the preparation")
	await _pass(BombMode.PREPARATION)
	await _wait(0.4)
	check(_me.position.distance_to(before) > 0.5, "then they walk")
	check(_mode.clock(_arena) > 100.0, "and the round has its own clock")


func test_planting_and_explosion() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(1)
	_put(_me, FAR_AWAY)
	await _frames(2)
	equal(_mode.offer(_me), "", "nothing to do here")
	_press(1)
	equal(_mode.worker, 0, "not at a site")
	_put(_me, _site(1))
	await _wait(0.2)
	equal(_controller.prompt, "Plant bomb", "the button")
	_controller.interact()
	equal([_mode.worker, _mode.work], [1, BombMode.Work.PLANT], "starts")
	check(_mode.is_busy(1) and _me.stance == Fighter.Stance.CROUCH, "kneels")
	check(_arena.hud().combat._progress.visible, "a bar runs")
	check(not _referee.fire(1, Weapon.Id.RIFLE, _me.position + _me.eye(), Vector3.FORWARD), "cannot shoot")
	_controller.press(&"swap")
	equal(_controller.weapons.slot, 0, "cannot change weapons")
	_press(1)
	equal(_mode.worker, 0, "pressing again stops")
	check(_me.stance == Fighter.Stance.STAND and not _arena.hud().combat._progress.visible, "stands up")
	_press(1)
	await _pass(BombMode.PLANT_TIME - 1.0)
	equal(_mode.phase, BombMode.Phase.ROUND, "not yet")
	await _pass(1.0)
	equal([_mode.phase, _mode.site, _mode.carrier], [BombMode.Phase.PLANTED, 1, 0], "planted at B")
	check(_mode.clock(_arena) <= BombMode.FUSE and _mode.clock(_arena) > BombMode.FUSE - 1.0, "the fuse is shown")
	check(_mode._view._thing.visible, "it lies there")
	_put(_arena.fighters[-2], FAR_AWAY)
	_put(_arena.fighters[-1], _mode.bomb_at + Vector3(2.0, 0.0, 0.0))
	await _pass(BombMode.FUSE)
	equal([_mode.result, _mode.team_score], [BombMode.End.EXPLODED, [1, 0] as Array[int]], "attackers win")
	check(not _me.alive and not _arena.fighters[-1].alive, "whoever is near is out")
	check(_arena.fighters[-2].alive, "far away is safe")
	check(_arena.hud().combat._death.text.contains("bomb"), "and knows why")


func test_defusing() -> void:
	await _start_bomb()
	await _plant()
	var bot: Fighter = _arena.fighters[-1]
	_put(bot, _mode.bomb_at + Vector3(2.6, 0.0, 0.0))
	await _frames(2)
	_press(-1)
	equal(_mode.worker, 0, "too far away")
	_press(1)
	equal(_mode.worker, 0, "attackers do not defuse")
	_put(bot, _mode.bomb_at + Vector3(1.0, 0.0, 0.0))
	_put(_arena.fighters[-3], _mode.bomb_at + Vector3(-1.0, 0.0, 0.0))
	await _frames(2)
	equal(_mode.offer(bot), "Defuse bomb", "the button")
	_press(-1)
	equal(_mode.worker, -1, "starts")
	_press(-3)
	equal(_mode.worker, -1, "one at a time")
	bot.position += Vector3(1.5, 0.0, 0.0)
	await _frames(2)
	equal(_mode.worker, 0, "moving away stops it")
	_press(-3)
	await _pass(BombMode.DEFUSE_TIME)
	equal([_mode.phase, _mode.result], [BombMode.Phase.OVER, BombMode.End.DEFUSED], "defused")
	equal(_mode.team_score, [0, 1] as Array[int], "defenders win")
	equal(_mode.news_line(), "Round lost: the bomb is defused", "news")


func test_who_is_out_while_defusing_stops() -> void:
	await _start_bomb()
	await _plant()
	_put(_arena.fighters[-1], _mode.bomb_at + Vector3(1.0, 0.0, 0.0))
	await _frames(2)
	_press(-1)
	_out(-1)
	await _frames(2)
	equal([_mode.worker, _mode.phase], [0, BombMode.Phase.PLANTED], "stopped, goes on")
	_press(-1)
	equal(_mode.worker, 0, "the dead press nothing")
	_out(1)
	_out(-2)
	await _frames(2)
	equal(_mode.phase, BombMode.Phase.PLANTED, "without attackers the bomb still burns")
	_out(-3)
	await _frames(2)
	equal([_mode.phase, _mode.result], [BombMode.Phase.OVER, BombMode.End.DEFENDERS_OUT], "nobody left to defuse")


func test_rounds_end_when_a_side_is_out_or_time_is_over() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(1)
	_out(-1)
	_out(-3)
	await _frames(2)
	equal([_mode.result, _mode.team_score], [BombMode.End.DEFENDERS_OUT, [1, 0] as Array[int]], "attackers win")
	await _pass(BombMode.PAUSE)
	equal([_mode.phase, _mode.round_index], [BombMode.Phase.ROUND, 1], "next round")
	await _fight_with_bomb_at(1)
	_out(1)
	_out(-2)
	await _frames(3)
	equal([_mode.result, _mode.team_score], [BombMode.End.ATTACKERS_OUT, [1, 1] as Array[int]], "defenders win")
	await _pass(BombMode.PAUSE)
	await _fight_with_bomb_at(1)
	await _pass(BombMode.ROUND_TIME)
	equal([_mode.result, _mode.team_score], [BombMode.End.TIME, [1, 2] as Array[int]], "time is with the defenders")


func test_bomb_falls_and_is_taken() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(-2)
	_put(_arena.fighters[-2], Vector3(3.0, 0.05, 11.0))
	_put(_arena.fighters[-1], Vector3(-15.0, 0.05, -14.0))
	_put(_arena.fighters[-3], Vector3(-13.0, 0.05, -14.0))
	await _frames(3)
	check(_marks().has("!"), "the team sees the carrier")
	_out(-2)
	await _frames(3)
	equal(_mode.carrier, 0, "nobody has it")
	check(_mode.bomb_at.distance_to(Vector3(3.0, 0.0, 11.0)) < 1.0, "it lies where they fell")
	check(_mode.news_line().contains("ground"), "news")
	_put(_arena.fighters[-1], _mode.bomb_at)
	await _frames(3)
	equal(_mode.carrier, 0, "defenders do not take it")
	_put(_me, _mode.bomb_at + Vector3.RIGHT)
	await _frames(3)
	equal(_mode.carrier, 1, "attackers do, by walking over it")
	check(not _mode.bomb_at.is_finite(), "it is gone from the ground")


func test_bomb_falls_when_the_carrier_leaves() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(-2)
	await _frames(2)
	Net.player_left.emit(-2)
	await _frames(3)
	check(_mode.carrier == 0 and _mode.bomb_at.is_finite(), "it lies on the ground")


func test_defenders_do_not_see_the_bomb() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(-2)
	_mode.sides = {1: 1, -1: 0, -2: 0, -3: 1}
	await _frames(3)
	equal(_marks(), ["A", "B"], "no mark on the carrier")
	_put(_me, Vector3(-5.0, 0.05, -10.0))
	_referee.tell([BombMode.News.DROPPED, 0, 0, Vector3(3.0, 0.0, 11.0), 0.0])
	await _frames(3)
	check(_marks() == ["A", "B"] and not _mode._view._thing.visible, "not from far away")
	_put(_me, Vector3(3.0, 0.05, 8.0))
	await _frames(3)
	check(_marks().has("!") and _mode._view._thing.visible, "but from near by")


func test_hostile_requests() -> void:
	await _start_bomb()
	_put(_me, _site(0))
	_press(1)
	equal(_mode.worker, 0, "not during the preparation")
	await _fight_with_bomb_at(1)
	_put(_arena.fighters[-1], _site(0))
	_put(_arena.fighters[-2], _site(0) + Vector3.RIGHT)
	await _frames(2)
	_press(-1)
	_press(-2)
	_press(99)
	equal(_mode.worker, 0, "only the carrier plants")
	Net.action_requested.emit(1, [Messages.Action.USE, 5])
	equal(_mode.worker, 0, "wrong layout")
	_put(_me, _site(0) + Vector3.UP * 2.0)
	_press(1)
	equal(_mode.worker, 0, "not from above")
	for news: Array in [[], [0], [9, 1, 1, Vector3.ZERO, 0.0], [0, "a", 1, Vector3.ZERO, 0.0]]:
		_mode.on_told(_arena, news)
	equal(_mode.round_index, 0, "nonsense changes nothing")


# --- From round to round --------------------------------------------------------------------

func test_everybody_returns_fresh() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(-2)
	_controller.reload()
	_controller.press(&"swap")
	_out(1)
	check(_arena.hud().combat._death.visible, "I am out")
	await until(func() -> bool: return _controller.viewed != _me, "and watch")
	equal(_controller.viewed.id, -2, "a friend")
	_referee.hurt(-2, 0, 40, -1)
	_referee.start_healing(-2)
	_out(-1)
	_out(-3)
	await _frames(2)
	await _pass(BombMode.PAUSE)
	equal(_mode.round_index, 1, "next round")
	check(_controller.viewed == _me and _controller.camera.get_parent() == _me, "own eyes again")
	check(not _arena.hud().combat._death.visible and not _arena.hud().combat._progress.visible, "nothing left on the screen")
	equal(_controller.prompt, "", "no hint about watching")
	for id: int in _arena.fighters:
		var fighter: Fighter = _arena.fighters[id]
		check(fighter.alive and fighter.health == 100 and not fighter.healing, "%d is fresh" % id)
		check(_referee.is_alive(id) and _referee.records[id].healed_at == 0.0, "%d, for the host too" % id)
	equal(_controller.weapons.pack().slice(0, 3), _referee.records[1].weapons.pack().slice(0, 3), "same weapons")
	equal(_controller.weapons.current(), Weapon.Id.RIFLE, "rifle in hand")
	await _pass(BombMode.PREPARATION)
	await _wait(0.2)
	Input.action_press(&"move_forward")
	await _wait(0.4)
	check(_speed() > 2.0, "and can walk")


func test_driver_gets_out_for_the_next_round() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(1)
	_put(_me, _arena.vehicles[0].position + Vector3.LEFT * 2.0)
	await _frames(2)
	_referee.use_vehicle(1, 0)
	check(_me.driving, "drives")
	equal(_mode.work_for(_me), BombMode.Work.NONE, "no planting from a seat")
	_out(-1)
	_out(-3)
	await _frames(2)
	await _pass(BombMode.PAUSE)
	check(not _me.driving and _arena.vehicles[0].driver == null, "on foot")
	check(_me.position.distance_to(_arena.map.spawns[_mode._places(_arena.map, [1, -1, -2, -3], 1)[1]].origin) < 0.5,
			"at the start of the own side")
	check(_controller._can_act() and _controller.camera.is_third_person() == Settings.third_person, "usual view")


func test_sides_change_and_the_match_ends() -> void:
	await _start_bomb()
	_mode.limit = 2
	await _fight_with_bomb_at(1)
	_out(-1)
	_out(-3)
	await _frames(2)
	await _pass(BombMode.PAUSE)
	equal(_mode.attackers, 1, "the others attack now")
	check([-1, -3].has(_mode.carrier), "and carry the bomb")
	var far: Array = _mode.side_spawns(_arena.map, true).map(func(i: int) -> Vector3: return _arena.map.spawns[i].origin)
	check(far.any(func(at: Vector3) -> bool: return at.distance_to(_arena.fighters[-1].position) < 0.5), "from the far end")
	await _fight_with_bomb_at(-1)
	_out(-1)
	_out(-3)
	await _frames(8)
	equal(_mode.team_score, [2, 0] as Array[int], "second win")
	check(not _arena.finished, "the news can be read first")
	_arena.time_left -= BombMode.LAST_PAUSE
	await _frames(8)
	check(_arena.finished, "then it ends")
	equal(_mode.headline(_arena.score, 1), "YOUR TEAM WINS", "result")


func test_match_time_is_the_limit() -> void:
	await _start_bomb()
	_mode.team_score = [1, 1]
	equal(_mode.headline(_arena.score, 1), "DRAW", "equal")
	_mode.team_score = [1, 2]
	equal(_mode.headline(_arena.score, 1), "ORANGE WINS", "the leader wins")
	_referee._now = _mode.match_time
	await _frames(8)
	check(_arena.finished, "over in the middle of a round")


func test_match_ends_when_a_team_is_gone() -> void:
	await _start_bomb()
	await _fight_with_bomb_at(1)
	Net.player_left.emit(-1)
	Net.player_left.emit(-3)
	await until(func() -> bool: return _arena.finished, "nobody to play against")


# --- Bots -----------------------------------------------------------------------------------

func test_bots_plant_and_defuse() -> void:
	await _start_bomb(true)
	await _fight_with_bomb_at(-2)
	_put(_me, FAR_AWAY)
	for id: int in [-1, -3]:
		_arena._brains[id].process_mode = Node.PROCESS_MODE_DISABLED
		_arena.fighters[id].wish = Vector2.ZERO
		_put(_arena.fighters[id], Vector3(-17.0, 0.05, 15.0 + id * 0.7))
	_arena.time_left -= BombBots.HOLD_BACK
	_put(_arena.fighters[-2], _site(_mode._bots.plan) + Vector3(0.0, 0.0, 6.0))
	await until(func() -> bool: return _mode.phase == BombMode.Phase.PLANTED, "a bot plants", 15.0)
	_arena.fighters[-2].wish = Vector2.ZERO
	_arena._brains[-2].process_mode = Node.PROCESS_MODE_DISABLED
	_put(_arena.fighters[-2], Vector3(17.0, 0.05, 14.0))
	_put(_arena.fighters[-3], _mode.bomb_at + Vector3(0.0, 0.05, 4.0))
	_arena._brains[-3].process_mode = Node.PROCESS_MODE_INHERIT
	await until(func() -> bool: return _mode.phase == BombMode.Phase.OVER, "a bot defuses", 20.0)
	equal(_mode.result, BombMode.End.DEFUSED, "in time")


func _marks() -> Array:
	return _arena.hud().combat.objectives.marks.map(func(mark: ObjectiveMarks.Mark) -> String: return mark.letter)
