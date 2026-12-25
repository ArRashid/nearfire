extends MatchCase
## Movement, stances, walls, aiming, recoil and hits.


func test_movement_and_stances() -> void:
	await _start()
	_put(_me, Vector3(-9.0, 0.0, 17.0))
	Input.action_press("move_forward")
	await _wait(0.06)
	check(_speed() > 0.3 and _speed() < 5.0, "speeds up gradually: %.1f" % _speed())
	await _wait(0.3)
	check(absf(_speed() - _me.move_speed) < 0.1, "runs")
	_controller.press(&"sprint")
	await _wait(0.2)
	check(absf(_speed() - _me.move_speed * Fighter.SPRINT_SPEED) < 0.1, "sprints")
	_controller.press(&"crouch")
	check(_me.stance == Fighter.Stance.CROUCH and not _me.sprinting, "crouching ends the sprint")
	_put(_me, Vector3(-9.0, 0.0, 17.0))
	await _wait(0.3)
	check(absf(_speed() - _me.move_speed * 0.5) < 0.1, "crouched is slower")
	equal(snappedf(_me._capsule.height, 0.01), 1.2, "smaller body")
	_controller.press(&"prone")
	equal(_me.stance, Fighter.Stance.PRONE, "lies down")
	_controller.press(&"jump")
	equal(_me.stance, Fighter.Stance.STAND, "jump stands up first")
	Input.action_release("move_forward")
	await _wait(0.25)
	check(_speed() < 0.05, "stops")
	_controller.press(&"jump")
	await _wait(0.2)
	check(_me.position.y > 0.4, "jumps")
	await until(_me.is_on_floor, "lands")
	await _wait(Fighter.LANDING_TIME) # Knees bend, which slows down for a moment.
	_controller.press(&"aim")
	Input.action_press("move_forward")
	await _wait(0.3)
	check(absf(_speed() - _me.move_speed * Fighter.AIM_SPEED) < 0.1, "aiming is slower")


func test_walls_hold_at_every_speed() -> void:
	await _start()
	for yaw: float in [0.0, 0.7, PI / 2.0, 2.5, PI]:
		_put(_me, Vector3(2.0, 0.0, -2.0), yaw)
		_controller.press(&"sprint")
		Input.action_press("move_forward")
		_controller._set_sprint(true)
		await _wait(0.7)
		check(absf(_me.position.x) < 19.5 and absf(_me.position.z) < 19.5, "stays inside")
		check(_me._fits(_me.position, 1.8, 0.25), "not inside an object at %s" % _me.position)


func test_body_parts_and_low_cover() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_put(_bot, Vector3(0.0, 0.0, -4.0))
	await tree.physics_frame
	var shoot: Callable = func(at: Vector3) -> int:
		var before: int = _referee.records[-1].health
		_referee.records[1].weapons.reset()
		_me.aiming = true
		var from: Vector3 = _me.position + _me.eye()
		_referee.fire(1, Weapon.Id.RIFLE, from, from.direction_to(at))
		return before - _referee.records[-1].health
	equal(shoot.call(_bot.position + _bot.head()), 28, "head counts double")
	equal(shoot.call(_bot.position + Vector3.UP * 1.25), 14, "chest")
	equal(shoot.call(_bot.position + Vector3.UP * 0.97), 12, "stomach")
	equal(shoot.call(_bot.position + Vector3(0.33, 1.2, 0.0)), 8, "arm")
	equal(shoot.call(_bot.position + Vector3.UP * 0.3), 7, "legs")
	_bot.set_stance(Fighter.Stance.CROUCH)
	equal(shoot.call(_bot.position + Vector3.UP * 1.75), 0, "over a crouched head")
	equal(shoot.call(_bot.position + Vector3.UP * 0.75), 14, "crouched chest")
	equal(shoot.call(_bot.position + Vector3.UP * 0.3), 7, "crouched legs")
	_bot.set_stance(Fighter.Stance.PRONE)
	var line: PackedVector3Array = _bot.body_line(_bot.position)
	equal(HitZone.of_body(_bot, _bot.position, line[0].lerp(line[1], 0.2), 0.0), HitZone.LEGS, "lying legs")
	equal(HitZone.of_body(_bot, _bot.position, line[0].lerp(line[1], 0.9), 0.0), HitZone.CHEST, "lying chest")
	equal(shoot.call(_bot.position + Vector3.UP * 0.95), 0, "over somebody lying")
	check(shoot.call(_bot.position + Vector3.UP * 0.25) > 0, "but not out of reach")
	var rifle: Weapon = Weapon.of(Weapon.Id.RIFLE)
	check(rifle.damage_at(rifle.near) == rifle.damage and rifle.damage_at(100.0) < 10.5, "less damage far away")


