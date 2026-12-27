class_name LocalController
extends Node
## Turns touch, keyboard, mouse and gyroscope into intent for this device's own fighter.
## Shots show at once here; the host's Referee decides what they hit.

## Weapon, ends of the visible tracer.
signal fired(weapon: int, ends: PackedVector3Array)
signal reload_started
signal swapped
signal dry_fired
signal bag_toggled
signal bag_changed

const MOUSE_RADIANS: float = 0.0025
const TOUCH_RADIANS: float = 0.005
## Slower turning while the crosshair is on an enemy, because thumbs are imprecise.
const TOUCH_AIM_HELP: float = 0.55
## Fine aim through a lens, on top of the slowdown that comes with the magnification.
const LENS_TURN: float = 0.75
const AIM_MASK: int = 3
## A tap this short before the weapon is ready still fires.
const TRIGGER_MEMORY: float = 0.15
## Seconds the body stays in the aiming pose after a shot. The host takes the spread from
## the pose, which can overtake the shot on bad Wi-Fi.
const POSE_AFTER_SHOT: float = 0.3
const RECOIL_RECOVERY: float = 7.0
## Part of the kick that comes down by itself. The rest is for the player to pull back,
## which only makes sense while the weapon keeps firing.
const RECOIL_BACK: float = 0.7
const RECOIL_BACK_SINGLE: float = 0.92
## Metres from which names are readable at all.
const NAME_SIGHT: float = 30.0
const LOOK_FOR_THINGS: float = 0.1
## Seconds a full breath can be held, and seconds until it is back.
const BREATH_TIME: float = 4.0
const BREATH_BACK: float = 6.0
const HELD_BREATH: float = 0.08
## Trembling after the breath ran out.
## By Fighter.Stance.
const STANCE_WANDER: Array[float] = [1.0, 0.55, 0.25]
const OUT_OF_BREATH: float = 1.6
const THROW_PAUSE: float = 0.9
## Seconds before asking for the same item again.
const ASK_AGAIN: float = 0.5
## Nothing that was just dropped is picked up again until the player has walked away.
const LEFT_BEHIND: float = 2.2
## What still works behind the wheel.
const BREATH: StringName = &"breath"
const DRIVING_CONTROLS: Array[StringName] = [ControlCatalog.JOYSTICK, ControlCatalog.INTERACT]

var arena: Arena
var fighter: Fighter
## Whoever the camera follows; somebody else after the end in modes without respawn.
var viewed: Fighter
var camera: PlayerCamera
var touch: TouchControls
var enabled: bool = true
var weapons: WeaponState = WeaponState.new()
## Shown beside the interact button, or empty.
var prompt: String = ""

var _now: float = 0.0
var _aim_point: Vector3 = Vector3.ZERO
var _on_enemy: bool = false
var _trigger_until: float = -1.0
var _was_firing: bool = false
var _recoil: Vector2 = Vector2.ZERO
var _next_throw: float = 0.0
var _next_click: float = 0.0
var _search_clock: float = 0.0
## The action the interact button would send.
var _offer: Array = []
var _asked: Dictionary[int, float] = {}
## 1 is a full breath.
var breath: float = 1.0
var holding_breath: bool = false
var _winded: bool = false
var _dropped_at: Vector3 = Vector3.INF
## Back to the sights once the magazine is in.
var _raise_again: bool = false
var _last_shot: float = -100.0
## Changes of weapon that the host has not answered yet.
## Seconds after which no answer to a swap is expected any more.
const SWAP_ANSWER_TIME: float = 1.5
var _swaps_asked: int = 0
var _swap_asked_at: float = -100.0


func _ready() -> void:
	touch.pressed.connect(press)
	touch.released.connect(let_go)
	camera.set_view_distance(arena.map.view_distance)
	touch.look_dragged.connect(func(motion: Vector2) -> void:
		var help: float = TOUCH_AIM_HELP if _on_enemy and Settings.aim_help else 1.0
		_turn(-motion * TOUCH_RADIANS * help * _look_speed()))
	fighter.stepped.connect(func(_loudness: float) -> void: camera.step())
	fighter.landed.connect(func() -> void: camera.land())


