class_name MenuBackdrop
extends Node3D
## The 3D view behind the menu: this player and a companion on the railway
## of Iron Valley, at dusk.

const MY_PLACE: Vector3 = Vector3(1.45, 0.0, 0.0)
const MY_TURN: float = 3.58
const SPEED: float = 6.0
const SKY_TURN: float = 3.93
## Position of the camera, and the height of what it looks at: normally, and while the
## player chooses a look, in landscape and portrait.
const VIEW: Array[Vector3] = [Vector3(0.4, 1.45, 3.4), Vector3(0.75, 1.2, 3.05), Vector3(1.45, 0.45, 4.6)]
const TILT: Array[float] = [-0.105, -0.06, -0.09]

var _me: SoldierModel
var _friend: SoldierModel
var _camera: Camera3D = Camera3D.new()
var _view: int = 0
var _turn: float = MY_TURN
var _next_move: float = 1.5


func _ready() -> void:
	var air: Environment = WorldStyle.add_lighting(self, &"dusk")
	air.sky_rotation.y = SKY_TURN
	var fill: DirectionalLight3D = DirectionalLight3D.new() # The faces are away from the sun.
	fill.light_color = Color("c4cfe6")
	fill.light_energy = 0.75
	fill.rotation_degrees = Vector3(-22.0, 24.0, 0.0)
	add_child(fill)
	WorldStyle.add_blocks(self, [WorldStyle.place(Vector3(0.0, -0.05, -30.0), 0.0, Vector3(160.0, 0.1, 100.0))], &"dirt")
	WorldStyle.scatter(self, "world/track#Rails", [
			WorldStyle.place(Vector3(4.2, 0.0, -5.0), 0.0, Vector3.ONE), WorldStyle.place(Vector3(4.2, 0.0, -15.0), 0.0, Vector3.ONE),
			WorldStyle.place(Vector3(4.2, 0.0, -25.0), 0.0, Vector3.ONE), WorldStyle.place(Vector3(-0.8, 0.0, -5.0), 0.0, Vector3.ONE),
			WorldStyle.place(Vector3(-0.8, 0.0, -15.0), 0.0, Vector3.ONE), WorldStyle.place(Vector3(-0.8, 0.0, -25.0), 0.0, Vector3.ONE),
			WorldStyle.place(Vector3(-0.8, 0.0, -35.0), 0.0, Vector3.ONE), WorldStyle.place(Vector3(-0.8, 0.0, -45.0), 0.0, Vector3.ONE)])
	WorldStyle.scatter(self, "world/locomotive", [WorldStyle.place(Vector3(4.2, 0.0, -15.5), 0.0, Vector3.ONE)])
	WorldStyle.scatter(self, "world/power_pole", [
			WorldStyle.place(Vector3(-3.6, 0.0, -12.0), 0.0, Vector3.ONE), WorldStyle.place(Vector3(-3.6, 0.0, -34.0), 0.0, Vector3.ONE)])
	WorldStyle.scatter(self, "world/barrel", [
			WorldStyle.place(Vector3(3.7, 0.0, -2.0), 30.0, Vector3.ONE)])
	var trees: Array[Transform3D] = []
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 7
	for i: int in 70: # A dark edge of forest, open where the tracks go.
		var side: float = -1.0 if i % 2 else 1.0
		var far: float = dice.randf_range(14.0, 55.0)
		trees.append(WorldStyle.place(Vector3(side * dice.randf_range(9.0, 34.0) + 1.0, 0.0, -far), dice.randf() * 360.0,
				Vector3.ONE * dice.randf_range(0.7, 1.15)))
	WorldStyle.add_forest(self, "world/pine#", trees, 12.0, 60.0)
	show_look(Settings.look())
	_friend = SoldierModel.new(PlayerLook.for_slot(1 if Settings.look().body != 1 else 2))
	_friend.position = Vector3(2.7, 0.0, -1.1)
	_friend.rotation.y = 2.97
	add_child(_friend)
	_camera.position = VIEW[0]
	_camera.rotation.x = TILT[0]
	_camera.fov = 50.0
	add_child(_camera)


func show_look(look: PlayerLook) -> void:
	if _me:
		_me.queue_free()
	_me = SoldierModel.new(look)
	_me.position = MY_PLACE
	_me.rotation.y = _turn
	add_child(_me)
	_next_move = 1.0


## Brings the player's soldier to the front, or everything back.
func focus(on_player: bool, portrait: bool) -> void:
	_view = (2 if portrait else 1) if on_player else 0
	_friend.visible = not on_player
	if not on_player:
		_turn = MY_TURN


func turn(radians: float) -> void:
	_turn += radians


func _process(delta: float) -> void:
	var ease: float = 1.0 - exp(-SPEED * delta)
	_camera.position = _camera.position.lerp(VIEW[_view], ease)
	_camera.rotation.x = lerpf(_camera.rotation.x, TILT[_view], ease)
	_me.rotation.y = lerp_angle(_me.rotation.y, _turn, 1.0 - exp(-14.0 * delta))
	_next_move -= delta
	if _view > 0 and _next_move <= 0.0:
		_next_move = randf_range(7.0, 11.0)
		_me.gesture([&"Wave", &"LookAround"].pick_random())