func test_spread_and_recoil() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	await _wait(0.2)
	var weapons: WeaponState = _controller.weapons
	var hip: float = weapons.spread(_controller._now, _me)
	_controller.press(&"aim")
	check(weapons.spread(_controller._now, _me) < hip * 0.5, "aiming is steadier")
	_controller.press(&"aim")
	_controller.press(&"crouch")
	check(weapons.spread(_controller._now, _me) < hip, "crouching is steadier")
	var pitch: float = _me.pitch
	for i: int in 3:
		_controller._try_fire()
		var ready_at: float = _controller._now + 0.18 # In time of the game: a busy computer lags behind the clock.
		await until(func() -> bool: return _controller._now >= ready_at, "the next shot is ready")
	check(_me.pitch > pitch, "recoil lifts the view")
	check(weapons.spread(_controller._now, _me) > hip * 0.8, "rapid fire spreads")
	equal(weapons.ammo(), 27, "three shots")
	equal(_referee.records[1].weapons.ammo(), 27, "host counted the same three shots")
	# Semi-automatic: one shot per press, however long it is held.
	_controller.press(&"swap")
	equal(weapons.current(), Weapon.Id.PISTOL, "pistol")
	await _wait(0.4)
	_arena._hud.touch.firing = true
	await _wait(0.7)
	equal(weapons.ammo(), 11, "one shot")
	_arena._hud.touch.firing = false
	_controller.press(&"fire") # Pressed and released between two physics steps.
	await _wait(0.1)
	equal(weapons.ammo(), 10, "a very short tap still fires")


func test_ammo_and_reload() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	var mine: WeaponState = _controller.weapons
	var theirs: WeaponState = _referee.records[1].weapons
	for state: WeaponState in [mine, theirs]:
		state.magazines[0] = 1
		state.reserve[Weapon.Id.RIFLE] = 10
	_controller.press(&"fire")
	await _wait(0.1)
	check(mine.reloading, "reloads by itself when empty")
	await _wait(1.8)
	equal(mine.ammo(), 10, "only what was left")
	equal(theirs.pack().slice(0, 4), mine.pack().slice(0, 4), "host agrees")
	Settings.auto_reload = false
	mine.magazines[0] = 0
	var clicks: Array[int] = [0]
	_controller.dry_fired.connect(func() -> void: clicks[0] += 1)
	_controller.press(&"fire")
	await _wait(0.1)
	check(clicks[0] == 1 and not mine.reloading, "empty click without auto reload")


func test_scope_and_view() -> void:
	await _start()
	_put(_me, Vector3(-9.0, 0.0, 14.0))
	_controller.camera.set_third_person(true)
	await _wait(0.6)
	var eye: Vector3 = _controller.camera._camera.global_position
	check(eye.distance_to(_me.position + _me.eye()) > 2.0, "third person stays behind the soldier: %s" % eye)
	_controller.press(&"scope")
	check(_controller.camera.is_inside_head() and _me.aiming, "scope looks from the eyes")
	await _wait(0.5)
	check(absf(_controller.camera.magnification - 1.5) < 0.05, "zooms in")
	check(_controller.camera._arms.visible, "over the iron sights")
	var yaw: float = _me.yaw
	_controller._turn(Vector2(0.1, 0.0) * _controller._look_speed())
	check(absf(angle_difference(yaw, _me.yaw)) < 0.07, "turns slower while zoomed")
	_controller.press(&"reload")
	_controller.press(&"scope")
	equal(_controller.camera.zoom, PlayerCamera.Zoom.NONE, "off again")


