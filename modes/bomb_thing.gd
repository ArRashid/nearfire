class_name BombThing
extends Node3D
## The bomb on the ground, with a red light that blinks and a beep that gets faster.

const MODEL: String = "res://assets/world/bomb.glb"
const BEEP: String = "res://assets/audio/bomb_beep.wav"
## Seconds between two beeps, at the start and at the end.
const SLOW: float = 1.0
const FAST: float = 0.12
const BLINK: float = 0.09
## Seconds between two blinks while it lies around.
const IDLE: float = 1.6
const LAMP_HEIGHT: float = 0.16

var _light: OmniLight3D = OmniLight3D.new()
var _bulb: MeshInstance3D = MeshInstance3D.new()
var _sound: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
var _planted: bool = false
## Seconds left at the next beep.
var _next: float = INF
var _lit: float = 0.0
var _idle: float = 0.0


func _ready() -> void:
	if ResourceLoader.exists(MODEL):
		add_child((load(MODEL) as PackedScene).instantiate())
	else:
		WorldStyle.add_blocks(self, [WorldStyle.place(Vector3.UP * 0.09, 0.0, Vector3(0.4, 0.18, 0.28))], &"metal")
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.018
	ball.height = 0.036
	ball.radial_segments = 8
	ball.rings = 4
	var glow: StandardMaterial3D = StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = WorldStyle.BOMB_LAMP
	ball.material = glow
	_bulb.mesh = ball
	_bulb.position.y = LAMP_HEIGHT
	add_child(_bulb)
	_light.light_color = WorldStyle.BOMB_LAMP
	_light.omni_range = 2.2
	_light.light_energy = 1.0
	_light.position.y = LAMP_HEIGHT + 0.12
	add_child(_light)
	_sound.unit_size = 7.0
	_sound.max_distance = 60.0
	_sound.bus = &"Effects"
	if ResourceLoader.exists(BEEP):
		_sound.stream = load(BEEP)
	add_child(_sound)
	_shine(false)


func lie(planted: bool) -> void:
	_planted = planted
	_next = INF


## Called every frame while the fuse burns.
func tick_down(seconds: float) -> void:
	if seconds > _next or seconds <= 0.0:
		return
	_next = seconds - lerpf(FAST, SLOW, clampf(seconds / BombMode.FUSE, 0.0, 1.0))
	_lit = BLINK
	if _sound.stream:
		_sound.play()


func _process(delta: float) -> void:
	_lit -= delta
	if not _planted:
		_idle -= delta
		if _idle <= 0.0:
			_idle = IDLE
			_lit = BLINK
	_shine(_lit > 0.0)


func _shine(yes: bool) -> void:
	_bulb.visible = yes
	_light.visible = yes


## A thin circle on the ground, like sprayed with paint.
static func paint_ring(radius: float) -> MeshInstance3D:
	var ring: MeshInstance3D = Item.ring(WorldStyle.SPRAY, radius)
	var mesh: TorusMesh = ring.mesh
	mesh.inner_radius = radius - 0.09
	mesh.rings = 64
	var paint: StandardMaterial3D = ring.material_override
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	paint.roughness = 1.0
	ring.scale.y = 0.1
	return ring
