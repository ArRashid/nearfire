class_name Arena
extends Node3D
## Runs one match on this device: spawns the roster and shows what the host decides.

const LOBBY_DELAY: float = 8.0
## Seconds before the end at which everybody is told.
const LAST_CALL: float = 60.0
## Seconds without news from the host until this player stands still. The host would refuse
## the steps anyway.
const SILENCE: float = 3.0
## Difference to the clock of the host that is corrected, and how old its news may be, in ticks.
const CLOCK_ERROR: float = 0.4
const CLOCK_AGE: int = 15

var fighters: Dictionary[int, Fighter] = {}
var mode: GameMode = GameModes.create(Net.mode_id, Net.minutes)
var map: ArenaMap = GameMaps.create(Net.map_id)
var effects: Effects = Effects.new()
var score: ScoreBoard = ScoreBoard.new()
## Host only, null elsewhere.
var referee: Referee
var controller: LocalController
var vehicles: Array[Vehicle] = []
var loot: Dictionary[int, LootItem] = {}
var last_tick: int = -1
var time_left: float = 0.0
var finished: bool = false
var sounds: OwnSounds
## Seconds a player looks at their own end before watching others.
const MOURNING: float = 2.5

var _pads: Array[PickupPad] = []
var _brains: Dictionary[int, BotBrain] = {}
var _paused: bool = false
## Seconds since the last news from the host.
var silent_for: float = 0.0
## Where each fighter was hit last.
var _last_zone: Dictionary[int, int] = {}
## The same as a place on the body, from a shot until the news about their health.
var _last_spot: Dictionary[Fighter, Vector3] = {}
## Of the last explosion, until somebody shoots.
var _blast_at: Vector3 = Vector3.INF

@onready var _hud: MatchHud = $Hud


func _ready() -> void:
	add_child(map)
	add_child(effects)
	for entry: Array in map.pads:
		var pad: PickupPad = PickupPad.new()
		pad.setup(entry[0])
		pad.position = entry[1]
		add_child(pad)
		_pads.append(pad)
		if not mode.has_pad(entry[0]):
			pad.set_available(false)
			pad.hide() # Also the ring: nothing ever comes back here.
	for spot: Vector3 in map.vehicles:
		var vehicle: Vehicle = Vehicle.new()
		vehicle.position = spot
		add_child(vehicle)
		map.set_blocked(vehicle.position, Vehicle.CLEARANCE, true)
		vehicles.append(vehicle)
	Net.match_started.connect(_on_match_started)
	Net.player_left.connect(_on_player_left)
	Net.snapshot_received.connect(_on_snapshot)
	Net.event_received.connect(_on_event)
	_hud.paused_changed.connect(_on_paused_changed)
	# Deferred: a solo match starts at once, and the scene must be in place first.
	Net.notify_loaded.call_deferred()


func _process(delta: float) -> void:
	if not finished and not (_paused and Net.solo):
		var before: float = time_left
		time_left = maxf(time_left - delta, 0.0)
		if before > LAST_CALL and time_left <= LAST_CALL and controller:
			announce("One minute left")
	if controller:
		mode.update_view(self, delta)
	if not Net.is_host() and controller:
		silent_for += delta
		controller.enabled = not _paused and not finished and silent_for < SILENCE


func _on_match_started(order: PackedInt32Array) -> void:
	time_left = mode.match_time
	mode.assign(order)
	for i: int in order.size():
		var info: PlayerInfo = Net.roster.get(order[i])
		if info:
			_spawn(info, map.spawns[mode.start_spawn(map, order, i)])
	mode.set_up(self)
	if Net.is_host():
		referee = Referee.new()
		add_child(referee)
		referee.start(self)
	_hud.show_match(self)


