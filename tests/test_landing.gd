extends MatchCase
## The way down at the start of Battle Royale: plane, fall, parachute, landing.

## Times faster than real, with physics steps of the usual length.
const FAST: int = 4
const DOWN: Fighter.Drop = Fighter.Drop.NONE

var _mode: BattleRoyale
var _airdrop: AirDrop


func _init() -> void:
	super()
	BattleRoyale.skip_drop = false


func after_each() -> void:
	_go(1)
	BattleRoyale.skip_drop = true
	await super.after_each()


func _go(speed: int) -> void:
	Engine.time_scale = speed
	Engine.physics_ticks_per_second = 60 * speed
	Engine.max_physics_steps_per_frame = 8 * speed


func _board(map: StringName, bots: int, minutes: int = 0) -> bool:
	if tree.current_scene is Arena:
		tree.root.get_node("Flow").leave_to_menu()
		await until(func() -> bool: return tree.current_scene is Menu, "the last match is gone")
	Net.start_solo("Me", bots, &"battle_royale", map, minutes)
	if not await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == bots + 1 and tree.current_scene.mode.airdrop \
			and tree.current_scene.mode.airdrop.ready, "the plane starts", 20.0):
		return false
	_arena = tree.current_scene
	_me = _arena.fighters[1]
	_controller = _arena.controller
	_referee = _arena.referee
	_mode = _arena.mode
	_airdrop = _mode.airdrop
	return true


func _hold_bots() -> void:
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED


func _until_age(age: float) -> void:
	await until(func() -> bool: return _airdrop.age() >= age, "the plane flies on", 40.0)


func _land() -> void:
	await until(func() -> bool: return not _me.is_dropping(), "lands", 40.0)


## On the ground, inside, and bots find a way from here to everywhere.
func _check_place(fighter: Fighter, what: String) -> void:
	var at: Vector3 = fighter.position
	check(absf(at.y - _arena.map.height_at(at.x, at.z)) < 0.8, "%s stands on the ground: %s" % [what, at])
	# A step may have passed since the touch, so the next cell counts as well.
	var free: bool = false
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var cell: Vector2i = _arena.map.cell_of(at) + Vector2i(x, y)
			free = free or _arena.map.is_free(cell) and _airdrop._connected[_airdrop._index(cell)] == 1
	check(free, "%s gets away from %s" % [what, at])
	check(maxf(absf(at.x), absf(at.z)) < _arena.map.half, "%s is inside" % what)


func test_jump_steer_and_land() -> void:
	if not await _board(&"village", 1):
		return
	_hold_bots()
	equal(_me.drop, Fighter.Drop.PLANE, "in the plane")
	check(not _me.model.is_visible_in_tree(), "nobody sees who sits inside")
	if _airdrop.opens > 0.2:
		equal(_airdrop.offer(_me), "", "the door is closed")
		_controller.press(&"jump")
		await _wait(0.1)
		equal(_me.drop, Fighter.Drop.PLANE, "not outside the map")
		check(_mode.news_line().begins_with("Over the map"), "news: " + _mode.news_line())
	_go(FAST)
	await _until_age(_airdrop.opens + 0.3)
	_go(1)
	equal(_airdrop.offer(_me), "Jump out", "the door is open")
	_controller.press(&"jump")
	await until(func() -> bool: return _me.drop == Fighter.Drop.FALL, "falls")
	var start: Vector3 = _me.position
	await _wait(1.6)
	check(start.y - _me.position.y > 14.0, "falls fast: %.1f m" % (start.y - _me.position.y))
	equal(_me.drop, Fighter.Drop.FALL, "falls on")
	_controller.interact()
	await until(func() -> bool: return _me.drop == Fighter.Drop.GLIDE, "the parachute opens by hand")
	await _wait(1.5)
	var high: Vector3 = _me.position
	_me.yaw = atan2(high.x, high.z) # Towards the middle.
	Input.action_press(&"move_forward")
	await _wait(1.5)
	Input.action_release(&"move_forward")
	var way: Vector3 = _me.position - high
	check(-way.y > 7.0 and -way.y < 11.0, "sinks slowly: %.1f m" % -way.y)
	check(way.dot(Vector3(-high.x, 0.0, -high.z).normalized()) > 6.0, "steers: %s" % way)
	_go(FAST)
	await _land()
	_go(1)
	_check_place(_me, "I")
	equal(_referee.records[1].health, Referee.MAX_HEALTH, "a soft landing")
	check(_mode.news_line().begins_with("Peace for"), "time to find a weapon: " + _mode.news_line())
	await _wait(0.3)
	check(_me.model.is_visible_in_tree() or not Settings.third_person, "seen again")
	var before: Vector3 = _me.position
	_controller.press(&"jump")
	await until(func() -> bool: return _me.position.y > before.y + 0.3, "jumping is jumping again")
	equal(_me.drop, DOWN, "nobody flies twice")