func test_lens_and_breath() -> void:
	await _start()
	_put(_me, Vector3(-9.0, 0.0, 14.0))
	var camera: PlayerCamera = _controller.camera
	_controller.weapons.take(Weapon.Id.MARKSMAN)
	_controller.press(&"breath")
	check(not _controller.holding_breath, "only behind a scope")
	_controller.press(&"scope")
	check(not camera.is_through_scope(), "first the gun comes up")
	await _wait(0.5)
	check(camera.is_through_scope() and not camera._arms.visible, "then the lens")
	check(absf(camera.magnification - 4.0) < 0.1, "4x")
	check(_arena._hud.touch.buttons[&"breath"].visible, "breath button appears")
	await _wait(1.0)
	var shaky: float = camera.restless
	check(shaky > 0.8, "wanders: %.2f" % shaky)
	_controller.press(&"breath")
	await _wait(0.8)
	check(camera.restless < 0.15, "steady: %.2f" % camera.restless)
	_controller.breath = 0.01
	await _wait(0.2)
	check(not _controller.holding_breath, "cannot last forever")
	_controller.press(&"breath")
	check(not _controller.holding_breath, "needs a rest first")
	# The shot goes to the middle of the lens, wherever it wandered.
	var ray: PackedVector3Array = camera.aim_ray()
	check((ray[1] - ray[0]).normalized().dot(-camera._camera.global_basis.z) > 0.99999, "aims along the lens")
	_controller.press(&"scope")
	await _wait(0.1)
	check(camera._arms.visible or camera._third_person, "gun is back")


## Pixels between the middle of the screen and a point, without the magnification.
func _off_aim(point: Vector3) -> float:
	var camera: PlayerCamera = _controller.camera
	var view: Vector2 = tree.root.get_visible_rect().size
	return camera._camera.unproject_position(point).distance_to(view / 2.0) / camera.magnification


func test_raising_the_sights_keeps_the_target() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_controller.camera.set_third_person(true)
	await _wait(0.6)
	_controller._find_aim_point()
	var point: Vector3 = _controller._aim_point
	var before: float = _me.yaw
	for id: StringName in [&"scope", &"scope", &"aim", &"aim"]:
		_controller.press(id)
		await _wait(0.6)
		check(_off_aim(point) < 3.0, "%s moves the aim by %.1f px" % [id, _off_aim(point)])
		if _controller.camera.zoom == PlayerCamera.Zoom.SCOPE:
			check(absf(angle_difference(before, _me.yaw)) > 0.005, "by turning the player")
	_controller.camera.set_third_person(false)
	await _wait(0.6)
	check(_off_aim(point) < 3.0, "nor does changing the view")
	_controller.press(&"aim")
	equal(_controller.camera.zoom, PlayerCamera.Zoom.SCOPE, "from the eyes, both buttons raise the sights")