## Every button of the touch layout, and the keys, end up here.
func press(id: StringName) -> void:
	if fighter.is_dropping() and _can_act() and (id == &"jump" or id == ControlCatalog.INTERACT):
		fighter.wants_jump = true # Out of the plane, or the parachute.
		return
	if viewed != fighter and enabled:
		if id == ControlCatalog.FIRE or id == ControlCatalog.FIRE_LEFT:
			arena.watch_next()
		return
	match id:
		&"view":
			toggle_view()
		&"bag":
			bag_toggled.emit()
		ControlCatalog.INTERACT:
			interact()
		ControlCatalog.FIRE, ControlCatalog.FIRE_LEFT:
			_trigger_until = _now + TRIGGER_MEMORY
		_:
			if _can_fight():
				_press_in_fight(id)


## Holding instead of tapping is a choice in the settings.
func let_go(id: StringName) -> void:
	if Settings.hold_to_aim and (id == &"aim" or id == &"scope"):
		_set_zoom(PlayerCamera.Zoom.NONE)


func _press_in_fight(id: StringName) -> void:
	match id:
		&"jump":
			if fighter.stance != Fighter.Stance.STAND:
				_take_stance(Fighter.Stance.STAND)
			else:
				fighter.wants_jump = true
		&"crouch":
			_toggle_stance(Fighter.Stance.CROUCH)
		&"prone":
			_toggle_stance(Fighter.Stance.PRONE)
		&"sprint":
			_set_sprint(not fighter.sprinting)
		&"sprint_push":
			if camera.zoom == PlayerCamera.Zoom.NONE and not _raise_again:
				_set_sprint(true) # Pushing the stick far must not take the sights away.
		&"aim":
			# From the eyes there is nothing to look past: the sights are the only way to aim.
			_toggle_zoom(PlayerCamera.Zoom.AIM if camera.is_third_person() else PlayerCamera.Zoom.SCOPE)
		&"scope":
			_toggle_zoom(PlayerCamera.Zoom.SCOPE)
		BREATH:
			holding_breath = not holding_breath and camera.is_through_scope() and not _winded
		&"reload":
			reload()
		&"swap":
			swap()
		&"grenade":
			_throw()
		&"heal":
			Net.send_action([Messages.Action.HEAL])


func _physics_process(delta: float) -> void:
	_now += delta
	weapons.update(_now)
	_recover_recoil(delta)
	_breathe(delta)
	if fighter.aiming and camera.zoom == PlayerCamera.Zoom.NONE and not _just_fired():
		fighter.aiming = false
	if _raise_again and not weapons.reloading:
		_set_zoom(PlayerCamera.Zoom.SCOPE)
	if not _can_act():
		fighter.wish = Vector2.ZERO
		return
	var keys: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	fighter.wish = keys if keys else touch.move
	if arena.mode.is_busy(fighter.id):
		fighter.wish = Vector2.ZERO
	_read_keys()
	_search_clock -= delta
	if _search_clock <= 0.0:
		_search_clock = LOOK_FOR_THINGS
		_look_for_things()
	if fighter.sprinting and fighter.wish.y > -0.3:
		_set_sprint(false) # Letting go of the stick ends the sprint.
	if fighter.driving or fighter.is_dropping():
		return
	_find_aim_point()
	if arena.mode.is_busy(fighter.id):
		return
	_pull_trigger()


func _process(delta: float) -> void:
	if Settings.gyro == Settings.Gyro.ALWAYS \
			or Settings.gyro == Settings.Gyro.AIMING and camera.zoom != PlayerCamera.Zoom.NONE:
		var tilt: Vector3 = Input.get_gyroscope()
		_turn(Vector2(tilt.y, tilt.x) * delta * Settings.gyro_speed / camera.magnification)
	# At once, not on the next physics step: the view must follow the finger.
	if fighter.alive and not fighter.driving:
		fighter.rotation.y = fighter.yaw
	camera.set_pitch(viewed.pitch)
	camera.set_eye_height(viewed.eye().y)
	_show_state()
	_show_names()


func _unhandled_input(event: InputEvent) -> void:
	if viewed != fighter and _is_click(event):
		press(ControlCatalog.FIRE)
	elif event.is_action_pressed("toggle_view"):
		toggle_view()
	elif event.is_action_pressed("bag"):
		bag_toggled.emit()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_turn(-(event as InputEventMouseMotion).screen_relative * MOUSE_RADIANS * _look_speed())


func _is_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and event.is_pressed() and event.button_index == MOUSE_BUTTON_LEFT


