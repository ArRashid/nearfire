class_name MatchCase
extends TestCase
## Starts a real solo match against one motionless bot.

var _arena: Arena
var _me: Fighter
var _bot: Fighter
var _controller: LocalController
var _referee: Referee


## Tests stand on the ground at once; test_landing.gd is about the way down.
func _init() -> void:
	BattleRoyale.skip_drop = true


func _start() -> void:
	Net.start_solo("Me", 1)
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == 2, "match starts")
	_arena = tree.current_scene
	_me = _arena.fighters[1]
	_bot = _arena.fighters[-1]
	_controller = _arena.controller
	_referee = _arena.referee
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	_bot.wish = Vector2.ZERO
	for record: Referee.Record in _referee.records.values():
		record.protected_until = 0.0
	_put(_bot, Vector3(-16.0, 0.0, 16.0))
	await _wait(0.1)


func _wait(seconds: float) -> void:
	await tree.create_timer(seconds).timeout


func _put(fighter: Fighter, at: Vector3, yaw: float = 0.0) -> void:
	fighter.position = at
	fighter.velocity = Vector3.ZERO
	fighter.yaw = yaw
	fighter.pitch = 0.0


func after_each() -> void:
	for action: StringName in [&"move_forward", &"move_right", &"move_back"]:
		Input.action_release(action)
	Settings.auto_pickup = true
	Settings.auto_reload = true
	tree.root.get_node("Flow").leave_to_menu()
	await until(func() -> bool: return tree.current_scene is Menu, "back to menu")


func _speed() -> float:
	return Vector2(_me.velocity.x, _me.velocity.z).length()
