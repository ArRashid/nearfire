extends MatchCase
## The ladder of Arms Race, and that nobody gets around it.

const ID: StringName = &"arms_race"
const GUN: int = WeaponState.PISTOL_SLOT


func _start_race(bots: int = 1, minutes: int = 0) -> ArmsRace:
	Net.start_solo("Me", bots, ID, &"dock", minutes)
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == bots + 1, "match starts")
	_arena = tree.current_scene
	_me = _arena.fighters[1]
	_bot = _arena.fighters[-1]
	_controller = _arena.controller
	_referee = _arena.referee
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for id: int in _referee.records:
		_arena.fighters[id].wish = Vector2.ZERO
		_referee.records[id].protected_until = 0.0
	_put(_me, Vector3(0.0, 0.0, 6.0))
	_put(_bot, Vector3(-16.0, 0.0, 16.0))
	await _wait(0.1)
	return _arena.mode as ArmsRace


## Killer eliminates victim, who is back at once.
func _eliminate(victim: int, killer: int, weapon: int = Weapon.Id.RIFLE) -> void:
	_referee.records[victim].protected_until = 0.0
	_referee.hurt(victim, killer, 100, weapon)
	if _referee.running:
		_referee._respawn(victim)


func _same_guns(what: String) -> void:
	var mine: WeaponState = _controller.weapons
	var theirs: WeaponState = _referee.records[1].weapons
	for part: String in ["slots", "slot", "magazines", "parts", "bag", "shots", "grenades", "medkits"]:
		equal(mine.get(part), theirs.get(part), "%s: %s of both sides" % [what, part])


func test_every_length_has_a_ladder() -> void:
	var before: int = 0
	for minutes: int in GameMode.TIMES:
		var mode: ArmsRace = GameModes.create(ID, minutes)
		var total: int = 0
		for i: int in mode.steps.size():
			total += mode.needed(i)
			check(mode.needed(i) > 0, "step %d of %d minutes takes something" % [i, minutes])
			check(i == 0 or mode.steps[i][1] != mode.steps[i - 1][1], "step %d is another gun" % i)
		equal(total, mode.goal, "%d minutes: the steps add up" % minutes)
		check(total > before, "a longer match takes more")
		equal(mode.steps.back()[0], "Pistol", "the plain pistol is last")
		before = total
	var usual: ArmsRace = GameModes.create(ID)
	equal([usual.steps.size(), usual.goal], [11, 11], "usually every elimination gives a gun")


func test_climbing_and_winning() -> void:
	var mode: ArmsRace = await _start_race(2)
	for step: int in mode.steps.size():
		equal(_controller.weapons.current(), mode.steps[step][1], "gun of step %d" % step)
		equal(_controller.weapons.parts[GUN].size(), mode.steps[step][2].size(), "its attachments")
		equal(_controller.weapons.ammo(), _controller.weapons.magazine_size(), "full magazine")
		_same_guns("step %d" % step)
		equal(_me.model._rig.weapon, Weapon.of(mode.steps[step][1]), "it is in the hand")
		equal(mode.status(_arena.score, 1)[0], "%d / 11" % (step + 1), "status")
		check(_referee.running, "goes on")
		_eliminate(-1 - step % 2, 1, mode.steps[step][1])
		if step == 0:
			equal(_arena.hud().combat._note.text, "Step 2 of 11: Shotgun, long magazine", "said")
			check(mode.news_line().begins_with("Next: Rifle, 4x"), "what follows: %s" % mode.news_line())
	check(_arena.finished, "the last step wins")
	equal(mode.ranking(_arena.score)[0], 1, "winner")


func test_ranking_goes_by_steps() -> void:
	var mode: ArmsRace = await _start_race(2)
	_eliminate(-2, -1)
	_eliminate(-2, 1)
	_eliminate(-2, 1)
	equal(mode.ranking(_arena.score), [1, -1, -2] as Array[int], "more steps first")
	_eliminate(1, 1, Weapon.Id.GRENADE)
	_eliminate(1, 1, Weapon.Id.GRENADE)
	equal(mode.ranking(_arena.score), [-1, 1, -2] as Array[int], "not more eliminations")
	equal(mode.status(_arena.score, 1), ["1 / 11", "your step", "2", Net.roster[-1].name] as Array[String], "status")