func _read_keys() -> void:
	for id: StringName in [&"jump", &"crouch", &"prone", &"reload", &"swap", &"scope", &"grenade",
			&"heal", &"interact"]:
		if Input.is_action_just_pressed(id):
			press(id)
	if Input.is_action_just_pressed("aim") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		press(&"aim")
	for id: StringName in [&"aim", &"scope"]:
		if Input.is_action_just_released(id):
			let_go(id)
	if camera.is_through_scope():
		if Input.is_action_just_pressed("sprint"):
			press(BREATH)
	elif Input.is_action_pressed("sprint") and fighter.wish.y < -0.5 \
			and camera.zoom == PlayerCamera.Zoom.NONE and not _raise_again:
		_set_sprint(true)


# --- Actions -------------------------------------------------------------------

func toggle_view() -> void:
	Settings.third_person = not Settings.third_person
	Settings.save()
	if fighter.alive:
		camera.set_third_person(Settings.third_person)
		if camera.zoom == PlayerCamera.Zoom.AIM and not Settings.third_person:
			_set_zoom(PlayerCamera.Zoom.SCOPE)


func reload() -> void:
	if not _can_fight():
		return
	if weapons.start_reload(_now):
		if camera.zoom == PlayerCamera.Zoom.SCOPE:
			_set_zoom(PlayerCamera.Zoom.NONE)
			_raise_again = true
		camera.reload()
		Net.send_action([Messages.Action.RELOAD])
		reload_started.emit()
	elif weapons.ammo() <= 0 and not weapons.reloading:
		dry_fired.emit()


func swap() -> void:
	use_slot(weapons.next_slot())


func use_slot(index: int) -> void:
	if _can_fight() and weapons.use_slot(index, _now):
		_set_zoom(PlayerCamera.Zoom.NONE)
		_forget_old_swaps()
		_swaps_asked += 1
		_swap_asked_at = _now
		Net.send_action([Messages.Action.USE_SLOT, index])
		swapped.emit()
		bag_changed.emit()


func arrange(move: WeaponState.Move, a: int = 0, b: int = 0) -> void:
	if not _can_fight() or not arena.mode.can_arrange:
		return
	if move >= WeaponState.Move.DROP_GUN:
		_dropped_at = fighter.position
	Net.send_action([Messages.Action.ARRANGE, move, a, b])


func interact() -> void:
	if not _can_act():
		return
	if fighter.driving:
		if fighter.exit_place().is_finite(): # Otherwise walls on all sides: drive on first.
			Net.send_action([Messages.Action.VEHICLE, -1])
	elif _offer:
		Net.send_action(_offer)


func _throw() -> void:
	if weapons.grenades <= 0 or _now < _next_throw or arena.mode.is_busy(fighter.id):
		return
	_next_throw = _now + THROW_PAUSE
	weapons.grenades -= 1
	_set_sprint(false)
	camera.throw_arm()
	Net.send_action([Messages.Action.THROW,
			(fighter.position + fighter.eye()).direction_to(_aim_point)])


## Lying down or crouching steadies the scope, walking shakes it, a held breath stops it.
func _breathe(delta: float) -> void:
	holding_breath = holding_breath and camera.is_through_scope()
	breath = move_toward(breath, 0.0 if holding_breath else 1.0,
			delta / (BREATH_TIME if holding_breath else BREATH_BACK))
	if breath <= 0.0:
		holding_breath = false
		_winded = true
	elif breath > 0.5:
		_winded = false
	var speed: float = Vector2(fighter.velocity.x, fighter.velocity.z).length()
	var wanted: float = STANCE_WANDER[fighter.stance] * (1.0 + speed)
	if holding_breath:
		wanted *= HELD_BREATH
	elif _winded:
		wanted *= OUT_OF_BREATH
	camera.restless = lerpf(camera.restless, wanted, 1.0 - exp(-6.0 * delta))


func _toggle_stance(stance: Fighter.Stance) -> void:
	_take_stance(Fighter.Stance.STAND if fighter.stance == stance else stance)


func _take_stance(stance: Fighter.Stance) -> void:
	if fighter.set_stance(stance) and stance != Fighter.Stance.STAND:
		_set_sprint(false)


func _set_sprint(yes: bool) -> void:
	if yes and (fighter.stance == Fighter.Stance.STAND or fighter.set_stance(Fighter.Stance.STAND)):
		_set_zoom(PlayerCamera.Zoom.NONE)
		fighter.sprinting = true
	elif not yes:
		fighter.sprinting = false


