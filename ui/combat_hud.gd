class_name CombatHud
extends Control
## Puts the parts of the match display in their places, and draws crosshair, scope and hit
## feedback itself.

const MAP_SIZE: float = 130.0
const SHOT_MARK_TIME: float = 1.6
## Eliminations this soon after each other are counted together.
const STREAK_TIME: float = 6.0
## No news from the host for this long means bad Wi-Fi.
const WEAK: float = 1.0
## Red at the edges of the view, clear in the middle.
const PAIN_SHADER: String = """
shader_type canvas_item;
void fragment() { COLOR.a *= mix(0.12, 1.0, smoothstep(0.22, 0.72, length(UV - 0.5))); }
"""

var _arena: Arena
var small_map: ZoneMap = ZoneMap.new()
## Signs over the objectives; modes fill them.
var objectives: ObjectiveMarks = ObjectiveMarks.new()

var _status: StatusPanel = StatusPanel.new()
var _compass: Compass = Compass.new()
var _vitals: Vitals = Vitals.new()
var _feed: KillFeed = KillFeed.new()
var _speed: Label = _label(15)
var _speed_clock: float = 0.0
## Name of whoever was eliminated, and how.
var _kill: Label = _label(30)
var _kill_tween: Tween
var _streak: int = 0
var _last_kill: float = -100.0
## 0 to 1, right after being hurt.
var _pain: float = 0.0
var _clock: float = 0.0
var _death: Label = _label(32)
var _damage: ColorRect = ColorRect.new()
var _marks: HitMarks = HitMarks.new()
var _note: Label = _label(24)
var _note_tween: Tween
var _prompt: Label = _label(22)
var _progress: ProgressBar = ProgressBar.new()
var _progress_tween: Tween
var _scope: ScopeView = ScopeView.new()
var _aim: Control = Control.new()
var _spread: float = 1.0


func _ready() -> void:
	process_priority = 1 # After the camera, or the lens would come one frame late.
	mouse_filter = MOUSE_FILTER_IGNORE
	_damage.color = Color(0.75, 0.05, 0.02, 0.0)
	var pain: ShaderMaterial = ShaderMaterial.new()
	pain.shader = Shader.new()
	pain.shader.code = PAIN_SHADER
	_damage.material = pain
	for cover: Control in [_scope, _damage, objectives, _aim, _marks]:
		cover.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(cover)
		cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_scope.hide()
	_aim.draw.connect(_draw_aim)
	_place(_compass, PRESET_CENTER_TOP, Vector2(-170.0, 8.0), Vector2(340.0, 26.0))
	_place(_status, PRESET_CENTER_TOP, Vector2(-StatusPanel.SIZE.x / 2.0, 38.0), StatusPanel.SIZE)
	_place(small_map, PRESET_TOP_LEFT, Vector2.ZERO, Vector2.ONE * MAP_SIZE)
	_place(_speed, PRESET_TOP_LEFT, Vector2.ZERO, Vector2(MAP_SIZE, 22.0))
	_place(_kill, PRESET_CENTER, Vector2(-300.0, -222.0), Vector2(600.0, 40.0))
	_kill.modulate.a = 0.0
	_place(_death, PRESET_CENTER, Vector2(-320.0, -140.0), Vector2(640.0, 90.0))
	_place(_note, PRESET_CENTER, Vector2(-250.0, 170.0), Vector2(500.0, 34.0))
	_place(_prompt, PRESET_CENTER, Vector2(-200.0, 132.0), Vector2(400.0, 34.0))
	_place(_progress, PRESET_CENTER, Vector2(-90.0, 120.0), Vector2(180.0, 12.0))
	_place(_vitals, PRESET_CENTER_BOTTOM, Vector2(-Vitals.SIZE.x / 2.0, -Vitals.SIZE.y - 12.0), Vitals.SIZE)
	_place(_feed, PRESET_TOP_RIGHT, Vector2.ZERO, Vector2(380.0, 120.0))
	_style_bar(_progress, UiTheme.ACCENT)
	_progress.max_value = 1.0
	_progress.hide()
	_death.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.modulate.a = 0.0
	_death.hide()
	resized.connect(_fit)
	_fit()


func start(arena: Arena) -> void:
	_arena = arena
	_marks.arena = arena
	_feed.mode = arena.mode
	small_map.half = arena.map.half
	small_map.plans = arena.map.plans
	small_map.covers = arena.map.covers
	small_map.picture = arena.map.picture
	small_map.places = arena.map.places
	arena.controller.reload_started.connect(func() -> void:
		_run_progress(Weapon.of(arena.controller.weapons.current()).reload, UiTheme.ACCENT))
	arena.controller.swapped.connect(_stop_progress)