func test_own_blast_costs_a_step_and_enemies_do_not() -> void:
	var mode: ArmsRace = await _start_race()
	_eliminate(-1, 1)
	_eliminate(-1, 1)
	equal(mode.step_of(1), 2, "third gun")
	_eliminate(1, -1)
	equal(mode.step_of(1), 2, "an enemy costs nothing")
	equal(_controller.weapons.parts[GUN].get(Item.Part.SCOPE), Item.SCOPE_4X, "the same gun after coming back")
	_same_guns("after coming back")
	_referee.hurt(1, 0, 100, 0)
	_referee._respawn(1)
	equal(mode.step_of(1), 2, "nor does nobody")
	_eliminate(1, 1, Weapon.Id.GRENADE)
	equal(mode.step_of(1), 1, "an own blast costs one step")
	equal(_controller.weapons.current(), Weapon.Id.SCATTER, "back to the shotgun")
	_same_guns("after the blast")
	check(_arena.hud().combat._note.text.begins_with("Back to step 2"), "said")
	for i: int in 3:
		_eliminate(1, 1, Weapon.Id.GRENADE)
	equal(mode.step_of(1), 0, "not below the first")
	_eliminate(-1, 1, Weapon.Id.RAM)
	equal(mode.step_of(1), 0, "running somebody over does not count")


func test_everybody_sees_the_gun_of_a_bot() -> void:
	var mode: ArmsRace = await _start_race()
	_eliminate(1, -1)
	equal(_bot.model._rig.weapon, Weapon.of(Weapon.Id.SCATTER), "at once")
	_eliminate(-1, -1, Weapon.Id.GRENADE)
	equal(mode.step_of(-1), 0, "fell back")
	equal(_bot.model._rig.weapon, Weapon.of(Weapon.Id.RIFLE), "also after a step back")


## Eliminated somebody after the own end, for example with a barrel.
func test_a_late_elimination_counts_in_the_next_life() -> void:
	var mode: ArmsRace = await _start_race()
	_referee.hurt(1, -1, 100, 0)
	_referee.hurt(-1, 1, 100, Weapon.Id.GRENADE)
	equal(mode.step_of(1), 1, "counts")
	_referee._respawn(1)
	equal(_controller.weapons.current(), Weapon.Id.SCATTER, "the next gun")
	_same_guns("next life")


func test_only_health_lies_around() -> void:
	await _start_race()
	for i: int in _arena.map.pads.size():
		var health: bool = _arena.map.pads[i][0] == ArenaMap.HEALTH_PAD
		equal([_arena._pads[i].available, _arena._pads[i].visible, _referee.pad_available(i)], [health, health, health], "pad %d" % i)
		if not health:
			_put(_me, _arena.map.pads[i][1])
			await tree.physics_frame
			check(not _referee.pick(1, i), "a request does not help")
	_eliminate(-1, 1)
	_eliminate(1, -1)
	equal(_arena.loot.size(), 0, "nothing falls to the ground")


func test_the_bag_changes_nothing() -> void:
	await _start_race()
	_eliminate(-1, 1)
	_eliminate(-1, 1)
	var before: Array = _referee.records[1].weapons.pack().duplicate(true)
	for move: int in WeaponState.Move.values():
		for a: int in range(-1, 4):
			for b: int in range(-1, 4):
				_referee.arrange(1, move, a, b)
	for slot: int in range(-1, 4):
		_referee.use_slot(1, slot)
	check(not _referee.throw_grenade(1, Vector3.FORWARD), "no grenades")
	equal(_referee.records[1].weapons.pack(), before, "the host refuses everything")
	equal(_arena.loot.size(), 0, "nothing on the ground")
	_controller.press(&"swap")
	_controller.press(&"bag")
	var panel: BagPanel = _arena._hud._bag
	check(panel.visible, "it opens")
	for from: BagSlot in panel._slots:
		for to: BagSlot in panel._slots:
			panel._on_moved(from, to)
		panel._on_tapped(from)
		panel._on_tapped(from)
	_eliminate(-1, 1) # With the bag open.
	_arena._hud.toggle_bag()
	equal(_controller.weapons.current(), Weapon.Id.MARKSMAN, "next gun")
	_same_guns("after the bag")


