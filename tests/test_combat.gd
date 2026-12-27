extends TestCase
## Rules on the host, in a real arena with the bots' brains switched off.

var _arena: Arena


func _start(bots: int, brains: bool = false) -> void:
	Net.start_solo("Me", bots)
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == bots + 1, "match starts")
	_arena = tree.current_scene
	_arena.referee.mode.protection_time = 0.0
	for record: Referee.Record in _arena.referee.records.values():
		record.protected_until = 0.0
	if not brains:
		for brain: Node in _arena._brains.values():
			brain.process_mode = Node.PROCESS_MODE_DISABLED
	await tree.physics_frame
	await tree.physics_frame


func _put(id: int, at: Vector3) -> void:
	_arena.fighters[id].position = at
	_arena.fighters[id].velocity = Vector3.ZERO


func _fire(id: int, at: Vector3, weapon: int = Weapon.Id.RIFLE) -> bool:
	var origin: Vector3 = _arena.fighters[id].position + _arena.fighters[id].eye()
	return _arena.referee.fire(id, weapon, origin, origin.direction_to(at + Vector3.UP * 1.3))


func after_each() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	tree.root.get_node("Flow").leave_to_menu()
	await until(func() -> bool: return tree.current_scene is Menu, "back to menu")


func test_every_gun_has_its_own_voice() -> void:
	var heard: Array[AudioStream] = []
	var echoes: Array[float] = []
	for id: int in [Weapon.Id.PISTOL, Weapon.Id.RIFLE, Weapon.Id.SCATTER, Weapon.Id.MARKSMAN]:
		var weapon: Weapon = Weapon.of(id)
		for sound: AudioStream in weapon.sounds + ([weapon.far_sound, weapon.reload_sound] as Array[AudioStream]):
			check(sound != null and not heard.has(sound), "%s shares no sound" % weapon.title)
			heard.append(sound)
		echoes.append(weapon.sounds[0].get_length())
	for i: int in range(1, echoes.size()):
		check(echoes[i] > echoes[i - 1], "heavier guns echo longer")


func test_weapon_timing() -> void:
	var weapons: WeaponState = WeaponState.new()
	var shots: int = 0
	for i: int in 100: # 1 s, asking 100 times.
		if weapons.try_fire(i * 0.01, 0.1):
			shots += 1
	check(shots >= 6 and shots <= 7, "rifle rate is kept with tolerance: %d" % shots)
	equal(weapons.ammo(), 30 - shots, "ammo is used")
	check(weapons.start_reload(2.0), "reload starts")
	check(not weapons.try_fire(2.5), "no shot while reloading")
	check(weapons.try_fire(3.7), "shot after the reload")
	equal(weapons.ammo(), 29, "magazine was full")
	weapons.take(Weapon.Id.MARKSMAN)
	equal(weapons.current(), Weapon.Id.MARKSMAN, "pickup is in hand")
	weapons.use_slot(WeaponState.PISTOL_SLOT, 5.0)
	equal(weapons.current(), Weapon.Id.PISTOL, "pistol stays")
	await tree.process_frame


func test_damage_walls_and_cheats() -> void:
	await _start(1)
	_put(1, Vector3(0.0, 0.0, 5.0))
	_put(-1, Vector3(0.0, 0.0, -5.0))
	var referee: Referee = _arena.referee
	var bot: Fighter = _arena.fighters[-1]
	check(_fire(1, bot.position), "shot is accepted")
	equal(bot.health, 86, "rifle damage")
	check(not _fire(1, bot.position), "second shot at once is refused")
	await tree.create_timer(0.3).timeout
	check(not _fire(1, bot.position, Weapon.Id.MARKSMAN), "cannot use a weapon that is not in hand")
	check(not referee.fire(1, Weapon.Id.RIFLE, bot.position + Vector3.UP, Vector3.DOWN),
			"cannot shoot from somewhere else")
	check(not referee.fire(1, Weapon.Id.RIFLE, Vector3(NAN, 0, 0), Vector3.UP), "NaN is refused")
	for junk: Array in [[0], [0, "x", 1, 2, 3], [99], ["x"], [2, "yes"], [3, 1],
			[4, 9999], [4, "a"], [5, 0, 99, 99], [5, 1, -1, 7], [5, 77, 0, 0], [7, -5], [8, 50], []]:
		if junk: # Net drops empty ones.
			referee._on_action(1, junk)
	equal(bot.health, 86, "nothing above did damage")
	_put(1, Vector3(5.0, 0.0, 7.0)) # container-wide stands at 5, 3
	_put(-1, Vector3(5.0, 0.0, -1.0))
	await tree.physics_frame
	check(_fire(1, bot.position), "shot at a wall is fired")
	equal(bot.health, 86, "walls stop shots")