func test_who_never_jumps_is_thrown_out() -> void:
	if not await _board(&"valley", 1):
		return
	_hold_bots()
	_go(FAST)
	await _until_age(_airdrop.seconds - 0.5)
	equal(_me.drop, Fighter.Drop.PLANE, "stays until the end")
	await until(func() -> bool: return _me.drop == Fighter.Drop.FALL, "thrown out")
	check(maxf(absf(_me.position.x), absf(_me.position.z)) < _arena.map.half, "inside the map")
	await until(func() -> bool: return _me.drop == Fighter.Drop.GLIDE, "opens by itself", 10.0)
	check(_me.position.y - _airdrop.surface_below(_me.position) > 20.0, "high enough")
	await _land()
	_check_place(_me, "I")
	check(_airdrop.age() < _airdrop.total_time() + 8.0, "down after %.1f s" % _airdrop.age())


## Every map, several lines: bots land alive where they can walk, not all in one place.
func test_bots_land_everywhere() -> void:
	for map: StringName in [&"fort", &"street", &"village", &"valley"] as Array[StringName]:
		for flight: int in 3:
			if not await _board(map, 7):
				return
			_go(FAST)
			var jumps: Dictionary[int, float] = {}
			var landed: Dictionary[int, Vector3] = {}
			await until(func() -> bool:
				for bot: Fighter in _arena.fighters.values():
					if bot.drop != Fighter.Drop.PLANE and not jumps.has(bot.id):
						jumps[bot.id] = _airdrop.age()
					if not bot.is_dropping() and not landed.has(bot.id):
						landed[bot.id] = bot.position
						_check_place(bot, "%s %d" % [map, bot.id])
				return landed.size() == 8, "%s: all land" % map, 30.0)
			print("     %s: down after %.1f s, first jump %.1f, last %.1f" % [map, _airdrop.age(), jumps.values().min(), jumps.values().max()])
			check(jumps.values().max() - jumps.values().min() > 1.0, "%s: they jump one by one" % map)
			var apart: float = 0.0
			for a: Vector3 in landed.values():
				for b: Vector3 in landed.values():
					apart = maxf(apart, a.distance_to(b))
			check(apart > _arena.map.half * 0.5, "%s: spread over %.0f m" % [map, apart])
			check(_arena.fighters.values().all(func(f: Fighter) -> bool: return f.alive), "%s: all live" % map)
			_go(1)


## Roofs, trees, rocks, water, cliffs and corners: from everywhere one gets to a good place.
func test_nobody_gets_stuck() -> void:
	for map: StringName in [&"fort", &"street", &"village", &"valley"] as Array[StringName]:
		if not await _board(map, 7):
			return
		_hold_bots()
		await until(func() -> bool: return not _airdrop._connected.is_empty(), "the map is known", 10.0)
		_go(FAST)
		for turn: int in 8:
			var starts: Dictionary[int, Vector3] = {}
			for fighter: Fighter in _arena.fighters.values():
				var edge: float = _arena.map.half - 2.0
				var at: Vector3 = Vector3(randf_range(-edge, edge), 0.0, randf_range(-edge, edge))
				if turn == 0: # On top of something, or into a corner.
					at = Vector3(edge, 0.0, edge * (1.0 if fighter.id % 2 else -1.0))
				at.y = _airdrop.surface_below(Vector3(at.x, _airdrop.height, at.z)) + 12.0
				starts[fighter.id] = at
				fighter.position = at
				fighter.velocity = Vector3.ZERO
				_airdrop._held.erase(fighter.id)
				_airdrop._way_out.erase(fighter.id)
				fighter.set_drop(Fighter.Drop.GLIDE)
				# Pushing against whatever is there.
				fighter.wish = Vector2.from_angle(randf() * TAU) if fighter.role == Fighter.Role.BOT else Vector2.ZERO
			var down: Array[int] = []
			await until(func() -> bool:
				for fighter: Fighter in _arena.fighters.values():
					if not fighter.is_dropping() and not down.has(fighter.id):
						down.append(fighter.id)
						fighter.wish = Vector2.ZERO
						_check_place(fighter, "%s from %s" % [map, starts[fighter.id]])
				return down.size() == 8, "%s: all get down from %s" % [map, starts], 15.0)
		_go(1)


