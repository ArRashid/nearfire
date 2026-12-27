class_name OwnSounds
extends Node
## What only this player hears: heart, breath, the gear on the body, hits, the radio, and how
## much a room echoes.

const LOOPS: String = "res://assets/audio/%s.ogg"
const RADIO: AudioStream = preload("res://assets/audio/radio.wav")
const MARK_BODY: AudioStream = preload("res://assets/audio/mark_body.wav")
const MARK_HELMET: AudioStream = preload("res://assets/audio/mark_helmet.wav")
const MARK_KILL: AudioStream = preload("res://assets/audio/mark_kill.wav")
const SILENT: float = -60.0
## The air that rushes by: m/s at which it is loudest.
const WIND_FULL: float = 26.0
## Seconds of running until out of breath, and until it is back.
const TIRED_AFTER: float = 9.0
const RESTED_AFTER: float = 7.0
const LISTEN_EVERY: float = 0.25
const ROOF: float = 6.0
const ROOM_ECHO: float = 0.2
const OPEN_ECHO: float = 0.035

var controller: LocalController

var _heart: AudioStreamPlayer
var _breath: AudioStreamPlayer
## Null while the recording is not there.
var _wind: AudioStreamPlayer
var _marks: Array[AudioStreamPlayer] = []
var _gear: Array[AudioStream] = Effects.load_set("gear", 3)
var _tired: float = 0.0
var _echo: AudioEffectReverb = AudioEffectReverb.new()
var _wanted_echo: float = OPEN_ECHO
var _clock: float = 0.0


func _ready() -> void:
	_heart = _add_loop("heartbeat")
	_breath = _add_loop("breath")
	if ResourceLoader.exists(LOOPS % "wind_fall"):
		_wind = _add_loop("wind_fall")
	for i: int in 3:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = &"Effects"
		add_child(player)
		_marks.append(player)
	_echo.room_size = 0.35
	_echo.damping = 0.6
	_echo.wet = OPEN_ECHO
	_echo.dry = 1.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), _echo)
	controller.fighter.stepped.connect(_on_step)


func _exit_tree() -> void:
	var bus: int = AudioServer.get_bus_index(&"Effects")
	for i: int in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		if AudioServer.get_bus_effect(bus, i) == _echo:
			AudioServer.remove_bus_effect(bus, i)


## The shot of this player hit somebody.
func hit(eliminated: bool, on_head: bool) -> void:
	if eliminated:
		_play(1, MARK_KILL, -1.0)
	else:
		_play(0, MARK_HELMET if on_head else MARK_BODY, -4.0)
	_vibrate(60 if eliminated else (30 if on_head else 18))


## The shot of this player hit somebody who cannot be harmed.
func blocked() -> void:
	_play(0, MARK_BODY, -14.0)


## This player was hit.
func hurt() -> void:
	_vibrate(40)


## Follows the switch for vibration of the touch controls.
func _vibrate(milliseconds: int) -> void:
	if ControlStore.shared().vibration:
		Input.vibrate_handheld(milliseconds)


## A crackle before news.
func radio() -> void:
	_play(2, RADIO, -14.0)


func _process(delta: float) -> void:
	var me: Fighter = controller.fighter
	var hurt: float = clampf(inverse_lerp(float(SoldierModel.HURT) + 5.0, 5.0, me.health), 0.0, 1.0) if me.alive else 0.0
	_fade(_heart, lerpf(-16.0, 0.0, hurt) if hurt > 0.0 else SILENT, delta)
	_heart.pitch_scale = 1.0 + hurt * 0.25
	var running: bool = me.is_sprinting() and Vector2(me.velocity.x, me.velocity.z).length() > SoldierModel.SPRINT_FROM
	_tired = move_toward(_tired, 1.0 if running else 0.0, delta / (TIRED_AFTER if running else RESTED_AFTER))
	var panting: float = maxf(_tired, 1.0 if controller.breath < 0.3 and not controller.holding_breath else 0.0)
	if not me.alive or controller.holding_breath:
		panting = 0.0
	_fade(_breath, lerpf(-34.0, -12.0, panting) if panting > 0.35 else SILENT, delta)
	if _wind:
		var rush: float = clampf(me.velocity.length() / WIND_FULL, 0.0, 1.0)
		var falls: bool = me.drop == Fighter.Drop.FALL or me.drop == Fighter.Drop.GLIDE
		_fade(_wind, lerpf(-26.0, -5.0, rush) if falls else SILENT, delta * 1.5)
		_wind.pitch_scale = 0.8 + 0.3 * rush
	_echo.wet = lerpf(_echo.wet, _wanted_echo, 1.0 - exp(-4.0 * delta))


func _physics_process(delta: float) -> void:
	_clock += delta
	if _clock < LISTEN_EVERY:
		return
	_clock = 0.0
	var ear: Vector3 = controller.viewed.position + Vector3.UP * 1.5
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ear, ear + Vector3.UP * ROOF, 1)
	var roofed: bool = not controller.fighter.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	_wanted_echo = ROOM_ECHO if roofed else OPEN_ECHO


func _on_step(loudness: float) -> void:
	if loudness > 0.9:
		var player: AudioStreamPlayer = _marks[2]
		if not player.playing:
			_play(2, _gear.pick_random(), -24.0 + loudness * 4.0)


func _add_loop(sound: String) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	var loop: AudioStreamOggVorbis = (load(LOOPS % sound) as AudioStreamOggVorbis).duplicate()
	loop.loop = true
	player.stream = loop
	player.bus = &"Effects"
	player.volume_db = SILENT
	add_child(player)
	return player


## Stops what cannot be heard, which saves work on phones.
func _fade(player: AudioStreamPlayer, volume: float, delta: float) -> void:
	player.volume_db = move_toward(player.volume_db, volume, delta * 40.0)
	if player.volume_db > SILENT + 5.0 and not player.playing:
		player.play()
	elif player.volume_db <= SILENT + 5.0 and player.playing:
		player.stop()


func _play(channel: int, sound: AudioStream, volume: float) -> void:
	_marks[channel].stream = sound
	_marks[channel].volume_db = volume
	_marks[channel].pitch_scale = randf_range(0.97, 1.03)
	_marks[channel].play()
