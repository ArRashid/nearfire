class_name BombView
extends Node3D
## What everybody sees and hears of the bomb: the thing itself, the painted sites, marks on the
## screen and the small map, texts, and how somebody kneels down to work.

const LETTERS: Array[String] = ["A", "B"]
const CARRIED: String = "!"
## Metres from which defenders notice a bomb on the ground.
const NOTICE: float = 12.0
const MARK_HEIGHT: float = 1.6
const PLANT_SOUND: String = "res://assets/audio/bomb_plant.wav"
## Seconds between two movements of the hands during the work.
const HANDS_EVERY: float = 0.9
const SHAKE_WITHIN: float = 40.0
const BLAST_SIZE: float = 2.4
const RESULTS: Array[String] = ["the attackers are out", "the defenders are out", "time is over",
		"the bomb went off", "the bomb is defused"]

var mode: BombMode
var arena: Arena

var _thing: BombThing = BombThing.new()
var _plant_sound: AudioStream
var _hands: float = 0.0
## Whoever kneels, and how they stood before.
var _kneeling: Fighter
var _stood: Fighter.Stance = Fighter.Stance.STAND


func _ready() -> void:
	_thing.hide()
	add_child(_thing)
	if ResourceLoader.exists(PLANT_SOUND):
		_plant_sound = load(PLANT_SOUND)
	for i: int in arena.map.bomb_sites.size():
		_paint_site(arena.map.bomb_sites[i], LETTERS[i])


## A letter in a circle, sprayed on the ground.
func _paint_site(at: Vector3, letter: String) -> void:
	var place: Node3D = Node3D.new()
	place.position = at
	add_child(place)
	place.add_child(BombThing.paint_ring(BombMode.SITE_RADIUS))
	var sign_of: Label3D = Label3D.new()
	sign_of.text = letter
	sign_of.font_size = 256
	sign_of.pixel_size = 0.009
	sign_of.outline_size = 0
	sign_of.modulate = WorldStyle.SPRAY
	sign_of.shaded = true
	sign_of.rotation_degrees.x = -90.0
	sign_of.position.y = 0.05
	place.add_child(sign_of)


# --- Texts ---------------------------------------------------------------------------

func _me() -> Fighter:
	return arena.controller.fighter


func _attacks() -> bool:
	return mode.is_attacker(_me().id)


func news_line() -> String:
	if mode.round_index < 0:
		return ""
	if mode.phase == BombMode.Phase.OVER:
		return _result()
	if mode.is_preparing():
		var side: String = "attack" if _attacks() else "defend"
		if mode.round_index == 0:
			return "Team %s, you %s. First to %d rounds" % [TeamMode.NAMES[mode.team_of(_me().id)], side, mode.limit]
		return "Round %d: you %s" % [mode.round_index + 1, side]
	if mode.phase == BombMode.Phase.PLANTED:
		return "Bomb planted at %s: %s" % [LETTERS[mode.site], "guard it" if _attacks() else "defuse it"]
	if not _attacks():
		return "Defend A and B"
	if mode.carrier == 0:
		return "Fetch the bomb from the ground"
	return "You carry the bomb: plant at A or B" if mode.carrier == _me().id else "Attack: plant at A or B"


## What to do in this round.
func order() -> String:
	if mode.carrier == _me().id:
		return "You carry the bomb"
	return "Attack: plant the bomb" if _attacks() else "Defend A and B"


func _result() -> String:
	var won: bool = mode.winner_of(mode.result) == mode.team_of(_me().id)
	return "Round %s: %s" % ["won" if won else "lost", RESULTS[mode.result]]


func show_news(what: BombMode.News, id: int) -> void:
	var mine: bool = id == _me().id
	match what:
		BombMode.News.ROUND:
			arena.hud().combat.stop_progress() # A reload from the last round.
			if mode.round_index > 0: # The mode introduces the first one.
				var changed: bool = mode.attackers != mode.attackers_in(mode.round_index - 1)
				arena.announce(("Sides change. " if changed else "") + order())
		BombMode.News.TAKEN:
			_say_to_attackers("You have the bomb" if mine else "%s has the bomb" % _name(id))
		BombMode.News.DROPPED:
			_say_to_attackers("The bomb is on the ground")
		BombMode.News.WORK:
			if arena.fighters.has(id):
				_start_work(arena.fighters[id])
		BombMode.News.PLANTED:
			arena.announce("Bomb planted at " + LETTERS[mode.site])
		BombMode.News.OVER:
			if mode.result == BombMode.End.EXPLODED:
				arena.effects.blast(mode.bomb_at, BLAST_SIZE)
				var away: float = arena.controller.viewed.position.distance_to(mode.bomb_at)
				arena.controller.camera.shake(clampf(1.3 - away / SHAKE_WITHIN, 0.0, 1.0))
			arena.announce(_result())
	_place_thing()


