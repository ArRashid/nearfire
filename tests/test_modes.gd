extends MatchCase
## Free for All is covered by the other tests. This checks that a mode with quite
## different rules works without changing anything outside modes/.

const ID: StringName = &"last_one_standing"
const ROYALE: StringName = &"battle_royale"


func after_each() -> void:
	GameModes._modes.erase(ID)
	Settings.game_mode = GameModes.DEFAULT
	await super.after_each()


func _start_last_one() -> LastOneStanding:
	GameModes._modes[ID] = LastOneStanding
	Net.start_solo("Me", 2, ID)
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == 3, "match starts")
	_arena = tree.current_scene
	_referee = _arena.referee
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for i: int in 3:
		_arena.fighters.values()[i].wish = Vector2.ZERO
		_put(_arena.fighters.values()[i], Vector3(i * 2.0 - 2.0, 0.0, 0.0))
	await _wait(0.1)
	return _arena.mode as LastOneStanding


func test_every_mode_is_complete() -> void:
	for id: StringName in GameModes.ids():
		var mode: GameMode = GameModes.create(id)
		check(not mode.title.is_empty() and not mode.description().is_empty(), "%s has texts" % id)
		check(mode.min_players >= 2 and mode.min_players <= NetConfig.MAX_PLAYERS, "%s players" % id)
		check(mode.match_time > 0.0, "%s ends" % id)
	check(GameModes.create(&"nonsense") is FreeForAll, "unknown id gives the default")


func test_last_one_standing_ends_with_a_winner() -> void:
	var mode: LastOneStanding = await _start_last_one()
	if mode == null:
		return
	equal(mode.status(_arena.score, 1)[0], "3", "status")
	mode.respawn_time = 0.0
	_referee.hurt(-1, -2, 100, Weapon.Id.RIFLE)
	await _wait(0.4)
	check(not _arena.fighters[-1].alive, "no respawn")
	check(_referee.running, "two are left, so it goes on")
	_referee.hurt(1, -2, 100, Weapon.Id.RIFLE)
	check(_arena.finished, "one is left, so it ends")
	equal(mode.ranking(_arena.score), [-2, 1, -1] as Array[int], "ranked by survival")


func test_zone_hurts_only_outside() -> void:
	var mode: LastOneStanding = await _start_last_one()
	if mode == null:
		return
	_put(_arena.fighters[-1], Vector3(-16.0, 0.0, 16.0))
	mode.zone_on = true
	await until(func() -> bool: return not _arena.fighters[-1].alive, "the zone eliminates")
	equal(mode.told, [LastOneStanding.RADIUS], "news arrives")
	equal(_arena.fighters[1].health, Referee.MAX_HEALTH, "safe inside")
	equal(_arena.score.kills.values().max(), 0, "nobody gets a point")


func test_leaving_ends_the_match() -> void:
	if await _start_last_one() == null:
		return
	Net.player_left.emit(-1)
	Net.player_left.emit(-2)
	await until(func() -> bool: return _arena.finished, "nobody is left to fight")


func test_menus_offer_several_modes() -> void:
	var page: ScreenMode = ScreenMode.new()
	tree.root.add_child(page)
	page.enter()
	equal(page.cards().size(), GameModes.ids().size(), "every mode has a card")
	for card: MapCard in page.cards():
		if card.title() == "Battle Royale":
			card.pressed.emit()
	equal(Settings.game_mode, ROYALE, "choice is kept")
	page.free()
	var screen: ScreenSolo = ScreenSolo.new()
	tree.root.add_child(screen)
	check(_button(screen, "Battle Royale") != null, "choice is shown")
	Settings.game_map = GameMaps.DEFAULT
	screen.free()


# --- Battle Royale -----------------------------------------------------------------

func _start_royale(bots: int) -> BattleRoyale:
	Net.start_solo("Me", bots, ROYALE, &"village")
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == bots + 1, "match starts")
	_arena = tree.current_scene
	_me = _arena.fighters[1]
	_controller = _arena.controller
	_referee = _arena.referee
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for record: Referee.Record in _referee.records.values():
		record.protected_until = 0.0
	await _wait(0.1)
	return _arena.mode as BattleRoyale


func test_storm_plan_fills_the_match() -> void:
	var seconds: float = 0.0
	for stage: Array in BattleRoyale.STAGES:
		seconds += stage[0] + stage[1]
	equal(seconds, BattleRoyale.new().match_time, "stages last as long as the match")
	equal(seconds, 600.0, "ten minutes")
	for id: StringName in GameMaps.for_mode(ROYALE):
		var map: ArenaMap = GameMaps.create(id)
		tree.root.add_child(map)
		equal(map.circles.size(), BattleRoyale.STAGES.size() + 1, "%s has a circle for every stage" % id)
		for i: int in range(1, map.circles.size()):
			check(map.circles[i] < map.circles[i - 1], "the circle gets smaller")
		check(map.circles[0] >= map.half * sqrt(2.0), "the first one covers the corners of %s" % id)
		for spawn: Transform3D in map.spawns:
			check(Vector2(spawn.origin.x, spawn.origin.z).length() < map.circles[0], "nobody starts in the storm")
		map.free()