func test_nothing_lowers_the_sights_by_surprise() -> void:
	await _start()
	_put(_me, Vector3(-9.0, 0.0, 14.0))
	var camera: PlayerCamera = _controller.camera
	_controller.press(&"scope")
	_controller.press(&"sprint_push")
	equal(camera.zoom, PlayerCamera.Zoom.SCOPE, "pushing the stick far")
	_referee.hurt(1, -1, 10, Weapon.Id.RIFLE)
	_controller.press(&"jump")
	await _wait(0.2)
	equal(camera.zoom, PlayerCamera.Zoom.SCOPE, "being hit, jumping")
	_controller._try_fire()
	_controller.reload()
	equal(camera.zoom, PlayerCamera.Zoom.NONE, "down for the new magazine")
	await _wait(Weapon.of(Weapon.Id.RIFLE).reload + 0.2)
	equal(camera.zoom, PlayerCamera.Zoom.SCOPE, "and up again by itself")
	_controller._try_fire()
	_controller.reload()
	_controller.press(&"scope")
	await _wait(Weapon.of(Weapon.Id.RIFLE).reload + 0.2)
	equal(camera.zoom, PlayerCamera.Zoom.NONE, "unless the player changed their mind")
	# A free place for a gun: walking over one must not change weapons behind the sights.
	_controller.press(&"scope")
	_put(_me, _arena.map.pads[0][1])
	await _wait(0.4)
	equal(_controller.weapons.current(), Weapon.Id.RIFLE, "no other gun while aiming")
	equal(camera.zoom, PlayerCamera.Zoom.SCOPE, "still aiming")
	_controller.press(&"scope")
	await until(func() -> bool: return _controller.weapons.current() != Weapon.Id.RIFLE, "taken afterwards")
	Settings.hold_to_aim = true
	_controller.press(&"scope")
	equal(camera.zoom, PlayerCamera.Zoom.SCOPE, "held")
	_arena._hud.touch.released.emit(&"scope")
	equal(camera.zoom, PlayerCamera.Zoom.NONE, "let go")
	Settings.hold_to_aim = false


func test_names_and_sharpness_behind_the_lens() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_put(_bot, Vector3(0.0, 0.0, -5.0))
	await _wait(0.1)
	check(_bot._tag.visible, "names show nearby")
	_controller.weapons.take(Weapon.Id.MARKSMAN)
	var scale: float = tree.root.scaling_3d_scale
	_controller.press(&"scope")
	await _wait(0.4)
	check(not _bot._tag.visible, "but not in the lens")
	equal(tree.root.scaling_3d_scale, FrameGuard.LENS_SCALE, "every pixel counts")
	check(_controller.camera._mask.visible, "nothing is drawn around the lens")
	_controller.swap()
	await _wait(0.1)
	equal(_controller.camera.zoom, PlayerCamera.Zoom.NONE, "another weapon starts without the scope")
	equal(tree.root.scaling_3d_scale, scale, "and the old sharpness")


## Whoever moved both buttons in an older version keeps both.
func test_both_aim_buttons_of_an_old_layout() -> void:
	await _start()
	_put(_me, Vector3(-9.0, 0.0, 14.0))
	var store: ControlStore = ControlStore.shared()
	var before: Dictionary = store.slot_data()
	equal(store.import_text('{"format":"nearfire-controls","version":1,"landscape":{'
			+ '"aim":{"on":true,"anchor":[1,0.5],"offset":[-215,-100],"size":92},'
			+ '"scope":{"on":true,"anchor":[1,0.5],"offset":[-90,-120],"size":84}}}'), "", "old layout")
	var touch: TouchControls = _arena._hud.touch
	var shoulder: TouchButton = touch.buttons[&"aim"]
	var sights: TouchButton = touch.buttons[&"scope"]
	_controller.camera.set_third_person(true)
	await _wait(0.1)
	check(shoulder.visible and sights.visible, "both are there")
	check(shoulder._badge == "Shoulder" and sights._badge == "Aim", "and say what they do")
	for id: StringName in [&"aim", &"scope"]:
		var finger: InputEventScreenTouch = InputEventScreenTouch.new()
		finger.position = touch.global_position + touch.layout.items[id].center(touch.size)
		finger.pressed = true
		touch._on_touch(finger)
		equal(_controller.camera.zoom, PlayerCamera.Zoom.AIM if id == &"aim" else PlayerCamera.Zoom.SCOPE,
				"%s works, also straight from the other one" % id)
	_controller.press(&"scope")
	_controller.camera.set_third_person(false)
	await _wait(0.1)
	check(not shoulder.visible and sights.visible, "one is enough from the eyes")
	touch.layout.items[&"scope"].enabled = false
	await _wait(0.1)
	check(shoulder.visible, "unless it is the only one")
	store.set_slot_data(before)