func _say_to_attackers(text: String) -> void:
	if _attacks():
		arena.announce(text)


func _name(id: int) -> String:
	var info: PlayerInfo = Net.roster.get(id)
	return info.name if info else "?"


# --- Work ------------------------------------------------------------------------------

func _start_work(fighter: Fighter) -> void:
	_kneeling = fighter
	_hands = 0.0
	_stood = fighter.stance
	if _plant_sound:
		arena.effects.play_at(fighter.position, _plant_sound, -6.0)
	if fighter.role == Fighter.Role.REMOTE:
		return # Its own device decides about its body.
	fighter.set_stance(Fighter.Stance.CROUCH)
	if fighter.role == Fighter.Role.LOCAL:
		arena.controller._set_zoom(PlayerCamera.Zoom.NONE)
		arena.controller._set_sprint(false)
		arena.hud().combat.show_progress(BombMode.work_time(mode.work), UiTheme.ACCENT)
	else:
		fighter.pitch = -0.7


func stop_work() -> void:
	if is_instance_valid(_kneeling) and _kneeling.alive and _kneeling.role != Fighter.Role.REMOTE:
		_kneeling.set_stance(_stood)
		if _kneeling.role == Fighter.Role.LOCAL:
			arena.hud().combat.stop_progress()
	_kneeling = null


func update(delta: float) -> void:
	_show_marks()
	if _thing.visible and mode.phase == BombMode.Phase.PLANTED:
		_thing.tick_down(mode.clock(arena))
	_thing.visible = _is_thing_seen()
	if is_instance_valid(_kneeling) and _kneeling.alive:
		_hands -= delta
		if _hands <= 0.0:
			_hands = HANDS_EVERY
			_kneeling.model.reach_out()
			if _kneeling.role == Fighter.Role.LOCAL:
				arena.controller.camera.reach_out()


# --- The bomb and its marks ----------------------------------------------------------------

func _place_thing() -> void:
	if mode.bomb_at.is_finite():
		_thing.position = mode.bomb_at
		_thing.lie(mode.phase == BombMode.Phase.PLANTED)
	_thing.visible = _is_thing_seen()


func _is_thing_seen() -> bool:
	if not mode.bomb_at.is_finite() or mode.phase == BombMode.Phase.OVER and mode.result == BombMode.End.EXPLODED:
		return false
	return mode.phase != BombMode.Phase.ROUND or _is_known()


## Defenders only know of a bomb on the ground when they are close to it.
func _is_known() -> bool:
	return _attacks() or arena.controller.viewed.position.distance_to(mode.bomb_at) < NOTICE


func _show_marks() -> void:
	var signs: Array[ObjectiveMarks.Mark] = []
	var up: Vector3 = Vector3.UP * MARK_HEIGHT
	var share: float = mode.work_share() if mode.worker != 0 and not mode.are_enemies(_me().id, mode.worker) else 0.0
	if mode.phase == BombMode.Phase.PLANTED:
		signs.append(ObjectiveMarks.Mark.new(mode.bomb_at + up, LETTERS[mode.site], UiTheme.DANGER, share, UiTheme.ACCENT))
	elif mode.phase == BombMode.Phase.ROUND and mode.round_index >= 0:
		for i: int in arena.map.bomb_sites.size():
			var here: bool = share > 0.0 and mode.site_at(arena.fighters[mode.worker].position) == i
			signs.append(ObjectiveMarks.Mark.new(arena.map.bomb_sites[i] + up, LETTERS[i], UiTheme.NEUTRAL,
					share if here else 0.0, UiTheme.ACCENT))
		if mode.carrier == 0 and _is_known():
			signs.append(ObjectiveMarks.Mark.new(mode.bomb_at + Vector3.UP * 0.9, CARRIED, UiTheme.ACCENT))
		elif arena.fighters.has(mode.carrier) and _attacks() and arena.fighters[mode.carrier] != arena.controller.viewed:
			signs.append(ObjectiveMarks.Mark.new(arena.fighters[mode.carrier].position + Vector3.UP * 3.0,
					CARRIED, UiTheme.ACCENT))
	var combat: CombatHud = arena.hud().combat
	combat.objectives.marks = signs
	combat.objectives.queue_redraw()
	combat.small_map.marks.clear()
	for mark: ObjectiveMarks.Mark in signs:
		combat.small_map.marks.append([Vector2(mark.at.x, mark.at.z), mark.letter, mark.color])