## The own shot eliminates, with the finger on the trigger and the eye behind the lens.
func test_new_gun_in_the_middle_of_a_burst() -> void:
	var mode: ArmsRace = await _start_race()
	_put(_bot, Vector3(0.0, 0.0, 1.0))
	_referee.records[-1].health = 30
	await _wait(0.1)
	_controller.press(&"scope")
	check(_controller.camera.zoom != PlayerCamera.Zoom.NONE, "aims")
	_arena._hud.touch.firing = true
	await until(func() -> bool: return mode.step_of(1) == 1, "eliminates")
	equal(_controller.camera.zoom, PlayerCamera.Zoom.NONE, "no longer behind the old scope")
	equal(_controller.weapons.ammo(), 9, "the shotgun is full")
	_same_guns("at once")
	await _wait(0.6)
	_arena._hud.touch.firing = false
	await _wait(0.2)
	_same_guns("after the burst")
	_controller.press(&"fire")
	await _wait(0.2)
	equal(_controller.weapons.ammo(), 8, "it fires")
	_same_guns("after the first shot")


## The same for a player on another device, whose last shots are still on their way.
func test_shots_on_their_way_do_not_cost_ammo() -> void:
	var mode: ArmsRace = await _start_race()
	var theirs: WeaponState = _referee.records[1].weapons
	var mine: WeaponState = WeaponState.new()
	mode.equip_player(1, mine)
	var fire: Callable = func(gun: int) -> void:
		_referee._on_action(1, [Messages.Action.FIRE, gun, _me.position + _me.eye(), Vector3.UP, -1])
	for i: int in 4:
		mine.magazines[GUN] -= 1
		mine.shots += 1
	for i: int in 2:
		fire.call(Weapon.Id.RIFLE)
		await _wait(0.2)
	_eliminate(-1, 1)
	equal([theirs.current(), theirs.ammo(), theirs.shots], [Weapon.Id.SCATTER, 9, 2], "host has the next gun")
	mine.unpack(theirs.pack())
	for i: int in 2:
		fire.call(Weapon.Id.RIFLE)
	equal([theirs.ammo(), theirs.shots], [9, 4], "shots of the old gun do not use the new one")
	check(_referee._bags_to_send.has(1), "the bag is sent again")
	mine.unpack(theirs.pack())
	equal([mine.current(), mine.ammo(), mine.shots], [theirs.current(), 9, 4], "and both agree")


func test_ammo_never_runs_out() -> void:
	var mode: ArmsRace = await _start_race()
	for step: int in 4:
		for weapons: WeaponState in [_controller.weapons, _referee.records[1].weapons]:
			for reload: int in 20:
				weapons.magazines[GUN] = 0
				check(weapons.start_reload(weapons._reload_done), "reloads")
				weapons.update(weapons._reload_done)
				equal(weapons.ammo(), weapons.magazine_size(), "full again")
		_eliminate(-1, 1)
	equal(mode.step_of(1), 4, "on the way")


## Bots walk, fight and reload with every gun, also with the pistol.
func test_bots_fight_with_every_gun() -> void:
	var mode: ArmsRace = await _start_race()
	var brain: BotBrain = _arena._brains[-1]
	for step: int in [1, 3, 10]:
		mode._done[-1] = step
		_referee.rearm(-1)
		_put(_me, Vector3(0.0, 0.0, 6.0))
		_put(_bot, Vector3(0.0, 0.0, -1.0), PI)
		_me.health = 100
		_referee.records[1].health = 10000
		brain._reset()
		brain._think_clock = 0.0 # Looks before it turns away to walk.
		check(brain._is_armed(), "has what it needs")
		brain.process_mode = Node.PROCESS_MODE_INHERIT
		await until(func() -> bool: return _referee.records[1].health < 10000, "step %d hits" % step, 15.0)
		_referee.records[-1].weapons.magazines[GUN] = 1
		await until(func() -> bool: return _referee.records[-1].weapons.ammo() > 1, "step %d reloads" % step, 15.0)
		brain.process_mode = Node.PROCESS_MODE_DISABLED


func test_a_full_lobby_needs_more_eliminations() -> void:
	var mode: ArmsRace = ArmsRace.new()
	mode.assign([1, -1, -2, -3])
	equal(mode.needed(0), 1, "four players")
	mode = ArmsRace.new()
	mode.assign([1, -1, -2, -3, -4])
	equal([mode.needed(0), mode.needed(10)], [2, 2], "five players")