func _spawn(info: PlayerInfo, at: Transform3D) -> void:
	var fighter: Fighter = Fighter.new()
	var role: Fighter.Role = Fighter.Role.REMOTE
	if info.id == Net.my_id():
		role = Fighter.Role.LOCAL
	elif info.is_bot() and Net.is_host():
		role = Fighter.Role.BOT
	info.look.team = mode.team_of(info.id)
	fighter.setup(info, role, at)
	add_child(fighter)
	var start: WeaponState = WeaponState.new()
	mode.equip_player(info.id, start)
	fighter.model.set_weapon(start.current(), start.scope_item())
	fighter.set_tag_color(mode.color_of(info))
	fighters[info.id] = fighter
	effects.add_body(fighter)
	fighter.stepped.connect(func(loudness: float) -> void:
		effects.footstep(fighter.position, map.ground_at(fighter.position), loudness))
	fighter.jumped.connect(func() -> void:
		fighter.model.jump()
		effects.play_at(fighter.position, Effects.JUMP, -10.0))
	fighter.landed.connect(func() -> void:
		fighter.model.land()
		effects.play_at(fighter.position, Effects.LAND, -4.0)
		effects.footstep(fighter.position, map.ground_at(fighter.position), 1.3))
	score.add_player(info.id)
	if role == Fighter.Role.LOCAL:
		_take_control(fighter)
	elif role == Fighter.Role.BOT:
		var brain: BotBrain = BotBrain.new()
		brain.arena = self
		brain.fighter = fighter
		brain.level = BotLevels.of(Settings.bot_level, info.id)
		fighter.add_child(brain)
		_brains[info.id] = brain


func _take_control(fighter: Fighter) -> void:
	fighter.model.set_render_layer(PlayerCamera.OWN_BODY_LAYER)
	controller = LocalController.new()
	controller.arena = self
	controller.fighter = fighter
	controller.viewed = fighter
	controller.camera = PlayerCamera.new()
	controller.camera.look = fighter.look_of
	controller.touch = _hud.touch
	fighter.add_child(controller.camera)
	fighter.add_child(controller)
	sounds = OwnSounds.new()
	sounds.controller = controller
	add_child(sounds)
	mode.equip_player(fighter.id, controller.weapons)
	controller.camera.set_weapon(controller.weapons.current(), controller.weapons.scope_item())
	controller.fired.connect(_show_muzzle.bind(fighter))
	controller.reload_started.connect(func() -> void:
		fighter.model.reload()
		effects.play_at(fighter.position, Weapon.of(controller.weapons.current()).reload_sound, -5.0))
	controller.swapped.connect(func() -> void:
		_hand_weapon(fighter, controller.weapons.current(), controller.weapons.scope_item())
		effects.play_at(fighter.position, Effects.SWAP, -6.0))
	controller.dry_fired.connect(func() -> void:
		effects.play_at(fighter.position, Effects.DRY, -4.0))


func _on_paused_changed(paused: bool) -> void:
	_paused = paused
	# A LAN match cannot stop for one player, so only this player's input pauses.
	if controller:
		controller.enabled = not paused and not finished
	if Net.solo:
		var mode: ProcessMode = PROCESS_MODE_DISABLED if paused else PROCESS_MODE_INHERIT
		for fighter: Fighter in fighters.values():
			fighter.process_mode = mode
		if referee:
			referee.process_mode = mode


func _on_player_left(id: int) -> void:
	if referee:
		referee.remove_player(id)
	score.remove_player(id)
	for brain: BotBrain in _brains.values():
		if brain.target and brain.target.id == id:
			brain.target = null
	for vehicle: Vehicle in vehicles:
		if vehicle.driver and vehicle.driver.id == id: # Normally the Referee already did this.
			vehicle.set_driver(null, vehicle.position, vehicle.rotation.y)
	if fighters.has(id):
		var gone: Fighter = fighters[id]
		fighters.erase(id)
		if controller and controller.viewed == gone: # The camera must not disappear with them.
			controller.watch(controller.fighter)
			controller.prompt = ""
			watch_next()
		gone.queue_free()


func _on_snapshot(tick: int, ids: PackedInt32Array, states: PackedFloat32Array) -> void:
	last_tick = tick
	silent_for = 0.0
	for i: int in ids.size():
		var fighter: Fighter = fighters.get(ids[i])
		if fighter and fighter.role == Fighter.Role.REMOTE:
			fighter.apply_snapshot(states.slice(i * NetConfig.STATE_SIZE, (i + 1) * NetConfig.STATE_SIZE))