func add_feed(killer: int, victim: int, weapon: int, on_head: bool) -> void:
	var me: int = _arena.controller.fighter.id
	_feed.add(Net.roster.get(killer), Net.roster.get(victim), weapon, on_head, killer == me or victim == me)


## A short message in the middle, for example after a pickup.
func say(text: String) -> void:
	_note.text = text
	_note.modulate.a = 1.0
	if _note_tween:
		_note_tween.kill()
	_note_tween = _note.create_tween()
	_note_tween.tween_property(_note, "modulate:a", 0.0, 0.4).set_delay(1.1)


## From is where the harm came from, or Vector3.INF when it has no direction.
func flash_damage(from: Vector3, lost: int) -> void:
	_pain = 1.0
	if from.is_finite():
		_marks.hurt(from, lost)


## A shot or grenade of this player did harm. Zone is -1 when it was no bullet.
func flash_hit(victim: int, at: Vector3, damage: int, zone: int, eliminated: bool) -> void:
	_marks.hit(victim, at, damage, zone, eliminated)


func flash_blocked(victim: int, at: Vector3) -> void:
	_marks.blocked(victim, at)


## Somebody fired, and gives away the place.
func mark_shot(at: Vector3) -> void:
	small_map.shots[Vector2(at.x, at.z)] = 1.0


func announce_kill(victim: int, on_head: bool) -> void:
	_streak = _streak + 1 if _clock - _last_kill < STREAK_TIME else 1
	_last_kill = _clock
	_kill.text = "Eliminated %s" % _name(victim)
	if on_head:
		_kill.text += "  -  Headshot"
	if _streak > 1:
		_kill.text += "  -  %d in a row" % _streak
	_kill.modulate = UiTheme.HEAD if on_head else Color.WHITE
	if _kill_tween:
		_kill_tween.kill()
	_kill_tween = _kill.create_tween()
	_kill_tween.tween_property(_kill, "modulate:a", 0.0, 0.5).set_delay(2.2)


func show_healing(started: bool) -> void:
	if started:
		_run_progress(Referee.HEAL_TIME, Item.HEALTH_COLOR)
	else:
		_stop_progress()


func show_death(killer: int) -> void:
	var own: bool = killer == _arena.controller.fighter.id
	if killer == 0:
		_death.text = "Eliminated"
	else:
		_death.text = "Caught in your own blast" if own else "Eliminated by %s" % _name(killer)
	var note: String = _arena.mode.death_note(_arena)
	if note:
		_death.text += "\n" + note
	_death.show()
	_stop_progress()
	_marks.clear_hurts()


func hide_death() -> void:
	_death.hide()


func _process(delta: float) -> void:
	if _arena == null or _arena.controller == null:
		return
	var controller: LocalController = _arena.controller
	var me: Fighter = controller.fighter
	var weapons: WeaponState = controller.weapons
	_clock += delta
	_vitals.visible = controller.viewed == me
	_vitals.show_state(me.health, weapons.current(), weapons.ammo(),
			-1 if weapons.slot == WeaponState.PISTOL_SLOT else weapons.spare(), weapons.reloading,
			weapons.ammo() * 5 <= weapons.magazine_size(), delta)
	_show_places(controller.viewed, delta)
	_show_speed(delta)
	# Badly hurt, the edges stay red and beat like a heart.
	var hurt: float = clampf(1.0 - me.health / float(SoldierModel.HURT), 0.0, 1.0) if me.alive else 0.0
	_pain = move_toward(_pain, 0.0, delta * 2.4)
	_damage.color.a = maxf(_pain * 0.6, hurt * (0.42 + 0.14 * sin(_clock * 7.0)))
	_prompt.text = controller.prompt + ("  [E]" if controller.prompt and me.alive \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else "")
	_status.show_bars(_arena.mode.status_bars(me.id))
	_status.show_status(_arena.mode.status(_arena.score, me.id), _arena.mode.clock(_arena), _arena.mode.news_line())
	if _arena.silent_for > Arena.SILENCE:
		say("Waiting for the host... %d s" % ceili(maxf(NetConfig.PATIENCE - _arena.silent_for, 0.0)))
	elif _arena.silent_for > WEAK:
		say("Weak connection...")
	_scope.show_view(controller)
	# The gap of the crosshair is the real spread, in pixels.
	var field: float = controller.camera.half_field()
	var side: float = size.x if size.y > size.x else size.y
	var wanted: float = tan(deg_to_rad(weapons.spread(controller._now, me))) / tan(field) * side / 2.0
	_spread = lerpf(_spread, wanted, 1.0 - exp(-20.0 * delta))
	_aim.queue_redraw()