func test_nothing_happens_in_the_air() -> void:
	if not await _board(&"village", 1):
		return
	_hold_bots()
	_bot = _arena.fighters[-1]
	for record: Referee.Record in _referee.records.values():
		record.protected_until = 0.0
		record.weapons.grenades = 1
		record.weapons.medkits = 1
	for drop: Fighter.Drop in [Fighter.Drop.PLANE, Fighter.Drop.FALL, Fighter.Drop.GLIDE] as Array[Fighter.Drop]:
		_me.set_drop(drop)
		_bot.set_drop(drop)
		_bot.position = _me.position + Vector3.FORWARD * 3.0
		_referee.hurt(1, -1, 50, Weapon.Id.RIFLE)
		_referee.hurt(1, 0, 50, -1)
		_referee.hurt(1, 1, 50, Weapon.Id.GRENADE)
		equal(_referee.records[1].health, Referee.MAX_HEALTH, "no harm in %d" % drop)
		check(not _referee.fire(1, Weapon.Id.PISTOL, _me.network_position() + _me.eye(), Vector3.FORWARD), "no shots")
		check(not _referee.throw_grenade(1, Vector3.FORWARD), "no grenades")
		_referee.records[1].health = 50
		_referee.start_healing(1)
		equal(_referee.records[1].healed_at, 0.0, "no healing")
		_referee.records[1].health = Referee.MAX_HEALTH
		var place: Vector3 = _me.position
		_me.position = _arena.map.pads[0][1]
		Net.publish_state(1, PackedFloat32Array([place.x, place.y, place.z, 0, 0, 0, _me.posture()]))
		check(not _referee.pick(1, 0), "no picking")
		_me.position = place
	for action: StringName in [&"fire", &"grenade", &"heal", &"reload"]:
		_controller.press(action)
	equal(_referee.records[1].weapons.grenades, 1, "buttons do nothing")


func _state(at: Vector3, drop: Fighter.Drop) -> PackedFloat32Array:
	return PackedFloat32Array([at.x, at.y, at.z, 0.0, 0.0, 0.0, float(drop << 4)])


## The bot plays somebody on another device whose messages this test writes.
func test_host_refuses_impossible_ways() -> void:
	if not await _board(&"village", 1):
		return
	_hold_bots()
	_bot = _arena.fighters[-1]
	_bot.role = Fighter.Role.REMOTE
	_airdrop.watch_over(_referee)
	var says: Callable = func(at: Vector3, drop: Fighter.Drop) -> bool:
		return _referee.accepts_state(-1, _state(at, drop))
	_go(FAST)
	await _until_age(_airdrop.opens + 1.0)
	_go(1)
	var plane: Vector3 = _airdrop.plane_at(_airdrop.age())
	var ground: Vector3 = _arena.map.spawns[0].origin
	check(says.call(plane, Fighter.Drop.PLANE), "sits in the plane")
	check(not says.call(plane + Vector3.UP * 20.0, Fighter.Drop.PLANE), "the plane is not up there")
	check(not says.call(ground, DOWN), "not from the plane to the ground")
	check(not says.call(plane, DOWN), "nobody walks in the sky")
	check(not says.call(plane + _airdrop.plane_velocity().normalized().rotated(Vector3.UP, PI / 2.0) * 25.0, Fighter.Drop.FALL),
			"jumps only out of the plane")
	check(says.call(plane + Vector3.DOWN, Fighter.Drop.FALL), "jumps")
	check(not says.call(plane, Fighter.Drop.PLANE), "not back into the plane")
	await _wait(0.5)
	var at: Vector3 = plane + Vector3(2.0, -10.0, 0.0)
	check(says.call(at, Fighter.Drop.FALL), "falls")
	check(not says.call(at + Vector3.DOWN * 40.0, Fighter.Drop.FALL), "not that fast")
	check(not says.call(at + Vector3.UP * 6.0, Fighter.Drop.FALL), "not up")
	check(not says.call(at + Vector3.RIGHT * 15.0, Fighter.Drop.GLIDE), "not to the side like that")
	check(says.call(at + Vector3.DOWN, Fighter.Drop.GLIDE), "opens")
	check(not says.call(at + Vector3.DOWN, Fighter.Drop.FALL), "the parachute stays open")
	check(not says.call(at + Vector3.DOWN * 2.0, DOWN), "lands only on something")
	# Down step by step, straight; then where the ground is.
	var high: float = at.y - 1.0
	var floor_height: float = _airdrop.surface_below(at)
	_go(FAST)
	while high > floor_height + 0.3:
		await _wait(0.4)
		high = maxf(high - 5.0, floor_height + 0.05)
		check(says.call(Vector3(at.x, high, at.z), Fighter.Drop.GLIDE), "glides at %.1f" % high)
	_go(1)
	at.y = floor_height + 0.05
	check(says.call(at, DOWN), "lands")
	await _wait(0.5)
	for drop: Fighter.Drop in [Fighter.Drop.PLANE, Fighter.Drop.FALL, Fighter.Drop.GLIDE] as Array[Fighter.Drop]:
		check(not says.call(at + Vector3.UP * 0.5, drop), "never flies again: %d" % drop)
	check(not says.call(at + Vector3.RIGHT * 30.0, DOWN), "walks from now on")
	check(says.call(at + Vector3.RIGHT, DOWN), "and that is fine")