## This device stood still while the app was in the background; the storm did not.
func _set_clock(seconds: float, tick: int) -> void:
	if not Net.is_host() and last_tick - tick < CLOCK_AGE and absf(time_left - seconds) > CLOCK_ERROR:
		time_left = seconds


## Items on the ground within reach: [id, item, distance].
func things_near(at: Vector3, reach: float) -> Array[Array]:
	var found: Array[Array] = []
	for i: int in _pads.size():
		if _pads[i].available and at.distance_to(_pads[i].position) < reach:
			found.append([i, _pads[i].item, at.distance_to(_pads[i].position)])
	for id: int in loot:
		if at.distance_to(loot[id].position) < reach:
			found.append([id, loot[id].item, at.distance_to(loot[id].position)])
	return found


# --- Host decisions ----------------------------------------------------------

func _on_event(event: Array) -> void:
	if event[0] == Messages.Event.END:
		_finish()
		return
	if event[0] == Messages.Event.CLOCK:
		_set_clock(event[1], event[2])
		return
	if event[0] == Messages.Event.MODE:
		mode.on_told(self, event[1])
		return
	if event[0] == Messages.Event.ROUND:
		score.revive_all()
		return
	if event[0] == Messages.Event.PAD:
		_pads[event[1]].set_available(event[2])
		return
	if _on_world_event(event):
		return
	var fighter: Fighter = fighters.get(event[1])
	if fighter == null:
		return
	var mine: bool = fighter.role == Fighter.Role.LOCAL
	match event[0]:
		Messages.Event.SHOT:
			if not mine: # The own gun was already shown when it was fired.
				_show_muzzle(event[2], event[3], fighter)
				if mode.reveals_others and mode.are_enemies(Net.my_id(), fighter.id):
					_hud.combat.mark_shot(fighter.position)
			_show_bullets(event[2], event[3], event[4], fighter)
			for brain: BotBrain in _brains.values():
				brain.on_shot(fighter)
		Messages.Event.THROWN:
			fighter.model.throw_arm()
			effects.play_at(fighter.position + Vector3.UP * 1.4, Effects.SWISHES.pick_random(), -8.0)
			effects.grenade(event[2], Referee.FUSE)
		Messages.Event.HEALTH:
			_on_health(fighter, event[2], fighters.get(event[3]),
					clampi(event[4], HitZone.HEAD, HitZone.LEGS))
		Messages.Event.DIED:
			_on_died(fighter, event[2], event[3])
		Messages.Event.SPAWN:
			fighter.respawn(map.spawns[event[2]])
			effects.heal_body(fighter)
			if mine:
				controller.respawned()
				mode.equip_player(fighter.id, controller.weapons)
				_hand_weapon(fighter, controller.weapons.current(), controller.weapons.scope_item())
				_hud.combat.hide_death()
			else:
				var start: WeaponState = WeaponState.new()
				mode.equip_player(fighter.id, start)
				_hand_weapon(fighter, start.current(), start.scope_item())
			mode.on_spawned(self, fighter.id)
		Messages.Event.WEAPON:
			if mine and not controller.confirm_weapon(event[2]):
				return # The answer to an earlier swap.
			_hand_weapon(fighter, event[2], event[3])
		Messages.Event.PICKUP:
			fighter.model.reach_out()
			if mine:
				controller.camera.reach_out()
			effects.play_at(fighter.position, Effects.PICKUP, -4.0)
			if mine:
				_hud.combat.say("+ %s" % Item.title(event[2]))
		Messages.Event.BAG:
			if mine:
				controller.receive_bag(event[2])
		Messages.Event.HEALING:
			fighter.healing = event[2]
			if event[2]:
				effects.play_at(fighter.position, Effects.HEALING, -6.0)
			if mine:
				_hud.combat.show_healing(event[2])
		Messages.Event.PLACE:
			if mine:
				fighter.position = event[2]
				fighter.velocity = Vector3.ZERO