func _toggle_zoom(zoom: PlayerCamera.Zoom) -> void:
	var lower: bool = camera.zoom == zoom or _raise_again
	if zoom == PlayerCamera.Zoom.SCOPE and weapons.reloading and not lower:
		_raise_again = true # Not in the middle of changing the magazine.
		_set_sprint(false)
		return
	_set_zoom(PlayerCamera.Zoom.NONE if lower else zoom)


func _just_fired() -> bool:
	return _now < _last_shot + POSE_AFTER_SHOT


func _set_zoom(zoom: PlayerCamera.Zoom) -> void:
	_raise_again = false
	if zoom != PlayerCamera.Zoom.NONE:
		_set_sprint(false)
	if zoom != camera.zoom:
		camera.set_zoom(zoom, weapons.scope_zoom(), weapons.has_optic())
	fighter.aiming = zoom != PlayerCamera.Zoom.NONE or fighter.aiming and _just_fired()


# --- What the host says ----------------------------------------------------------

## The host's last answer about the weapon in hand always wins. An answer to an earlier
## change, while a newer one is on its way, is out of date: then this returns false.
func confirm_weapon(weapon: int) -> bool:
	_forget_old_swaps()
	_swaps_asked = maxi(_swaps_asked - 1, 0)
	if _swaps_asked > 0:
		return false
	var index: int = weapons.slots.find(weapon)
	if index >= 0 and weapons.use_slot(index, _now):
		_set_zoom(PlayerCamera.Zoom.NONE)
	bag_changed.emit()
	return true


## A request that the host dropped is never answered.
func _forget_old_swaps() -> void:
	if _now - _swap_asked_at > SWAP_ANSWER_TIME:
		_swaps_asked = 0


func receive_bag(data: Array) -> void:
	var before: int = weapons.current()
	weapons.unpack(data)
	_forget_old_swaps()
	if _swaps_asked > 0 and weapons.has_gun(before):
		weapons.slot = weapons.slots.find(before) # The host has not heard of the change yet.
	if weapons.current() != before:
		_set_zoom(PlayerCamera.Zoom.NONE)
	elif camera.zoom != PlayerCamera.Zoom.NONE: # The scope may have been taken off.
		camera.set_zoom(camera.zoom, weapons.scope_zoom(), weapons.has_optic())
	bag_changed.emit()


## Like Referee.rearm, at once on this device. The bag from the host follows.
func rearm() -> void:
	var shots: int = weapons.shots
	weapons.reset()
	arena.mode.equip_player(fighter.id, weapons)
	weapons.shots = shots
	weapons._swapped_at = _now + WeaponState.SWAP_TIME
	_trigger_until = -1.0
	_swaps_asked = 0
	_set_zoom(PlayerCamera.Zoom.NONE)
	swapped.emit()
	bag_changed.emit()


func died() -> void:
	_set_zoom(PlayerCamera.Zoom.NONE)
	camera.set_driving(false)
	camera.set_third_person(true) # Nothing to see from inside the body.
	prompt = ""
	_offer = []


func watch(other: Fighter) -> void:
	viewed = other
	camera.reparent(other, false)
	prompt = "Watching %s. Fire: next" % (Net.roster[other.id] as PlayerInfo).name


func respawned() -> void:
	if viewed != fighter:
		viewed = fighter
		camera.reparent(fighter, false)
		prompt = ""
	weapons.reset()
	_recoil = Vector2.ZERO
	_trigger_until = -1.0
	_asked.clear()
	_swaps_asked = 0
	_last_shot = -100.0
	_set_zoom(PlayerCamera.Zoom.NONE)
	camera.set_driving(false)
	camera.set_third_person(Settings.third_person)
	camera.forget_focus()
	bag_changed.emit()


func start_driving() -> void:
	_set_zoom(PlayerCamera.Zoom.NONE)
	fighter.set_driving(true)
	fighter.pitch = -0.15
	camera.set_driving(true)


func stop_driving() -> void:
	fighter.set_driving(false)
	fighter.step_out()
	camera.set_driving(false)


# --- Things nearby -----------------------------------------------------------------