func test_a_silent_device_is_put_down() -> void:
	if not await _board(&"village", 1):
		return
	_hold_bots()
	_bot = _arena.fighters[-1]
	_bot.role = Fighter.Role.REMOTE
	_airdrop.watch_over(_referee)
	_go(FAST)
	await _until_age(_airdrop.seconds + AirDrop.PATIENCE_PLANE - 0.5)
	check(_bot.is_dropping(), "some patience")
	await until(func() -> bool: return not _bot.is_dropping(), "put down")
	_check_place(_bot, "the silent one")
	check(not _airdrop.is_up(-1), "for good")
	_referee.records[-1].protected_until = 0.0
	_referee.hurt(-1, 0, 10, -1)
	equal(_referee.records[-1].health, Referee.MAX_HEALTH - 10, "and can be hurt")


func test_posture_carries_the_drop() -> void:
	if not await _board(&"village", 1):
		return
	_hold_bots()
	_bot = _arena.fighters[-1]
	for drop: Fighter.Drop in [Fighter.Drop.PLANE, Fighter.Drop.FALL, Fighter.Drop.GLIDE, DOWN] as Array[Fighter.Drop]:
		_me.set_drop(drop)
		var sent: PackedFloat32Array = _state(Vector3(3, 40, 2), drop)
		sent[6] = _me.posture()
		check(NetConfig.is_valid_state(sent), "valid")
		_bot.apply_snapshot(sent)
		equal(_bot.drop, drop, "same on the other side")
		equal(_bot.stance, Fighter.Stance.STAND, "nothing else changes")
	equal(Fighter.drop_in(9999.0), Fighter.Drop.GLIDE, "nonsense stays in range")


## The first wait of the storm starts after the landing, and all stages fit in every length.
func test_storm_waits_for_the_landing() -> void:
	for minutes: int in [0, 5] as Array[int]:
		if not await _board(&"valley", 1, minutes):
			return
		_hold_bots()
		await until(func() -> bool: return _mode.stage == 0, "the storm is planned")
		var total: float = _mode._drop_time()
		for stage: Array in BattleRoyale.STAGES:
			total += (stage[0] + stage[1]) * _mode._pace()
		check(absf(total - _mode.match_time) < 1.0, "%d minutes: %.0f of %.0f s" % [minutes, total, _mode.match_time])
		var first: float = _mode._wait_time() - _mode._age()
		check(first > _airdrop.total_time() + 50.0, "%d minutes: storm moves after %.0f s" % [minutes, first])
		check(_mode._peace() >= _airdrop.total_time() + BattleRoyale.PEACE, "peace lasts after the landing")
		check(_referee.records[1].protected_until >= _mode._peace() - 1.0, "for the host too")