## The shoulder sees past an edge that the eyes do not.
func test_peeking_past_a_cover_keeps_the_target() -> void:
	await _start()
	var floor_at: float = 50.0
	_block(Vector3(0.0, floor_at - 0.5, 0.0), Vector3(200.0, 1.0, 200.0))
	_controller.camera.set_third_person(true)
	for ahead: float in [0.8, 1.5, 3.0]:
		var cover: StaticBody3D = _block(Vector3(-1.05, floor_at + 1.5, -ahead - 0.25), Vector3(2.3, 3.0, 0.5))
		_put(_me, Vector3(0.0, floor_at + 0.02, 0.0))
		_put(_bot, Vector3(0.55, floor_at + 0.02, -40.0))
		await _wait(0.8)
		check(_controller._on_enemy, "the shoulder sees the enemy past %.1f m" % ahead)
		var yaw: float = _me.yaw
		_controller.press(&"scope")
		await _wait(0.7)
		check(absf(angle_difference(yaw, _me.yaw)) < deg_to_rad(1.5), "no jerk at %.1f m: %.1f degrees" % [
				ahead, rad_to_deg(angle_difference(yaw, _me.yaw))])
		_controller.press(&"scope")
		await _wait(0.9)
		check(_controller._on_enemy, "still on the enemy afterwards at %.1f m" % ahead)
		cover.free()


func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	_arena.add_child(body)
	return body


func test_getting_into_a_jeep_does_not_turn_it() -> void:
	await _start()
	Settings.third_person = false
	_controller.camera.set_third_person(false)
	var jeep: Vehicle = _arena.vehicles[0]
	_put(_me, jeep.position + Vector3(-1.7, 0.1, 0.0), -PI / 2.0)
	await _wait(0.6)
	Net.send_action([Messages.Action.VEHICLE, 0])
	await until(func() -> bool: return _me.driving, "drives")
	var yaw: float = _me.yaw
	await _wait(0.8)
	check(absf(angle_difference(yaw, _me.yaw)) < 0.005, "nobody steered")
	Net.send_action([Messages.Action.VEHICLE, -1])
	await until(func() -> bool: return not _me.driving, "gets out")
	yaw = _me.yaw
	await _wait(0.8)
	check(absf(angle_difference(yaw, _me.yaw)) < 0.005, "nor turned on getting out")
	Settings.third_person = true


## The host reads the spread from the pose, and the pose can overtake the shot.
func test_last_round_is_still_an_aimed_one() -> void:
	await _start()
	_put(_me, Vector3(-9.0, 0.0, 14.0))
	_controller.press(&"scope")
	_controller.weapons.magazines[0] = 1
	_controller._try_fire()
	equal(_controller.camera.zoom, PlayerCamera.Zoom.NONE, "the reload lowers the sights")
	check(_me.aiming, "the pose stays")
	await _wait(0.2)
	check(_me.aiming, "for a moment")
	await _wait(0.25)
	check(not _me.aiming, "and not longer")


func test_late_answers_do_not_undo_a_swap() -> void:
	await _start()
	var weapons: WeaponState = _controller.weapons
	weapons.take(Weapon.Id.MARKSMAN)
	weapons.use_slot(0, _controller._now)
	# As on a slow connection: asked twice before the first answer.
	weapons.use_slot(1, _controller._now)
	weapons.use_slot(WeaponState.PISTOL_SLOT, _controller._now)
	_controller._swaps_asked = 2
	_controller._swap_asked_at = _controller._now
	_controller.press(&"scope")
	check(not _controller.confirm_weapon(Weapon.Id.MARKSMAN), "the first answer is out of date")
	equal(weapons.current(), Weapon.Id.PISTOL, "still the last choice")
	equal(_controller.camera.zoom, PlayerCamera.Zoom.SCOPE, "still aiming")
	check(_controller.confirm_weapon(Weapon.Id.PISTOL), "the second one counts")
	equal(weapons.current(), Weapon.Id.PISTOL, "and agrees")
	_controller._swaps_asked = 1
	_controller.confirm_weapon(Weapon.Id.RIFLE)
	equal(weapons.current(), Weapon.Id.RIFLE, "a refusal by the host wins")