## Takes useful things in passing, and offers the nearest other thing on a button.
func _look_for_things() -> void:
	prompt = ""
	_offer = []
	if fighter.is_dropping():
		prompt = fighter.airdrop.offer(fighter)
		return
	if fighter.driving:
		prompt = "Get out"
		return
	if fighter.position.distance_to(_dropped_at) > LEFT_BEHIND:
		_dropped_at = Vector3.INF
	var nearest: float = Referee.REACH - 0.4
	for thing: Array in arena.things_near(fighter.position, nearest):
		var id: int = thing[0]
		var item: int = thing[1]
		var distance: float = thing[2]
		var wanted: bool = fighter.health < Referee.MAX_HEALTH if item == ArenaMap.HEALTH_PAD \
				else weapons.wants(item)
		if not wanted and not (Item.is_gun(item) and not weapons.has_gun(item)):
			continue
		# Another gun or scope in the hand would take the target out of the sights.
		var disturbs: bool = _is_aiming() and (Item.is_gun(item) and not weapons.has_gun(item) \
				or Item.part(item) == Item.Part.SCOPE)
		if wanted and not disturbs and Settings.auto_pickup and distance < Referee.PICKUP_DISTANCE \
				and _dropped_at == Vector3.INF:
			if _now > _asked.get(id, -1.0):
				_asked[id] = _now + ASK_AGAIN
				Net.send_action([Messages.Action.PICK, id])
		elif distance < nearest:
			nearest = distance
			_offer = [Messages.Action.PICK, id]
			prompt = "%s %s" % ["Take" if wanted else "Swap for", Item.title(item)]
	for i: int in arena.map.doors.size():
		var door: Door = arena.map.doors[i]
		var distance: float = fighter.position.distance_to(door.position)
		if distance < nearest:
			nearest = distance
			_offer = [Messages.Action.DOOR, i]
			prompt = "Close door" if door.is_open else "Open door"
	for i: int in arena.vehicles.size():
		var distance: float = fighter.position.distance_to(arena.vehicles[i].position) - 0.8
		if arena.vehicles[i].driver == null and distance < nearest:
			nearest = distance
			_offer = [Messages.Action.VEHICLE, i]
			prompt = "Drive"
	var use: String = arena.mode.offer(fighter)
	if use: # What the match is about comes first.
		_offer = [Messages.Action.USE]
		prompt = use


## Names stay out of the lens, of the far distance, and of modes in which people hide.
func _show_names() -> void:
	for other: Fighter in arena.fighters.values():
		other.show_name(arena.mode.shows_name(fighter.id, other.id) and camera.zoom != PlayerCamera.Zoom.SCOPE and other != viewed
				and (viewed.position.distance_to(other.position) < NAME_SIGHT
				or not arena.mode.are_enemies(fighter.id, other.id)))


## Buttons that cannot do anything right now are not there.
func _show_state() -> void:
	for id: StringName in ControlCatalog.ICONS:
		var usable: bool = not fighter.driving or DRIVING_CONTROLS.has(id)
		if fighter.is_dropping():
			usable = id == ControlCatalog.JOYSTICK or id == &"jump" and not prompt.is_empty()
		if viewed != fighter: # Only watching.
			usable = id == ControlCatalog.FIRE
		match id:
			ControlCatalog.INTERACT:
				usable = fighter.alive and not prompt.is_empty()
			BREATH:
				usable = usable and camera.is_through_scope()
			ControlCatalog.SHOULDER_AIM:
				# From the eyes it would be a second button for the same thing.
				usable = usable and (camera.is_third_person() or not touch.layout.items[&"scope"].enabled)
			&"swap":
				usable = usable and weapons.next_slot() != weapons.slot
			&"grenade":
				usable = usable and fighter.alive and weapons.grenades > 0
			&"heal":
				usable = usable and fighter.alive and weapons.medkits > 0 and fighter.health < Referee.MAX_HEALTH
		touch.set_available(id, usable)
	touch.buttons[&"grenade"].set_badge(str(weapons.grenades))
	touch.buttons[&"heal"].set_badge(str(weapons.medkits))
	touch.buttons[&"heal"].set_active(fighter.healing)
	touch.buttons[&"crouch"].set_active(fighter.stance == Fighter.Stance.CROUCH)
	touch.buttons[&"prone"].set_active(fighter.stance == Fighter.Stance.PRONE)
	touch.buttons[&"sprint"].set_active(fighter.sprinting)
	touch.buttons[&"aim"].set_active(camera.zoom == PlayerCamera.Zoom.AIM)
	touch.buttons[&"scope"].set_active(camera.zoom == PlayerCamera.Zoom.SCOPE or _raise_again)
	touch.buttons[&"scope"].set_badge(str(weapons.scope_zoom()).trim_suffix(".0") + "x" if weapons.has_optic() else "Aim")
	touch.buttons[ControlCatalog.SHOULDER_AIM].set_badge("Shoulder")
	touch.buttons[&"reload"].set_active(weapons.reloading)
	touch.buttons[BREATH].set_active(holding_breath)


