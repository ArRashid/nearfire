extends Node
## Interface sounds.

const SOUNDS: Dictionary[StringName, AudioStream] = {
	&"click": preload("res://assets/sounds/click_001.ogg"),
	&"back": preload("res://assets/sounds/back_001.ogg"),
	&"confirm": preload("res://assets/sounds/confirmation_001.ogg"),
	&"error": preload("res://assets/sounds/error_004.ogg"),
}

var _player: AudioStreamPlayer = AudioStreamPlayer.new()


func _ready() -> void:
	add_child(_player)


func play(sound: StringName) -> void:
	_player.stream = SOUNDS[sound]
	_player.play()
