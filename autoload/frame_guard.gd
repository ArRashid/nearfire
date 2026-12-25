class_name FrameGuard
extends Node
## Lowers the resolution of the 3D picture while the device is too slow, and brings it back
## when there is time to spare. Text and buttons always stay sharp.

const LOWEST: float = 0.55
const STEP: float = 0.05
const CHECK_EVERY: float = 1.0
## Milliseconds per frame, for 60 frames a second.
const SLOW: float = 19.5
const FAST: float = 17.2
## Good seconds in a row before trying more again; doubles after every failed try.
const PATIENCE: int = 6

var _time: float = 0.0
var _frames: int = 0
var _good: int = 0
var _patience: int = PATIENCE
## Resolution behind a lens. Only a third of the screen is drawn then, and what is far away
## needs every pixel.
const LENS_SCALE: float = 1.0
## Set by ScopeView while the player looks through a lens.
static var through_lens: bool = false

## The scale to go back to, or 0 while there is no lens.
var _outside: float = 0.0
var _lens_scale: float = LENS_SCALE
## The same patience, counted over all looks through a lens together.
var _lens_good: int = 0
var _lens_patience: int = PATIENCE
var _lens_tried_more: bool = false
## The last change was upwards.
var _tried_more: bool = false


func _ready() -> void:
	# New settings also count behind the lens.
	Settings.changed.connect(func() -> void: _outside = 0.0)


func _process(delta: float) -> void:
	if through_lens != (_outside > 0.0):
		_change_lens()
	_time += delta
	_frames += 1
	if _time < CHECK_EVERY:
		return
	var average: float = _time / _frames * 1000.0
	_time = 0.0
	_frames = 0
	if Settings.auto_quality and Flow.in_match():
		judge(average)


func _change_lens() -> void:
	var root: Window = get_tree().root
	if through_lens:
		_outside = root.scaling_3d_scale
		root.scaling_3d_scale = maxf(_outside, _lens_scale)
	else:
		root.scaling_3d_scale = _outside
		_outside = 0.0
	_time = 0.0
	_frames = 0


## Average is milliseconds per frame during the last second.
func judge(average: float) -> void:
	var root: Window = get_tree().root
	var best: float = Settings.RENDER_SCALE[Settings.quality]
	if _outside > 0.0:
		_judge_lens(average)
		root.scaling_3d_scale = maxf(_lens_scale, _outside)
		return
	if average > SLOW and average < 200.0: # Longer ones are loading, not drawing.
		if _tried_more:
			_tried_more = false
			_patience = mini(_patience * 2, 60)
		_good = 0
		root.scaling_3d_scale = maxf(root.scaling_3d_scale - STEP, minf(LOWEST, best))
	elif average < FAST:
		_good += 1
		if _good >= _patience and root.scaling_3d_scale < best:
			_good = 0
			_tried_more = true
			root.scaling_3d_scale = minf(root.scaling_3d_scale + STEP, best)


## The result is remembered for the next look through a lens.
func _judge_lens(average: float) -> void:
	if average > SLOW and average < 200.0:
		if _lens_tried_more:
			_lens_patience = mini(_lens_patience * 2, 60)
		_lens_tried_more = false
		_lens_good = 0
		_lens_scale = maxf(_lens_scale - STEP * 2.0, LOWEST)
	elif average < FAST and _lens_scale < LENS_SCALE:
		_lens_good += 1
		if _lens_good >= _lens_patience:
			_lens_good = 0
			_lens_tried_more = true
			_lens_scale = minf(_lens_scale + STEP, LENS_SCALE)
