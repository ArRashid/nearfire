class_name ScreenScan
extends MenuScreen
## Join by QR code: live camera, or a picture from the gallery.

const HINT: String = "Point the camera at the host's QR code."

var _camera: QrCamera = QrCamera.new()
var _status: Label
var _gallery: Button
var _task: int = -1
var _still_text: String = ""


func _ready() -> void:
	add_title("SCAN QR")
	var frame: PanelContainer = PanelContainer.new()
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", UiTheme.box(Color.BLACK, 6, 3.0))
	add_child(frame)
	frame.add_child(_camera)
	_status = add_label(HINT)
	var row: HBoxContainer = add_row()
	add_button("Back", back, false, row, &"back").size_flags_stretch_ratio = 0.5
	_gallery = add_button("From gallery", pick_picture, true, row)
	_camera.found.connect(use_code)
	_camera.failed.connect(func(reason: String) -> void: _status.text = reason)
	visibility_changed.connect(func() -> void:
		if not visible:
			_camera.stop())


func enter() -> void:
	_status.text = HINT
	_camera.start()


func back() -> void:
	navigate.emit(&"join")


func pick_picture() -> void:
	_camera.stop()
	_gallery.disabled = true
	_status.text = "Choose a picture of the QR code."
	QrDevice.pick_image(read_picture)


func read_picture(image: Image, error: String) -> void:
	_gallery.disabled = false
	if not is_visible_in_tree():
		return
	if image == null:
		_camera.start()
		_status.text = error if error else HINT
		return
	_status.text = "Reading the picture..."
	_gallery.disabled = true
	_task = WorkerThreadPool.add_task(func() -> void: _still_text = QrDecoder.read_still(image))


func _process(_delta: float) -> void:
	if _task == -1 or not WorkerThreadPool.is_task_completed(_task):
		return
	_finish_task()
	_gallery.disabled = false
	if not is_visible_in_tree():
		return
	if _still_text.is_empty() or not use_code(_still_text):
		_camera.start()
		if _still_text.is_empty():
			_status.text = "No QR code found in that picture. Try another one."


func _exit_tree() -> void:
	_finish_task()


func _finish_task() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Returns false when the code does not lead to a game.
func use_code(text: String) -> bool:
	var link: JoinLink = JoinLink.parse(text)
	if link == null:
		_status.text = "This QR code is not from Nearfire."
		return false
	if link.protocol != NetConfig.PROTOCOL:
		_status.text = "The host has another game version. Install the same version on both devices."
		return false
	Sfx.play(&"confirm")
	Net.join_any(link.ordered_for(LanScanner.local_addresses()), Settings.player_name, link.port)
	navigate.emit(&"join")
	return true
