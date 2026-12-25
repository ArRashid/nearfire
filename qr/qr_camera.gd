class_name QrCamera
extends Control
## Live camera view that reads QR codes. Frames never leave this device.

signal found(text: String)
signal failed(reason: String)

const START_TIMEOUT: float = 6.0
const WANTED: Vector2i = Vector2i(1280, 720)
const NO_CAMERA: String = "No camera is available. Choose a picture from the gallery."
const NO_PERMISSION: String = "Camera access is off. Allow it in the phone's app settings, " \
		+ "or choose a picture from the gallery."
const SHADER: String = """
shader_type canvas_item;
uniform sampler2D light : filter_linear;
uniform sampler2D tint : filter_linear;
uniform bool separate = true;
uniform float angle = 0.0;
uniform float view_aspect = 1.0;
uniform float image_aspect = 1.0;
void fragment() {
	// Turn the picture upright and fill the view, cutting off what does not fit.
	mat2 turn = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle)));
	vec2 reach = abs(turn[0]) * view_aspect + abs(turn[1]);
	float fit = min(image_aspect / reach.x, 1.0 / reach.y);
	vec2 at = turn * ((UV - 0.5) * vec2(view_aspect, 1.0)) * fit;
	at = at / vec2(image_aspect, 1.0) + 0.5;
	vec3 color = texture(light, at).rgb;
	if (separate) {
		vec2 c = texture(tint, at).rg - 0.5;
		color = color.rrr + vec3(1.402 * c.y, -0.344 * c.x - 0.714 * c.y, 1.772 * c.x);
	}
	COLOR = vec4(color, 1.0);
}
"""

var _feed: CameraFeed
var _light: CameraTexture = CameraTexture.new()
var _tint: CameraTexture = CameraTexture.new()
var _view: ColorRect = ColorRect.new()
var _material: ShaderMaterial = ShaderMaterial.new()
var _running: bool = false
var _task: int = -1
var _attempt: int = 0
var _result: String = ""
var _waited: float = 0.0
var _has_frame: bool = false


func _ready() -> void:
	clip_contents = true
	var shader: Shader = Shader.new()
	shader.code = SHADER
	_material.shader = shader
	_light.which_feed = CameraServer.FEED_Y_IMAGE
	_tint.which_feed = CameraServer.FEED_CBCR_IMAGE
	_view.material = _material
	_view.hide()
	add_child(_view)
	_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	get_tree().on_request_permissions_result.connect(_on_permission)
	CameraServer.camera_feeds_updated.connect(_find_feed)


func start() -> void:
	stop()
	_running = true
	_waited = 0.0
	_has_frame = false
	if OS.has_feature("android") and not OS.request_permission("CAMERA"):
		_running = false # Continues in _on_permission.
		return
	CameraServer.monitoring_feeds = true
	_find_feed()


func stop() -> void:
	_running = false
	_view.hide()
	_finish_task()
	if _feed:
		if _feed.frame_changed.is_connected(_on_frame):
			_feed.frame_changed.disconnect(_on_frame)
		_feed.feed_is_active = false
		_feed = null
		CameraServer.monitoring_feeds = false


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	if not _running:
		return
	# Not in _show_frame: the size can still change after a frame arrived.
	_material.set_shader_parameter("view_aspect", size.x / maxf(size.y, 1.0))
	if not _has_frame:
		_waited += delta
		if _waited > START_TIMEOUT:
			stop()
			failed.emit(NO_CAMERA)
			return
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		_finish_task()
		if _result:
			found.emit(_result)


func _on_permission(permission: String, granted: bool) -> void:
	if not permission.ends_with("CAMERA") or not is_visible_in_tree():
		return
	if granted:
		start()
	else:
		failed.emit(NO_PERMISSION)


func _find_feed() -> void:
	if not _running or _feed:
		return
	var feeds: Array[CameraFeed] = CameraServer.feeds()
	if feeds.is_empty():
		return # More may be reported later; _process gives up after a while.
	_feed = feeds[0]
	for feed: CameraFeed in feeds:
		if feed.get_position() == CameraFeed.FEED_BACK:
			_feed = feed
			break
	_choose_format()
	_light.camera_feed_id = _feed.get_id()
	_tint.camera_feed_id = _feed.get_id()
	_feed.frame_changed.connect(_on_frame)
	_feed.feed_is_active = true


## Sharp enough to read a code across a table, small enough to handle quickly.
func _choose_format() -> void:
	var best: int = -1
	var best_score: float = INF
	for i: int in _feed.formats.size():
		var format: Dictionary = _feed.formats[i]
		var score: float = absf(float(format["width"]) * float(format["height"]) - WANTED.x * WANTED.y)
		if not str(format.get("format", "")).begins_with("YUV"):
			score += 1e9
		if score < best_score:
			best_score = score
			best = i
	if best >= 0:
		_feed.set_format(best, {})


func _on_frame() -> void:
	if not _running:
		return
	_show_frame()
	if _task != -1:
		return # Still reading an earlier frame; skip this one.
	var image: Image = _light.get_image()
	if image == null or image.is_empty():
		return
	_attempt += 1
	var attempt: int = _attempt
	_result = ""
	_task = WorkerThreadPool.add_task(func() -> void: _result = QrDecoder.read_frame(image, attempt))


func _show_frame() -> void:
	_has_frame = true
	_view.show()
	_material.set_shader_parameter("light", _light)
	_material.set_shader_parameter("tint", _tint)
	_material.set_shader_parameter("separate", _feed.get_datatype() == CameraFeed.FEED_YCBCR_SEP)
	_material.set_shader_parameter("angle", _feed.feed_transform.get_rotation())
	_material.set_shader_parameter("image_aspect",
			float(_light.get_width()) / maxf(_light.get_height(), 1.0))


func _finish_task() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