## Things that belong to nobody. Returns false for everything else.
func _on_world_event(event: Array) -> bool:
	match event[0]:
		Messages.Event.BLAST:
			effects.blast(event[2])
			_blast_at = event[2]
			_last_spot.clear()
			if controller:
				var distance: float = controller.fighter.position.distance_to(event[2])
				controller.camera.shake(clampf(1.4 - distance / 9.0, 0.0, 1.0))
		Messages.Event.LOOT:
			var thing: LootItem = LootItem.new()
			thing.setup(event[2])
			thing.position = event[3]
			add_child(thing)
			loot[event[1]] = thing
			effects.play_at(event[3], Effects.DROP, -10.0)
		Messages.Event.LOOT_GONE:
			if loot.has(event[1]):
				loot[event[1]].queue_free()
				loot.erase(event[1])
		Messages.Event.DOOR:
			map.doors[event[1]].set_open(event[2])
			effects.clean(map.doors[event[1]])
			_reach_for(map.doors[event[1]].position)
			effects.play_at(map.doors[event[1]].position,
					Effects.DOOR_OPEN if event[2] else Effects.DOOR_CLOSE, -6.0)
		Messages.Event.BARREL:
			map.set_barrel(event[1], event[2])
			effects.clean(map.barrels[event[1]])
		Messages.Event.VEHICLE:
			_on_vehicle(vehicles[event[1]], fighters.get(event[2]), event[3], event[4])
		_:
			return false
	return true


## Shows the hand of whoever is close enough to have opened a door.
func _reach_for(at: Vector3) -> void:
	for fighter: Fighter in fighters.values():
		if fighter.alive and fighter.position.distance_to(at) < Referee.REACH:
			fighter.model.reach_out()
			if fighter.role == Fighter.Role.LOCAL:
				controller.camera.reach_out()
			return


## News for everybody on this device.
func announce(text: String) -> void:
	_hud.combat.say(text)
	sounds.radio()


func _on_vehicle(vehicle: Vehicle, driver: Fighter, at: Vector3, yaw: float) -> void:
	var before: Fighter = vehicle.driver
	vehicle.set_driver(driver, at, yaw)
	if driver and driver.role == Fighter.Role.LOCAL:
		driver.position = at
		driver.yaw = yaw
		controller.start_driving()
	elif driver == null and is_instance_valid(before) and before.role == Fighter.Role.LOCAL \
			and before.driving:
		controller.stop_driving()


func _hand_weapon(fighter: Fighter, weapon: int, scope: int) -> void:
	fighter.model.set_weapon(weapon, scope)
	if fighter.role == Fighter.Role.LOCAL:
		controller.camera.set_weapon(weapon, scope)


## The place the muzzle is seen at, in first person or on the body.
func _muzzle_of(fighter: Fighter) -> Vector3:
	return controller.camera.muzzle() if _is_inside(fighter) else fighter.model.muzzle()


func _is_inside(fighter: Fighter) -> bool:
	return fighter.role == Fighter.Role.LOCAL and controller.camera.is_inside_head()


func _show_muzzle(weapon: int, ends: PackedVector3Array, fighter: Fighter) -> void:
	fighter.model.shoot()
	effects.muzzle(_muzzle_of(fighter), ends[0], weapon, fighter, _is_inside(fighter))


## Always as the host decided it, also for the own shots: nobody bleeds without losing health.
func _show_bullets(weapon: int, ends: PackedVector3Array, hits: PackedInt32Array, fighter: Fighter) -> void:
	var victims: Array[Fighter] = []
	var zones: PackedInt32Array = []
	for i: int in ends.size():
		victims.append(fighters.get(hits[i * 2]) if i * 2 + 1 < hits.size() else null)
		zones.append(clampi(hits[i * 2 + 1], -1, HitZone.LEGS) if victims[i] else -1)
	_last_spot = effects.bullets(_muzzle_of(fighter), ends, weapon, fighter, victims, zones)
	_blast_at = Vector3.INF
	if fighter.role == Fighter.Role.LOCAL:
		for i: int in victims.size():
			if victims[i] and zones[i] < 0:
				_hud.combat.flash_blocked(victims[i].id, _last_spot.get(victims[i], victims[i].position))
				sounds.blocked()
				return


