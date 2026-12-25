extends MatchCase
## Bag, pickups, healing, grenades, barrels, doors and vehicles.


func test_bag() -> void:
	await _start()
	Settings.auto_pickup = false
	_put(_me, Vector3(0.0, 0.0, 5.0))
	await _wait(0.1)
	var theirs: WeaponState = _referee.records[1].weapons
	var mine: WeaponState = _controller.weapons
	theirs.give(Item.SCOPE_4X)
	theirs.give(Item.SCOPE_2X)
	theirs.give(Item.LONG_MAGAZINE)
	_referee._send_bag(1)
	equal(mine.scope_zoom(), 4.0, "first scope goes on the weapon")
	equal(mine.bag, [Item.SCOPE_2X] as Array[int], "second one into the bag")
	equal(mine.magazine_size(), 45, "long magazine")
	var bare: int = _me.model._weapon.get_child_count()
	_referee._show_weapon(1)
	equal(_me.model._weapon.get_child_count(), bare + 1, "everybody sees the scope on the gun")
	_controller.press(&"bag")
	var panel: BagPanel = _arena._hud._bag
	check(panel.visible and not _arena._hud.touch.visible, "bag opens instead of the controls")
	var find: Callable = func(kind: BagSlot.Kind, index: int, part: int = -1) -> BagSlot:
		return panel._slots.filter(func(slot: BagSlot) -> bool:
			return slot.kind == kind and slot.index == index and slot.part == part)[0]
	panel._on_moved(find.call(BagSlot.Kind.BAG, 0), find.call(BagSlot.Kind.PART, 0, Item.Part.SCOPE))
	equal(mine.scope_zoom(), 2.5, "dragging changes the scope")
	equal(mine.bag, [Item.SCOPE_4X] as Array[int], "old one goes back")
	panel._on_tapped(find.call(BagSlot.Kind.PART, 0, Item.Part.MAGAZINE))
	panel._on_tapped(find.call(BagSlot.Kind.BAG, 3))
	equal(mine.magazine_size(), 30, "tapping twice takes a part off")
	equal(BagPanel.move_for(find.call(BagSlot.Kind.GUN, 2), find.call(BagSlot.Kind.GROUND, 0)), [],
			"the pistol cannot be dropped")
	panel._on_moved(find.call(BagSlot.Kind.GUN, 0), find.call(BagSlot.Kind.GROUND, 0))
	equal(mine.current(), Weapon.Id.PISTOL, "dropped the rifle, holds the pistol")
	equal(_arena.loot.size(), 1, "it lies on the ground")
	_arena._hud.toggle_bag()
	Settings.auto_pickup = true
	await _wait(0.4)
	equal(_arena.loot.size(), 1, "what was dropped is not picked up again at once")
	check(_controller.prompt.begins_with("Take Rifle"), "but it is offered: %s" % _controller.prompt)
	_controller.press(&"interact")
	equal(mine.current(), Weapon.Id.RIFLE, "taken back")
	equal(mine.scope_zoom(), 2.5, "with its scope")
	equal(_arena.loot.size(), 0, "ground is empty")


func test_sniper_scopes() -> void:
	await _start()
	var weapons: WeaponState = _controller.weapons
	check(not weapons.has_optic(), "a rifle has iron sights")
	weapons.take(Weapon.Id.MARKSMAN)
	check(weapons.has_optic(), "a sniper has a scope")
	equal(weapons.scope_zoom(), 4.0, "of its own")
	weapons.slots[0] = WeaponState.EMPTY
	weapons.give(Item.SCOPE_2X)
	equal(weapons.scope_zoom(), 4.0, "a weaker one is not put on")
	equal(weapons.bag, [Item.SCOPE_2X] as Array[int], "but kept")
	weapons.give(Item.SCOPE_4X)
	equal(weapons.scope_zoom(), 8.0, "a 4x scope doubles it")


func test_pickup_button_and_swap() -> void:
	await _start()
	Settings.auto_pickup = false
	_put(_me, _arena.map.pads[0][1])
	await _wait(0.3)
	equal(_controller.weapons.current(), Weapon.Id.RIFLE, "nothing without asking")
	equal(_controller.prompt, "Take Sniper", "offered")
	check(_arena._hud.touch.buttons[&"interact"].visible, "button appears")
	_controller.press(&"interact")
	equal(_controller.weapons.slots, [0, 3, 1] as Array[int], "second slot")
	equal(_referee.records[1].weapons.slots, [0, 3, 1] as Array[int], "host too")
	_put(_me, _arena.map.pads[1][1])
	await _wait(0.2)
	equal(_controller.prompt, "Swap for Shotgun", "full hands")
	_controller.press(&"interact")
	equal(_controller.weapons.slots, [0, 2, 1] as Array[int], "exchanged")
	equal(_arena.loot.values()[0].item, Weapon.Id.MARKSMAN, "old one is on the ground")