func _draw_aim() -> void:
	if _arena == null or _arena.controller == null or not _arena.controller.fighter.alive:
		return
	var controller: LocalController = _arena.controller
	var middle: Vector2 = _aim.size / 2.0
	var color: Color = UiTheme.DANGER if controller._on_enemy else Color.WHITE
	if _scope.visible:
		pass # ScopeView draws the reticle.
	elif controller.camera.zoom == PlayerCamera.Zoom.SCOPE:
		# The sights of the weapon show the place; this is only the paint on the front one.
		_aim.draw_circle(middle, 3.4, Color(0.0, 0.0, 0.0, 0.45), true, -1.0, true)
		_aim.draw_circle(middle, 2.3, color, true, -1.0, true)
	elif not controller.fighter.driving and not controller.fighter.is_dropping():
		for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var from: Vector2 = middle + way * (_spread + 5.0)
			_aim.draw_line(from, from + way * 12.0, Color(0.0, 0.0, 0.0, 0.5), 5.0)
			_aim.draw_line(from, from + way * 12.0, color, 2.5)
		_aim.draw_circle(middle, 2.0, color)


## For modes: a bar in the middle that fills in some seconds.
func show_progress(seconds: float, color: Color) -> void:
	_run_progress(seconds, color)


func stop_progress() -> void:
	_stop_progress()


func _run_progress(seconds: float, color: Color) -> void:
	_stop_progress()
	_progress.show()
	_progress.value = 0.0
	(_progress.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = color
	_progress_tween = _progress.create_tween()
	_progress_tween.tween_property(_progress, "value", 1.0, seconds)
	_progress_tween.tween_callback(_progress.hide)


func _stop_progress() -> void:
	if _progress_tween:
		_progress_tween.kill()
	_progress.hide()


func _show_places(viewed: Fighter, delta: float) -> void:
	_compass.show_yaw(viewed.yaw)
	small_map.me = Vector2(viewed.position.x, viewed.position.z)
	small_map.yaw = viewed.yaw
	small_map.friends.clear()
	if _arena.mode.teams > 0:
		var me: int = _arena.controller.fighter.id
		small_map.friend_color = UiTheme.TEAM_COLORS[_arena.mode.team_of(me)]
		for other: Fighter in _arena.fighters.values():
			if other != viewed and other.alive and not _arena.mode.are_enemies(me, other.id):
				small_map.friends.append(Vector2(other.position.x, other.position.z))
	for spot: Vector2 in small_map.shots.keys():
		small_map.shots[spot] -= delta / SHOT_MARK_TIME
		if small_map.shots[spot] <= 0.0:
			small_map.shots.erase(spot)
	small_map.queue_redraw()


func _show_speed(delta: float) -> void:
	_speed.visible = Settings.show_speed
	_speed_clock += delta
	if _speed.visible and _speed_clock > 0.5:
		_speed_clock = 0.0
		_speed.text = "%d fps" % Engine.get_frames_per_second()
		if not Net.is_host():
			_speed.text += "   %d ms" % Net.ping()


## Away from cut-outs. Upright, the kill list goes below the menu button.
func _fit() -> void:
	var insets: Vector4 = SafeArea.insets_of(get_viewport())
	small_map.position = Vector2(insets.x + 20.0, insets.y + 18.0)
	_speed.position = small_map.position + Vector2(0.0, MAP_SIZE + 2.0)
	_compass.position.y = insets.y + 8.0
	_status.position.y = insets.y + 38.0
	_vitals.position.y = size.y - Vitals.SIZE.y - 12.0 - insets.w
	var upright: bool = size.y > size.x
	_feed.position = Vector2(size.x - insets.z - _feed.size.x - (20.0 if upright else 132.0),
			insets.y + (150.0 if upright else 24.0))


func _name(id: int) -> String:
	var info: PlayerInfo = Net.roster.get(id)
	return info.name if info else "?"


func _style_bar(bar: ProgressBar, color: Color) -> void:
	bar.show_percentage = false
	bar.step = 0.01
	bar.add_theme_stylebox_override("background", UiTheme.box(UiTheme.PANEL, 6, 0.0))
	bar.add_theme_stylebox_override("fill", UiTheme.box(color, 6, 0.0))


func _label(font_size: int) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.7))
	return label


func _place(control: Control, preset: LayoutPreset, offset: Vector2, new_size: Vector2) -> void:
	control.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(control)
	control.set_anchors_preset(preset)
	control.offset_left = offset.x
	control.offset_top = offset.y
	control.offset_right = offset.x + new_size.x
	control.offset_bottom = offset.y + new_size.y