func test_rewind_uses_what_the_shooter_saw() -> void:
	await _start(1)
	_put(-1, Vector3(0.0, 0.0, -5.0))
	var referee: Referee = _arena.referee
	var flat: Array = [0.0, 0.0, -5.0, 0.0, 0.0, 1.0, 0.0]
	referee._remember(999, PackedInt32Array([-1]), PackedFloat32Array(flat))
	referee._remember(1000, PackedInt32Array([-1]), PackedFloat32Array(flat))
	referee._remember(1001, PackedInt32Array([-1]), PackedFloat32Array(flat))
	_put(-1, Vector3(6.0, 0.0, 8.0))
	equal(referee._position_at(-1, 1001), Vector3(0.0, 0.0, -5.0), "old position for a client")
	equal(referee._position_at(-1, -1).x, 6.0, "current position for the host")
	await tree.process_frame


func test_elimination_respawn_and_pickups() -> void:
	await _start(1)
	var referee: Referee = _arena.referee
	referee.mode.respawn_time = 0.4
	var bot: Fighter = _arena.fighters[-1]
	referee.hurt(-1, 1, 250, Weapon.Id.RIFLE)
	check(not bot.alive, "bot is out")
	equal(_arena.score.kills[1], 1, "one point")
	equal(_arena.score.deaths[-1], 1, "one loss")
	referee.hurt(-1, 1, 250, Weapon.Id.RIFLE)
	equal(_arena.score.kills[1], 1, "no points for a body")
	await until(func() -> bool: return bot.alive, "bot returns")
	equal(bot.health, 100, "full health")
	referee.hurt(1, -1, 70, Weapon.Id.RIFLE)
	_put(1, _arena.map.pads[3][1])
	await until(func() -> bool: return _arena.fighters[1].health == 80, "health pad heals 50")
	check(not referee.pad_available(3), "pad is used up")
	_put(1, _arena.map.pads[0][1])
	await until(func() -> bool: return _arena.controller.weapons.current() == Weapon.Id.MARKSMAN,
			"marksman is picked up")
	_arena.controller.swap()
	equal(referee.records[1].weapons.current(), Weapon.Id.PISTOL, "host agrees on the swap")
	equal(_arena.controller.weapons.current(), Weapon.Id.PISTOL, "player holds the pistol")


func test_soldier_poses() -> void:
	var soldier: SoldierModel = SoldierModel.new()
	tree.root.add_child(soldier)
	var skeleton: Skeleton3D = soldier.find_child("Skeleton3D", true, false)
	# Follows the hand after the arms were put on the weapon.
	var hands: Array[BoneAttachment3D] = []
	for bone: String in ["R_Hand", "L_Hand"]:
		var follower: BoneAttachment3D = BoneAttachment3D.new()
		follower.bone_name = bone
		skeleton.add_child(follower)
		hands.append(follower)
	var head: int = skeleton.find_bone("Head")
	var foot: int = skeleton.find_bone("R_Foot")
	for moving: bool in [false, true]:
		soldier.animate(Vector3(0.0, 0.0, -5.0 if moving else 0.0), true)
		await tree.create_timer(0.4).timeout
		var at: Vector3 = soldier.muzzle()
		check(absf(at.x) < 0.35 and at.z < -0.6, "weapon points forward (moving %s): %s" % [moving, at])
		var gun: Vector3 = soldier._weapon.global_position
		var fore: Vector3 = soldier._weapon.global_transform * Weapon.of(Weapon.Id.RIFLE).fore
		check(hands[0].global_position.distance_to(gun) < 0.13, "right hand on the grip")
		check(hands[1].global_position.distance_to(fore) < 0.13, "left hand on the barrel")
	var before: Vector3 = _bone_at(skeleton, foot)
	await tree.create_timer(0.15).timeout
	check(before.distance_to(_bone_at(skeleton, foot)) > 0.05, "legs run")
	soldier.set_alive(false)
	await tree.create_timer(2.5).timeout
	check(_bone_at(skeleton, head).y < 0.7, "falls down")
	soldier.set_alive(true)
	await tree.create_timer(0.4).timeout
	check(_bone_at(skeleton, head).y > 1.2, "stands up again")
	soldier.free()


