extends AnimationRootNode
## Mixes the recorded moves of a soldier by where and how fast they go.
##
## Every walking and running move takes one second for a step left and a step right, and starts
## when the left foot touches the ground, so any of them can be mixed. How fast they are played
## follows from the metres the mixture covers: a foot on the ground stays where it is.

enum State { STAND, CROUCH, PRONE, AIR, DRIVE, GESTURE, DEAD }

## Made by tools/blender/bake_moves.py, which also prints STRIDES.
const LIBRARY: AnimationLibrary = preload("res://assets/soldiers/moves.glb")
## Direction in degrees, positive is left; metres per cycle; share of it that a foot stands.
const STRIDES: Dictionary[StringName, Vector3] = {
	&"WalkF": Vector3(0.0, 1.960, 0.45),
	&"WalkL": Vector3(90.0, 1.325, 0.43),
	&"WalkR": Vector3(-90.0, 1.325, 0.43),
	&"WalkB": Vector3(180.0, 1.302, 0.46),
	&"RunF": Vector3(0.0, 3.008, 0.33),
	&"RunL": Vector3(30.0, 2.460, 0.34),
	&"RunR": Vector3(-30.0, 2.460, 0.34),
	&"RunB": Vector3(180.0, 1.820, 0.38),
	&"Sprint": Vector3(0.0, 3.685, 0.26),
	&"Limp": Vector3(0.0, 2.820, 0.34),
	&"CrouchF": Vector3(0.0, 1.551, 0.50),
	&"CrouchL": Vector3(90.0, 1.118, 0.50),
	&"CrouchR": Vector3(-90.0, 1.118, 0.50),
	&"CrouchB": Vector3(180.0, 1.056, 0.50),
	&"CrawlF": Vector3(0.0, 0.842, 0.55),
	&"CrawlL": Vector3(90.0, 0.618, 0.55),
}
## Degrees away from the view up to which the legs of each move are used, by the kind of move:
## the hips turn for the rest. F ahead, S sideways, W a slow side step, B backwards.
const RUN_FAN: Array[Array] = [[0.0, &"RunF"], [60.0, &"RunF"], [90.0, &"RunS"], [115.0, &"WalkS"],
		[140.0, &"RunB"], [180.0, &"RunB"]]
const WALK_FAN: Array[Array] = [[0.0, &"WalkF"], [35.0, &"WalkF"], [90.0, &"WalkS"], [145.0, &"WalkB"],
		[180.0, &"WalkB"]]
const CROUCH_FAN: Array[Array] = [[0.0, &"CrouchF"], [35.0, &"CrouchF"], [90.0, &"CrouchS"],
		[145.0, &"CrouchB"], [180.0, &"CrouchB"]]
const LEFT: Dictionary[StringName, StringName] = {&"RunS": &"RunL", &"WalkS": &"WalkL", &"CrouchS": &"CrouchL"}
const RIGHT: Dictionary[StringName, StringName] = {&"RunS": &"RunR", &"WalkS": &"WalkR", &"CrouchS": &"CrouchR"}
## How quickly a soldier gets into a state, per second.
const EAGER: Array[float] = [9.0, 9.0, 6.5, 12.0, 30.0, 7.0, 16.0]
## Full running speed ahead; sideways and backwards it is less, as in Fighter.
const FULL_SPEED: float = 4.7
const SMALLEST: float = 0.004

## Steps, from 0 to 1. The left foot stands from 0 on, the right one from 0.5.
var phase: float = 0.0
## Share of the cycle a foot stands on the ground.
var duty: float = 0.45
## 1 when walking or running, 0 when standing still.
var going: float = 0.0
## Where the hips have to look, in radians from the view, so that these moves go the right way.
var hip_turn: float = 0.0
var shares: PackedFloat32Array = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var state: State = State.STAND
## Play once: a gesture, and how somebody dies.
var gesture: StringName = &"Wave"
var death: StringName = &"DeathSit"
var sprint: float = 0.0
var run: float = 0.0

var _once: float = 0.0
var _clock: float = randf() * 4.0
var _step: float = 0.0
var _weights: Dictionary[StringName, float] = {}
var _covered: Vector2 = Vector2.ZERO
var _duty_sum: float = 0.0


func length_of(move: StringName) -> float:
	return LIBRARY.get_animation(move).length


## Starts a move that plays once.
func begin(new_state: State) -> void:
	state = new_state
	_once = 0.0


## Leaves out the beginning of a move that plays once.
func skip(seconds: float) -> void:
	_once = seconds


## Changes at once, without passing through anything in between.
func jump_to(new_state: State) -> void:
	state = new_state
	for i: int in shares.size():
		shares[i] = 1.0 if i == new_state else 0.0


## Velocity is x to the right and y ahead, in metres per second, seen from the view.
func advance(delta: float, velocity: Vector2, hurt: bool) -> void:
	_step = delta
	_clock += delta
	_once += delta
	var pull: float = 1.0 - exp(-EAGER[state] * delta)
	for i: int in shares.size():
		shares[i] = lerpf(shares[i], 1.0 if i == state else 0.0, pull)
	_weights.clear()
	_covered = Vector2.ZERO
	_duty_sum = 0.0
	var speed: float = velocity.length()
	var away: float = atan2(-velocity.x, velocity.y) if speed > 0.05 else 0.0
	var walks: float = _walk(speed, away, hurt) if state != State.PRONE else _crawl(speed, away)
	if state == State.DRIVE or state == State.GESTURE or state == State.DEAD:
		walks = 0.0
	_add_once(&"Fall", shares[State.AIR])
	_add_once(&"Drive", shares[State.DRIVE])
	_add_once(gesture, shares[State.GESTURE])
	_add_once(death, shares[State.DEAD])
	var before: float = going
	going = walks
	if before < 0.05 and walks >= 0.05:
		phase = 0.42 if velocity.x < 0.0 else 0.92 # The foot on that side goes first.
	phase = wrapf(phase + _rate(speed, away) * delta, 0.0, 1.0)