func test_impossible_moves_are_refused() -> void:
	await _start()
	_referee._moves.clear()
	_referee._moves[1] = [Vector3.ZERO, _referee._now, 0]
	var state: Callable = func(x: float) -> PackedFloat32Array:
		return PackedFloat32Array([x, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0])
	check(_referee.accepts_state(1, state.call(0.2)), "a step")
	check(not _referee.accepts_state(1, state.call(15.0)), "a jump across the map")
	_referee._now += 1.0
	check(_referee.accepts_state(1, state.call(9.0)), "a second of lost messages")


func test_effects_reuse_nodes() -> void:
	await _start()
	var before: int = _bot.find_children("*", "", true, false).size()
	var victims: Array[Fighter] = [_bot]
	for i: int in 200:
		_arena.effects.shot(Vector3.UP, PackedVector3Array([Vector3(3, 1, 3)]), 0, _me)
		_arena.effects.bullets(Vector3(0.0, 1.2, 4.0), PackedVector3Array([_bot.position + Vector3.UP]), 0, _me,
				victims, PackedInt32Array([i % 5]))
	check(_arena.effects.get_child_count() <= Effects.MAX_NODES, "limited")
	check(_bot.find_children("*", "", true, false).size() <= before + Effects.MAX_WOUNDS, "few wounds")
	_arena.effects.heal_body(_bot)
	check(_bot.find_children("*", "Decal", true, false).all(func(wound: Node) -> bool:
		return not (wound as Decal).visible), "none in the next life")


## What is shown is what the host decided.
func test_hits_are_told_and_shown() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_put(_bot, Vector3(0.0, 0.0, -2.0))
	await _wait(0.2)
	var told: Array[Array] = []
	Net.event_received.connect(func(event: Array) -> void: told.append(event))
	var origin: Vector3 = _me.position + _me.eye()
	var weapon: Weapon = Weapon.of(Weapon.Id.RIFLE)
	var spread: float = weapon.spread
	weapon.spread = 0.0
	# At the edge: the rules count it, so blood has to be on the body and not beside it.
	_referee.fire(1, Weapon.Id.RIFLE, origin, origin.direction_to(_bot.position + Vector3(0.38, 1.2, 0.0)))
	equal(told[0][0], Messages.Event.SHOT, "the shot is told first")
	equal(told[0][4], PackedInt32Array([_bot.id, HitZone.ARMS]), "who was hit, and where")
	equal(told[1][0], Messages.Event.HEALTH, "then the health")
	var marks: HitMarks = _arena.hud().combat._marks
	var number: HitMarks.Number = marks._numbers.get(_bot.id)
	check(number != null and number.damage == 100 - _bot.health, "the damage is shown")
	await _wait(0.3)
	origin = _me.position + _me.eye()
	_referee.fire(1, Weapon.Id.RIFLE, origin, origin.direction_to(_bot.position + Vector3.UP * 1.2))
	equal(number.damage, 100 - _bot.health, "a burst is added up")
	var away: Vector3 = number.at - _bot.position
	check(Vector2(away.x, away.z).length() < 0.35 and away.y > 0.9 and away.y < 1.6, "on the body: %s" % away)
	# Protected: seen and told, but no harm.
	told.clear()
	_referee.records[_bot.id].protected_until = INF
	await _wait(0.3)
	var health: int = _bot.health
	_referee.fire(1, Weapon.Id.RIFLE, origin, origin.direction_to(_bot.position + Vector3.UP * 1.2))
	equal(told[0][4], PackedInt32Array([_bot.id, -1]), "a hit without harm")
	check(told.size() == 1 and _bot.health == health, "no news about the health")
	equal(marks._numbers[_bot.id].text, "Protected", "and the shooter is told why")
	weapon.spread = spread