func _bone_at(skeleton: Skeleton3D, bone: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


func test_match_ends_at_the_limit() -> void:
	await _start(1)
	_arena.referee.mode.kill_limit = 1
	_arena.referee.hurt(-1, 1, 250, Weapon.Id.PISTOL)
	check(_arena.finished, "match is over")
	check(not _arena.referee.running, "referee stopped")
	check(tree.root.find_children("*", "ResultPanel", true, false).size() == 1, "result is shown")
	Net.start_solo("Me", 2)
	await until(func() -> bool: return tree.current_scene is Arena and tree.current_scene != _arena \
			and tree.current_scene.fighters.size() == 3, "play again works")


func test_bots_fight_and_do_not_get_stuck() -> void:
	Settings.bot_level = BotLevels.HARD
	await _start(5, true)
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	_arena.referee.mode.kill_limit = 1000
	# game seconds each bot was moving or in a fight, out of the time alive
	var moved: Dictionary = {}
	var last: Dictionary = {}
	for id: int in _arena._brains:
		moved[id] = 0.0
		last[id] = _arena.fighters[id].position
	var weapons: Dictionary = {}
	for i: int in 45: # 45 game seconds
		await tree.create_timer(1.0).timeout
		for id: int in moved:
			moved[id] += _arena.fighters[id].position.distance_to(last[id])
			last[id] = _arena.fighters[id].position
			weapons[_arena.referee.records[id].weapons.current()] = true
	var kills: int = 0
	for id: int in _arena._brains:
		kills += _arena.score.kills[id]
		check(moved[id] > 45.0, "bot %d walked only %.0f m" % [id, moved[id]])
	print("     bots: %d eliminations in 45 s, weapons used %s" % [kills, weapons.keys()])
	check(kills >= 5, "bots eliminate each other: %d" % kills)


func test_bots_come_to_look_after_a_shot() -> void:
	await _start(1)
	var brain: BotBrain = _arena._brains[-1]
	_put(-1, Vector3(-16.0, 0.0, 16.0))
	_put(1, Vector3(-16.0, 0.0, 6.0))
	brain._reset() # It thought for a moment before it was switched off.
	brain.level = BotLevels.TABLE[BotLevels.BEGINNER]
	brain.on_shot(_arena.fighters[1])
	equal(brain.mode, BotBrain.Mode.PATROL, "beginners do not listen")
	brain.level = BotLevels.TABLE[BotLevels.EXPERT]
	_fire(1, Vector3(-16.0, 0.0, -10.0))
	equal(brain.mode, BotBrain.Mode.SEARCH, "experts come")
	check(brain._last_seen.distance_to(_arena.fighters[1].position) < 7.0, "to about the right place")


func test_bots_throw_grenades() -> void:
	await _start(1)
	var brain: BotBrain = _arena._brains[-1]
	var weapons: WeaponState = _arena.referee.records[-1].weapons
	var at: Vector3 = Vector3.INF
	for spawn: Transform3D in _arena.map.spawns: # Any two places with a free way between them.
		for place: Vector3 in _arena.map.waypoints:
			var away: float = place.distance_to(spawn.origin)
			if away > 9.0 and away < 13.0 and not _arena.referee.wall_between(spawn.origin + BotBrain.EYE, place + BotBrain.EYE):
				_put(-1, spawn.origin)
				at = place
	check(at.is_finite(), "a free way on the map")
	brain._throw_at(_arena.fighters[-1].position + Vector3(1.0, 0.0, 0.0))
	equal(weapons.grenades, 2, "never at its own feet")
	brain._throw_at(at)
	equal(weapons.grenades, 1, "thrown")
	check(_arena.referee._grenades[0][2].distance_to(at) < BotBrain.THROW_MISS, "lands near the place")


func test_every_bot_level_is_better_than_the_one_before() -> void:
	equal(BotLevels.TITLES.size(), BotLevels.TABLE.size() + 1, "a name for each, and Mixed")
	for i: int in range(1, BotLevels.TABLE.size()):
		var worse: Dictionary = BotLevels.TABLE[i - 1]
		var better: Dictionary = BotLevels.TABLE[i]
		check(better["reaction"] < worse["reaction"] and better["error"] < worse["error"], "faster and straighter")
		check(better["ears"] > worse["ears"] and better["view"] > worse["view"], "notices more")
	var mixed: Array[Dictionary] = []
	for bot: int in 5:
		if not mixed.has(BotLevels.of(BotLevels.MIXED, -bot - 1)):
			mixed.append(BotLevels.of(BotLevels.MIXED, -bot - 1))
	equal(mixed.size(), 5, "five mixed bots have five levels")


## Not left to chance: one bot, one gun in front of it.
func test_bots_pick_up_weapons() -> void:
	await _start(1, true)
	var brain: BotBrain = _arena._brains[-1]
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	var held: int = _arena.referee.records[-1].weapons.current()
	for i: int in _arena.map.bot_pads:
		var item: int = _arena.map.pads[i][0]
		if not Item.is_gun(item) or item == held:
			continue
		var bot: Fighter = _arena.fighters[-1]
		bot.velocity = Vector3.ZERO
		bot.position = _arena.map.pads[i][1] + Vector3.UP * 0.05
		await tree.create_timer(0.4).timeout
		equal(_arena.referee.records[-1].weapons.current(), item, "the bot takes the gun it walks over")
		check(not _arena.referee.pad_available(i), "and it is gone")
		return
	check(false, "there is another gun on the map")


func test_paths_reach_everything() -> void:
	await _start(1)
	var map: ArenaMap = _arena.map
	for spawn: Transform3D in map.spawns:
		for pad: Array in map.pads:
			var path: PackedVector3Array = map.path_between(spawn.origin, pad[1])
			check(not path.is_empty() and path[-1].distance_to(pad[1]) < 0.8,
					"path from %s to %s" % [spawn.origin, pad[1]])


func test_fire_button_and_look_with_one_finger() -> void:
	await _start(1)
	var touch: TouchControls = _arena._hud.touch
	touch.show()
	await tree.process_frame
	var finger: InputEventScreenTouch = InputEventScreenTouch.new()
	finger.index = 3
	finger.position = touch.global_position + touch.layout.items[&"fire"].center(touch.size)
	finger.pressed = true
	tree.root.push_input(finger, true)
	check(touch.firing, "fire button is held")
	var yaw: float = _arena.controller.fighter.yaw
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 3
	drag.position = finger.position + Vector2(-40.0, 0.0)
	drag.relative = Vector2(-40.0, 0.0)
	tree.root.push_input(drag, true)
	check(_arena.controller.fighter.yaw > yaw, "the same finger turns the view")
	await tree.create_timer(0.6).timeout
	check(_arena.controller.weapons.ammo() < 29, "holding fires more than once")
	equal(_arena.referee.records[1].weapons.ammo(), _arena.controller.weapons.ammo(),
			"host counts the same ammo")
	finger = finger.duplicate()
	finger.pressed = false
	tree.root.push_input(finger, true)
	check(not touch.firing, "release stops")