## How far a foot is on its way through the air, from 0 to 1; 0 while it stands on the ground.
func swing(left: bool) -> float:
	var at: float = wrapf(phase - (0.0 if left else 0.5), 0.0, 1.0)
	return 0.0 if going < 0.35 or at < duty else (at - duty) / (1.0 - duty)


func _walk(speed: float, away: float, hurt: bool) -> float:
	var angle: float = absf(rad_to_deg(away))
	# Sideways and backwards full speed is slower.
	var full: float = FULL_SPEED * (lerpf(1.0, 0.88, angle / 90.0) if angle < 90.0 else lerpf(0.88, 0.75, angle / 90.0 - 1.0))
	var pace: float = speed / full
	run = smoothstep(0.66, 0.9, pace)
	sprint = smoothstep(1.08, 1.3, pace) * (1.0 - smoothstep(35.0, 60.0, angle))
	# Small steps are half standing still.
	var share: float = smoothstep(0.02, 0.1, pace) * lerpf(0.55, 1.0, smoothstep(0.1, 0.5, pace))
	var up: float = shares[State.STAND] + shares[State.GESTURE] * 0.0
	var low: float = shares[State.CROUCH]
	_put(&"Idle", up * (1.0 - share))
	_put(&"Kneel", low * (1.0 - share))
	_put(&"Prone", shares[State.PRONE])
	if share <= 0.0:
		return 0.0
	var left: bool = away >= 0.0
	_fan(WALK_FAN, angle, left, up * share * (1.0 - run))
	_fan(CROUCH_FAN, angle, left, low * share)
	var fast: float = up * share * run
	if hurt and angle < 60.0:
		_put(&"Limp", fast)
	else:
		_fan(RUN_FAN, angle, left, fast * (1.0 - sprint))
		_put(&"Sprint", fast * sprint)
	_finish(away)
	return share


func _crawl(speed: float, away: float) -> float:
	run = 0.0
	sprint = 0.0
	var share: float = smoothstep(0.05, 0.35, speed)
	var lying: float = shares[State.PRONE]
	_put(&"Idle", shares[State.STAND])
	_put(&"Kneel", shares[State.CROUCH])
	_put(&"Prone", lying * (1.0 - share))
	var sideways: bool = absf(sin(away)) > 0.8
	_put(&"CrawlL" if sideways else &"CrawlF", lying * share)
	hip_turn = 0.0
	return share


func _fan(fan: Array[Array], angle: float, left: bool, weight: float) -> void:
	if weight < SMALLEST:
		return
	for i: int in range(1, fan.size()):
		if angle <= fan[i][0] or i == fan.size() - 1:
			var part: float = smoothstep(fan[i - 1][0], fan[i][0], angle)
			_put(_sided(fan[i - 1][1], left), weight * (1.0 - part))
			_put(_sided(fan[i][1], left), weight * part)
			return


func _sided(move: StringName, left: bool) -> StringName:
	return (LEFT if left else RIGHT).get(move, move)


func _put(move: StringName, weight: float) -> void:
	if weight < SMALLEST:
		return
	_weights[move] = _weights.get(move, 0.0) + weight
	if STRIDES.has(move):
		var stride: Vector3 = STRIDES[move]
		_covered += Vector2.from_angle(deg_to_rad(stride.x)) * stride.y * weight
		_duty_sum += weight
		duty = lerpf(duty, stride.z, weight / _duty_sum)


func _add_once(move: StringName, weight: float) -> void:
	if weight >= SMALLEST:
		_weights[move] = _weights.get(move, 0.0) + weight


## The hips turn by what is missing between the way of the legs and the way of the soldier.
func _finish(away: float) -> void:
	if _covered.length_squared() > 0.001:
		hip_turn = wrapf(away - _covered.angle(), -PI, PI)


## Cycles per second.
func _rate(speed: float, away: float) -> float:
	var ground: float = shares[State.STAND] + shares[State.CROUCH] + shares[State.PRONE]
	var metres: float = _covered.length() / maxf(ground, 0.2)
	if metres < 0.05:
		return 0.0
	if state == State.PRONE:
		return clampf(speed / metres, 0.0, 1.8) * signf(cos(away - _covered.angle()) + 0.001)
	if state == State.AIR:
		return 0.35
	return clampf(speed / metres, 0.0, 2.6)


## Called by the animation tree.
func _process(_time: float, _seek: bool, _external: bool, test_only: bool) -> float:
	if test_only:
		return 1.0
	var sum: float = 0.0
	for move: StringName in _weights:
		sum += _weights[move]
	for move: StringName in _weights:
		var length: float = length_of(move)
		var at: float = phase
		if move == gesture and shares[State.GESTURE] > 0.0 or move == death and shares[State.DEAD] > 0.0:
			at = minf(_once, length)
		elif not STRIDES.has(move):
			at = fposmod(_clock, length)
		blend_animation(move, at, _step, false, false, _weights[move] / maxf(sum, 0.01))
	return 1.0