# --- Aiming and shooting -------------------------------------------------------------

func _can_act() -> bool:
	return enabled and fighter.alive


func _can_fight() -> bool:
	return _can_act() and not fighter.driving and not fighter.is_dropping() and not arena.mode.is_busy(fighter.id)


func _is_aiming() -> bool:
	return camera.zoom != PlayerCamera.Zoom.NONE or _raise_again


## Phones turn touches into mouse clicks, so the mouse only counts while captured.
func _mouse_firing() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _find_aim_point() -> void:
	var ray: PackedVector3Array = camera.aim_ray()
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			ray[0], ray[1], AIM_MASK, [fighter.get_rid()])
	var hit: Dictionary = fighter.get_world_3d().direct_space_state.intersect_ray(query)
	_aim_point = hit.get("position", ray[1])
	var seen: Fighter = hit.get("collider") as Fighter
	_on_enemy = seen != null and arena.mode.are_enemies(fighter.id, seen.id)
	camera.focus = _aim_point
	camera.focus_is_enemy = _on_enemy


## Automatic weapons fire while held; others once per tap. A tap is remembered for a
## moment, so one that starts and ends between two physics steps is never lost.
func _pull_trigger() -> void:
	var held: bool = touch.firing or _mouse_firing()
	if held and not _was_firing:
		_trigger_until = _now + TRIGGER_MEMORY
	_was_firing = held
	if _trigger_until < _now and not (held and Weapon.of(weapons.current()).automatic):
		return
	_set_sprint(false)
	if weapons.ammo() <= 0:
		_trigger_until = -1.0
		if weapons.reloading:
			return
		if Settings.auto_reload and weapons.spare() > 0:
			reload()
		elif _now > _next_click:
			_next_click = _now + 0.4
			dry_fired.emit()
		return
	_try_fire()


func _try_fire() -> void:
	var id: int = weapons.current()
	if not weapons.try_fire(_now):
		return
	_trigger_until = -1.0
	weapons.shots += 1
	_last_shot = _now
	var origin: Vector3 = fighter.position + fighter.eye()
	var direction: Vector3 = origin.direction_to(_aim_point)
	Net.send_action([Messages.Action.FIRE, id, origin, direction, arena.last_tick])
	fired.emit(id, PackedVector3Array([_visible_end(origin, direction, Weapon.of(id).reach)]))
	_kick(Weapon.of(id))
	if weapons.ammo() <= 0 and Settings.auto_reload:
		reload()


func _kick(weapon: Weapon) -> void:
	var strength: float = weapons.recoil() * Fighter.STANCE_SPREAD[fighter.stance]
	if fighter.aiming:
		strength *= 0.75
	var push: Vector2 = Vector2(randf_range(-1.0, 1.0) * weapon.kick_side, weapon.kick) * strength
	_recoil += push * (RECOIL_BACK if weapon.automatic else RECOIL_BACK_SINGLE)
	fighter.look(push.x, push.y)
	camera.kick(weapon.kick)


func _recover_recoil(delta: float) -> void:
	if _recoil.is_zero_approx():
		return
	var back: Vector2 = _recoil * (1.0 - exp(-RECOIL_RECOVERY * delta))
	_recoil -= back
	fighter.look(-back.x, -back.y)


func _visible_end(from: Vector3, direction: Vector3, reach: float) -> Vector3:
	var to: Vector3 = from + direction * reach
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from, to, AIM_MASK, [fighter.get_rid()])
	return fighter.get_world_3d().direct_space_state.intersect_ray(query).get("position", to)


## Zoomed in, the same finger movement covers the same distance on the screen.
func _look_speed() -> float:
	if camera.zoom == PlayerCamera.Zoom.NONE:
		return Settings.sensitivity
	var fine: float = LENS_TURN if camera.is_through_scope() else 1.0
	return Settings.aim_sensitivity * fine / camera.magnification


## x turns left, y looks up, in radians.
func _turn(turn: Vector2) -> void:
	if _can_act():
		fighter.look(0.0 if fighter.driving else turn.x, turn.y)