func test_the_host_chooses_the_length() -> void:
	for id: StringName in GameModes.ids():
		check(GameMode.TIMES.has(roundi(GameModes.create(id).match_time / 60.0)), "%s: usual length is offered" % id)
	equal(GameModes.create(ROYALE, 20).match_time, 1200.0, "seconds")
	equal((GameModes.create(&"free_for_all", 8) as FreeForAll).kill_limit, FreeForAll.new().kill_limit, "8 minutes as before")
	check((GameModes.create(&"free_for_all", 20) as FreeForAll).kill_limit > 40, "longer needs more eliminations")
	Net.start_solo("Me", 1, ROYALE, &"village", 5)
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == 2, "match starts")
	_arena = tree.current_scene
	check(_arena.time_left > 290.0 and _arena.time_left <= 300.0, "the clock starts at 5 minutes")
	var mode: BattleRoyale = _arena.mode
	var seconds: float = 0.0
	for stage: int in BattleRoyale.STAGES.size():
		mode.stage = stage
		seconds += mode._wait_time() + mode._move_time()
	equal(seconds, 300.0, "the storm fits")


func test_the_menu_offers_lengths() -> void:
	var screen: ScreenSolo = ScreenSolo.new()
	tree.root.add_child(screen)
	var button: Button = _button(screen, "8 min")
	check(button != null, "the usual length is shown")
	if button:
		button.pressed.emit()
		equal([button.text, Settings.match_minutes], ["10 min", 10], "the next one")
		var page: ScreenMode = ScreenMode.new()
		tree.root.add_child(page)
		page.enter()
		page.cards()[GameModes.ids().find(ROYALE)].pressed.emit()
		page.free()
		screen.enter()
		equal([button.text, Settings.match_minutes], ["10 min", 0], "another mode starts with its own")
	Settings.match_minutes = 0
	Settings.game_map = GameMaps.DEFAULT
	screen.free()


## Neither names nor the small map may give away where somebody hides.
func test_royale_hides_where_others_are() -> void:
	await _start_royale(1)
	var bot: Fighter = _arena.fighters[-1]
	_put(_me, Vector3(0.0, 0.1, 3.0))
	_put(bot, Vector3(0.0, 0.1, -3.0))
	await _wait(0.2)
	check(not bot._tag.visible, "no name")
	var eye: Vector3 = bot.position + bot.eye()
	check(_referee.fire(-1, Weapon.Id.PISTOL, eye, Vector3.UP), "it fires")
	check(_arena.hud().combat.small_map.shots.is_empty(), "no mark on the map")


func test_the_large_map_is_offered_first() -> void:
	equal(GameMaps.for_mode(ROYALE)[0], &"valley", "first")
	check(GameMaps.for_mode(ROYALE).has(&"village"), "the smaller ones stay")


func test_royale_starts_with_a_pistol_and_finds_a_rifle() -> void:
	await _start_royale(2)
	for weapons: WeaponState in [_controller.weapons, _referee.records[1].weapons,
			_referee.records[-1].weapons]:
		equal(weapons.current(), Weapon.Id.PISTOL, "pistol in hand")
		equal([weapons.medkits, weapons.grenades], [0, 0], "nothing else")
	_put(_me, _arena.map.pads[1][1])
	await until(func() -> bool: return _controller.weapons.current() == Weapon.Id.RIFLE, "takes a rifle")
	await _wait(0.3)
	check(not _arena._pads[1].available, "it does not come back")


func test_storm_moves_and_hurts() -> void:
	var mode: BattleRoyale = await _start_royale(2)
	equal(mode.stage, 0, "the first circle is announced")
	check(mode.news_line().contains("Peace for"), "peace is shown")
	_arena.time_left -= BattleRoyale.PEACE
	check(mode.news_line().contains("Storm in"), "the wait is shown")
	equal(mode.zone().z, _arena.map.circles[0], "no storm yet")
	check(not mode.is_closing(), "it waits")
	_put(_me, Vector3(mode.to_zone.x, 0.1, mode.to_zone.y))
	var away: Vector3 = Vector3(-signf(mode.to_zone.x) * 20.5, 0.1, -signf(mode.to_zone.y) * 20.5)
	_put(_arena.fighters[-1], away)
	_arena.time_left -= (BattleRoyale.STAGES[0][0] + BattleRoyale.STAGES[0][1] - 1.5
			- BattleRoyale.PEACE)
	await _wait(1.2)
	check(mode.is_closing(), "the small map knows that it moves")
	check(mode.zone().z < 19.0, "the circle has closed: %.1f" % mode.zone().z)
	check(_arena.fighters[-1].health < 100, "hurt outside")
	equal(_me.health, 100, "safe inside")
	check(mode.is_danger(away) and not mode.is_danger(_me.position), "bots know the difference")
	await until(func() -> bool: return mode.stage == 1, "the next circle follows")
	check(Vector2(mode.to_zone.x - mode.from_zone.x, mode.to_zone.y - mode.from_zone.y).length()
			+ mode.to_zone.z <= mode.from_zone.z + 0.01, "it lies inside the last one")