func test_own_shot_waits_for_the_host() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_put(_bot, Vector3(0.0, 0.0, -2.0))
	await _wait(0.2)
	# As on a client whose shot the host refuses: a flash, but no blood.
	_controller.fired.emit(Weapon.Id.RIFLE, PackedVector3Array([_bot.position + Vector3.UP]))
	check(_bot.find_children("*", "Decal", true, false).is_empty(), "no wound")
	check(_arena.hud().combat._marks._numbers.is_empty(), "no number")


func test_harm_points_to_its_source() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_put(_bot, Vector3(9.0, 0.0, 5.0))
	var marks: HitMarks = _arena.hud().combat._marks
	_referee.hurt(1, _bot.id, 10, Weapon.Id.RIFLE)
	equal(marks._hurts.size(), 1, "one mark")
	check(marks._hurts[0].from.distance_to(_bot.position) < 0.5, "to the shooter")
	_referee._blast(_bot.id, Vector3(0.0, 0.0, 1.5))
	equal(marks._hurts.size(), 2, "another one")
	check(marks._hurts[1].from.is_equal_approx(Vector3(0.0, 0.0, 1.5)), "to the explosion, not to who threw it")
	_referee.hurt(1, 0, 5, 0)
	equal(marks._hurts.size(), 2, "a storm has no direction")


func test_ammo_agrees_in_the_next_life() -> void:
	await _start()
	_referee.mode.respawn_time = 0.3
	for i: int in 5:
		_controller._try_fire()
		await _wait(0.2)
	equal(_controller.weapons.shots, 5, "shots are counted")
	_referee.hurt(1, _bot.id, 1000, Weapon.Id.RIFLE)
	await until(func() -> bool: return _me.alive, "next life")
	var host: WeaponState = _referee.records[1].weapons
	_referee._send_bag(1)
	equal(_controller.weapons.ammo(), 30, "a full magazine")
	equal(_controller.weapons.pack(), host.pack(), "both agree on everything")
	await _wait(0.1)
	_controller._try_fire()
	_referee._send_bag(1)
	equal(_controller.weapons.ammo(), host.ammo(), "also after the next shot")
	equal(host.ammo(), 29, "which counts")


func test_held_up_shots_are_accepted() -> void:
	var weapons: WeaponState = WeaponState.new()
	var together: int = 0
	for i: int in 10:
		together += int(weapons.try_fire(5.0, 0.1, Referee.LATE_SHOTS))
	equal(together, 3, "three at once")
	# Asking all the time gives the head start once, and then the normal rate.
	weapons = WeaponState.new()
	weapons.magazines[0] = 1000
	var shots: int = 0
	for i: int in 1000: # 10 s
		shots += int(weapons.try_fire(i * 0.01, 0.1, Referee.LATE_SHOTS))
	check(shots >= 60 and shots <= 63, "the average rate is kept: %d" % shots)
	for gun: int in [Weapon.Id.SCATTER, Weapon.Id.MARKSMAN]:
		weapons = WeaponState.new()
		weapons.take(gun)
		check(weapons.try_fire(5.0, 0.1, Referee.LATE_SHOTS) and not weapons.try_fire(5.0, 0.1, Referee.LATE_SHOTS),
				"no double shot with a slow weapon")
	weapons.use_slot(WeaponState.PISTOL_SLOT, 9.0)
	check(not weapons.try_fire(9.05, 0.1, Referee.LATE_SHOTS), "nor before the weapon is up")
	await tree.process_frame