func test_healing() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_controller.press(&"heal")
	check(not _me.healing, "not needed")
	_referee.hurt(1, -1, 80, Weapon.Id.RIFLE)
	_controller.press(&"heal")
	check(_me.healing, "starts")
	_controller.press(&"fire")
	await _wait(0.1)
	check(not _me.healing, "firing stops it")
	equal(_controller.weapons.medkits, 1, "nothing used")
	_controller.press(&"heal")
	await _wait(Referee.HEAL_TIME + 0.2)
	equal(_me.health, 70, "healed")
	equal(_controller.weapons.medkits, 0, "used up")


func test_grenades_and_barrels() -> void:
	await _start()
	_put(_me, Vector3(0.0, 0.0, 6.0))
	await _wait(0.1)
	_controller.press(&"grenade")
	equal(_referee.records[1].weapons.grenades, 1, "host counts it")
	check(not _referee.throw_grenade(1, Vector3.FORWARD), "not two at once")
	var at: Vector3 = _referee._grenades[0][2]
	check(at.y < 0.3 and at.z < 0.0, "lands ahead on the floor: %s" % at)
	_put(_bot, at + Vector3(1.0, 0.0, 0.0))
	await _wait(Referee.FUSE + 0.2)
	check(_bot.health < 40, "blast hurts: %d, blast %s, bot %s, wall %s" % [_bot.health, at, _bot.position,
			_referee._wall_hit(at + Vector3.UP * 0.2, _bot.position + _bot.chest())])
	equal(_me.health, 100, "not far away")
	_referee._respawn(-1)
	_referee.records[-1].protected_until = 0.0
	var barrel: StaticBody3D = _arena.map.barrels[0]
	_put(_bot, barrel.position + Vector3(1.6, 0.0, 0.0))
	_put(_me, barrel.position + Vector3(0.0, 0.0, -5.0), PI)
	await tree.physics_frame
	for i: int in 3:
		var from: Vector3 = _me.position + _me.eye()
		_referee.records[1].weapons.reset()
		_referee.fire(1, Weapon.Id.RIFLE, from, from.direction_to(barrel.position + Vector3.UP * 0.6))
	await _wait(0.1)
	check(not barrel.visible, "barrel is gone")
	check(_bot.health < 100, "and hurt whoever stood there")


func test_door() -> void:
	await _start()
	var door: Door = _arena.map.doors[0]
	var out: Vector3 = Vector3(18.5, 0.0, 12.3)
	_put(_me, out, PI)
	Input.action_press("move_forward")
	await _wait(0.8)
	check(_me.position.z < 14.0, "closed door stops: %s" % _me.position)
	equal(_controller.prompt, "Open door", "offered")
	_controller.press(&"interact")
	check(door.is_open, "opens")
	await _wait(0.8)
	check(_me.position.z > 14.5, "way is free: %s" % _me.position)
	Input.action_release("move_forward")
	_put(_me, door.position)
	_referee.use_door(1, 0)
	check(door.is_open, "does not close on somebody")


func test_vehicle() -> void:
	await _start()
	var craft: Vehicle = _arena.vehicles[0]
	_put(_me, craft.position + Vector3(-2.0, 0.0, 0.0))
	await _wait(0.2)
	equal(_controller.prompt, "Drive", "offered")
	_controller.press(&"interact")
	check(_me.driving and craft.driver == _me, "drives")
	await _wait(0.1)
	check(not _arena._hud.touch.buttons[&"fire"].visible, "no fire button while driving")
	_put(_me, Vector3(17.0, 0.0, -14.0), PI)
	_put(_bot, Vector3(17.0, 0.0, -4.0))
	Input.action_press("move_forward")
	await _wait(1.9)
	Input.action_release("move_forward")
	check(_me.position.z > -8.0, "moves: %s" % _me.position)
	check(craft.position.distance_to(_me.position) < 0.5, "craft and driver stay together")
	check(_bot.health < 100, "ramming hurts")
	await _wait(1.0)
	_controller.press(&"interact")
	check(not _me.driving and craft.driver == null, "gets out")
	await _wait(0.2)
	check(_me._fits(_me.position, 1.8, 0.3), "beside it, not inside")