func test_storm_brings_dark_weather_and_lightning() -> void:
	var mode: BattleRoyale = await _start_royale(1)
	var storm: Storm = _arena.find_children("*", "Storm", true, false)[0]
	mode.from_zone = Vector3(0.0, 0.0, 9.0)
	mode.to_zone = mode.from_zone
	_referee.records[1].protected_until = INF
	_put(_me, Vector3(0.0, 0.1, 0.0))
	await _wait(1.0)
	var sun: float = storm._sun.light_energy
	check(not storm._sky.visible, "the sky is clear in the circle")
	_put(_me, _arena.map.on_ground(Vector3(20.0, 0.0, 20.0)) + Vector3.UP * 0.1)
	await _wait(1.5)
	check(storm._sky.visible and storm._sun.light_energy < sun * 0.3, "dark outside")
	check(storm._rain[0].visible, "it rains in the open")
	for i: int in 20:
		storm._strike(_me.position, 5.0)
		check(storm._bolt.mesh.get_aabb().size.y > 10.0, "a bolt from the clouds to the ground")
	storm._roof = true
	storm._roof_clock = INF
	await _wait(0.5)
	check(not storm._rain[0].visible, "but not under a roof")


func test_bots_run_from_the_storm() -> void:
	var mode: BattleRoyale = await _start_royale(1)
	var bot: Fighter = _arena.fighters[-1]
	_put(_me, Vector3(20.0, 0.1, -20.0))
	_put(bot, Vector3(-20.0, 0.1, 19.0))
	mode.from_zone = Vector3(0.0, 0.0, 12.0)
	mode.to_zone = mode.from_zone
	_referee.records[-1].protected_until = INF
	_referee.records[1].protected_until = INF
	_arena._brains[-1].process_mode = Node.PROCESS_MODE_INHERIT
	await until(func() -> bool: return mode.depth(bot.position) < -2.0, "reaches the circle", 9.0)


func test_watching_others_after_the_end() -> void:
	var mode: BattleRoyale = await _start_royale(3)
	_referee.hurt(1, -1, 100, Weapon.Id.PISTOL)
	check(_arena._hud.combat._death.text.contains("Place 4 of 4"), "place is shown")
	await until(func() -> bool: return _controller.viewed != _me, "the view moves on")
	var first: Fighter = _controller.viewed
	equal(_controller.camera.get_parent(), first, "the camera follows")
	_controller.press(ControlCatalog.FIRE)
	check(_controller.viewed != first and _controller.viewed.alive, "fire shows the next one")
	Net.player_left.emit(_controller.viewed.id)
	await _wait(0.1)
	check(is_instance_valid(_controller.camera) and _controller.viewed.alive, "a leaver is replaced")
	_referee.hurt(_controller.viewed.id, 0, 100, -1)
	check(_arena.finished, "one is left")
	equal(mode.ranking(_arena.score).back(), 1, "first out is last")


func _button(screen: Node, text: String) -> Button:
	for button: Button in screen.find_children("*", "Button", true, false):
		if button.text == text:
			return button
	return null


## A hurt bot in Battle Royale gets out of sight and heals; one with full health does not.
func test_careful_bots_heal() -> void:
	await _start_mode_for_bots()
	var brain: BotBrain = _arena._brains[-1]
	var record: Referee.Record = _arena.referee.records[-1]
	record.weapons.medkits = 1
	record.protected_until = 0.0
	_arena.fighters[1].position = _arena.map.spawns[0].origin
	_arena.fighters[-1].position = _arena.map.spawns[4].origin
	await tree.create_timer(1.0).timeout
	equal(record.weapons.medkits, 1, "healthy bots keep their medkit")
	_arena.referee.hurt(-1, 0, 60, 0)
	brain._unseen_for = 5.0
	await until(func() -> bool: return record.weapons.medkits == 0, "uses the medkit", 8.0)
	equal(record.health, 40 + Referee.HEAL, "and feels better")


## On the large map armed bots notice people across a field, but not in the first minutes.
func test_bots_look_far_on_the_large_map() -> void:
	await _start_mode_for_bots()
	var mode: BattleRoyale = _arena.mode
	_arena.time_left = mode.match_time - 30.0
	var early: float = mode.bot_sight(true)
	_arena.time_left = mode.match_time - 270.0
	check(early < 20.0 and mode.bot_sight(true) >= 40.0, "%.0f m, then %.0f m" % [early, mode.bot_sight(true)])
	check(mode.bot_sight(false) < 15.0, "a gun comes first")


func _start_mode_for_bots() -> void:
	Net.start_solo("Me", 1, &"battle_royale", &"valley")
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == 2, "match starts", 20.0)
	_arena = tree.current_scene
	_arena.controller.process_mode = Node.PROCESS_MODE_DISABLED
	await tree.create_timer(0.2).timeout