func test_requests_are_limited_and_checked() -> void:
	await _start()
	var told: Array[int] = [0]
	Net.event_received.connect(func(_event: Array) -> void: told[0] += 1)
	for i: int in 2000:
		_referee._on_action(1, [Messages.Action.USE_SLOT, i % 3])
	check(told[0] <= Referee.ACTION_BURST, "a flood is cut off: %d" % told[0])
	await _wait(0.3)
	check(_referee._can_afford(1), "and forgiven")
	_referee._on_action(1, [Messages.Action.USE_SLOT, 0])
	await _wait(0.5)
	var origin: Vector3 = _me.position + _me.eye()
	for wrong: Vector3 in [Vector3.ZERO, Vector3.FORWARD * 1e30, Vector3.FORWARD * 2.0, Vector3.FORWARD * 0.8]:
		check(not _referee.fire(1, Weapon.Id.RIFLE, origin, wrong), "no shot along %s" % wrong)
		check(not _referee.throw_grenade(1, wrong), "no throw along %s" % wrong)
	check(_referee.fire(1, Weapon.Id.RIFLE, origin, Vector3.FORWARD), "a real one works")


func test_aiming_counts_a_moment_longer() -> void:
	await _start()
	var weapons: WeaponState = _controller.weapons
	_me.aiming = false
	check(weapons.spread(9.0, _me, true) < weapons.spread(9.0, _me) * 0.5, "steady as when aiming")
	# A player on another device.
	var guest: Referee.Record = _referee._new_record(7)
	_referee.records[7] = guest
	_arena.fighters[7] = _bot
	_bot.aiming = true
	await _wait(0.05)
	_bot.aiming = false
	await _wait(0.15)
	check(_referee._now < guest.aimed_until, "just lowered")
	await _wait(0.25)
	check(_referee._now >= guest.aimed_until, "but not for long")
	_referee.records.erase(7)
	_arena.fighters.erase(7)


func test_end_lowers_the_scope() -> void:
	await _start()
	_controller.weapons.take(Weapon.Id.MARKSMAN)
	_controller._set_zoom(PlayerCamera.Zoom.SCOPE)
	await _wait(0.5)
	check(_controller.camera.is_through_scope(), "through the scope")
	_referee._end()
	await _wait(0.1)
	check(not _controller.camera.is_through_scope(), "the result is not behind it")


func test_camera_survives_the_one_it_watches() -> void:
	await _start()
	_me.die()
	_controller.watch(_bot)
	_arena.finished = true
	_arena._on_player_left(_bot.id)
	await _wait(0.1)
	check(is_instance_valid(_controller.camera) and _controller.camera.is_inside_tree(), "camera is still there")
	equal(_controller.viewed, _me, "back with its owner")


func test_empty_cases_reach_the_ground() -> void:
	await _start()
	var effects: Effects = _arena.effects
	for i: int in Effects.MAX_CASES * 2:
		effects._eject(_me.model.ejector(), false)
	await _wait(1.0) # Longer than the fall.
	equal(effects._cases.filter(func(node: MeshInstance3D) -> bool: return node.visible).size(),
			Effects.MAX_CASES, "none disappears early")


func test_blood_lies_under_the_body() -> void:
	await _start()
	_put(_bot, Vector3(0.0, 0.0, -2.0))
	await _wait(0.1)
	_referee.mode.respawn_time = 9.0
	_referee.hurt(_bot.id, 1, 1000, Weapon.Id.RIFLE)
	await _wait(Effects.FALL_TIME + 0.2)
	var effects: Effects = _arena.effects
	var pool: Vector3 = effects._pool(_bot.get_instance_id())
	var body: Vector3 = effects._bodies[_bot.get_instance_id()].bones["Spine1"].global_position
	check(Vector2(pool.x - body.x, pool.z - body.z).length() < 0.3, "pool %s, body %s" % [pool, body])
	check(Vector2(pool.x - _bot.position.x, pool.z - _bot.position.z).length() > 0.5, "not at the feet")