func _on_health(fighter: Fighter, health: int, attacker: Fighter, zone: int) -> void:
	var hurt: bool = health < fighter.health
	var lost: int = fighter.health - health
	fighter.health = health
	if hurt:
		fighter.model.flinch(zone, _harm_from(fighter, attacker))
		if health > 0:
			effects.voice(fighter.position + Vector3.UP * 1.5, fighter.look_of.is_female(), false)
	if hurt and fighter.role == Fighter.Role.LOCAL:
		_hud.combat.flash_damage(_harm_from(fighter, attacker), lost)
		sounds.hurt()
		controller.camera.shake(0.35)
	if hurt:
		_last_zone[fighter.id] = zone
	if hurt and attacker and attacker != fighter and attacker.role == Fighter.Role.LOCAL:
		var shot: bool = _last_spot.has(fighter)
		_hud.combat.flash_hit(fighter.id, _last_spot.get(fighter, fighter.position + fighter.chest()),
				lost, zone if shot else -1, health <= 0)
		sounds.hit(health <= 0, shot and zone == HitZone.HEAD)
	_last_spot.erase(fighter)
	if hurt and _brains.has(fighter.id):
		_brains[fighter.id].on_hurt(attacker)


## Where a player who is hurt should look; Vector3.INF when nobody did it.
func _harm_from(fighter: Fighter, attacker: Fighter) -> Vector3:
	if attacker == null:
		return Vector3.INF
	if not _last_spot.has(fighter) and _blast_at.is_finite() \
			and _blast_at.distance_to(fighter.position) < Weapon.of(Weapon.Id.GRENADE).reach + 1.0:
		return _blast_at
	return attacker.position


func _on_died(victim: Fighter, killer_id: int, weapon: int) -> void:
	score.record(victim.id, killer_id)
	var killer: Fighter = fighters.get(killer_id)
	victim.die(killer.position if killer and killer != victim else Vector3.INF)
	effects.eliminated(victim)
	effects.voice(victim.position + Vector3.UP, victim.look_of.is_female(), true)
	var on_head: bool = killer != null and weapon <= Weapon.Id.MARKSMAN \
			and _last_zone.get(victim.id, HitZone.CHEST) == HitZone.HEAD
	_hud.combat.add_feed(killer_id, victim.id, weapon, on_head)
	if killer and killer != victim and killer.role == Fighter.Role.LOCAL:
		_hud.combat.announce_kill(victim.id, on_head)
	if victim.role == Fighter.Role.LOCAL:
		controller.died()
		_hud.close_bag()
		_hud.combat.show_death(killer_id)
	mode.on_died(self, victim.id, killer_id, weapon)
	if controller.viewed == victim and not mode.respawns:
		get_tree().create_timer(MOURNING).timeout.connect(func() -> void:
			if is_inside_tree() and not finished and controller.viewed == victim:
				watch_next())


## After the end of a player who does not come back: look over somebody's shoulder.
func watch_next() -> void:
	if finished or controller.fighter.alive or mode.respawns:
		return
	var ids: Array[int] = fighters.keys()
	var from: int = ids.find(controller.viewed.id)
	for step: int in range(1, ids.size() + 1):
		var next: Fighter = fighters[ids[(from + step) % ids.size()]]
		if next.alive and next != controller.viewed and mode.can_watch(self, controller.fighter.id, next.id):
			controller.watch(next)
			_hud.combat.hide_death()
			return


func hud() -> MatchHud:
	return _hud


func _finish() -> void:
	finished = true
	controller._set_zoom(PlayerCamera.Zoom.NONE) # The result is not read through a scope.
	controller.enabled = false
	_hud.show_result(self)
	var winner: Fighter = fighters.get(mode.ranking(score)[0])
	if winner and winner.alive:
		winner.model.gesture(&"Cheer")
		if winner == controller.fighter:
			controller.camera.set_third_person(true)
	if Net.is_host() and not Net.solo:
		await get_tree().create_timer(LOBBY_DELAY).timeout
		Net.return_to_lobby()
