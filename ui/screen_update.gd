class_name ScreenUpdate
extends MenuScreen
## Looks for a newer version, downloads it and starts the installation.

var _status: Label
var _notes: Label
var _bar: ProgressBar = ProgressBar.new()
var _main: Button
var _browser: Button


func _ready() -> void:
	add_title("UPDATE")
	_status = add_label("", false)
	_notes = add_label("", true, add_list())
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8.0
	_bar.add_theme_stylebox_override("background", UiTheme.box(UiTheme.HUD_LINE, 4, 0.0))
	_bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.ACCENT, 4, 0.0))
	add_child(_bar)
	# Some phones refuse a file that comes from a game, but take the same one from the browser.
	_browser = add_button("Phone says invalid? Use the browser", func() -> void: OS.shell_open(Flow.updater.release.url))
	var row: HBoxContainer = add_row()
	add_button("Back", back, false, row, &"back").size_flags_stretch_ratio = 0.6
	_main = add_button("", _on_main_pressed, true, row, &"confirm")
	Flow.updater.changed.connect(_refresh)


func enter() -> void:
	if Flow.updater.state in [Updater.State.IDLE, Updater.State.CURRENT, Updater.State.FAILED]:
		Flow.updater.check(true)
	_refresh()


func _process(_delta: float) -> void:
	if is_visible_in_tree() and Flow.updater.state == Updater.State.DOWNLOADING:
		_bar.value = Flow.updater.progress()
		_status.text = "Downloading: %d of %d MB" % [roundi(_bar.value * _megabytes()), _megabytes()]


func _on_main_pressed() -> void:
	match Flow.updater.state:
		Updater.State.AVAILABLE:
			Flow.updater.download()
		Updater.State.DOWNLOADING:
			Flow.updater.cancel()
		Updater.State.READY:
			Flow.updater.install()
		Updater.State.FAILED when Flow.updater.release:
			Flow.updater.download()
		_:
			Flow.updater.check(true)


func _refresh() -> void:
	var updater: Updater = Flow.updater
	var release: ReleaseInfo = updater.release
	var texts: Dictionary[Updater.State, Array] = {
		Updater.State.IDLE: ["", "Check now"],
		Updater.State.CHECKING: ["Asking GitHub...", "Check now"],
		Updater.State.CURRENT: ["You have the newest version, %s." % Updater.own_version(), "Check again"],
		Updater.State.AVAILABLE: ["", "Download"],
		Updater.State.DOWNLOADING: ["Downloading...", "Stop"],
		Updater.State.TESTING: ["Checking the file...", "Install"],
		Updater.State.READY: ["Ready. Android asks before it installs.\nYour settings stay.", "Install"],
		Updater.State.FAILED: [updater.problem, "Try again"],
	}
	_status.text = texts[updater.state][0]
	_main.text = texts[updater.state][1]
	if updater.state == Updater.State.AVAILABLE:
		_status.text = "Version %s is here (%d MB). You have %s." % [release.version, _megabytes(), Updater.own_version()]
	elif updater.state == Updater.State.READY and updater.problem:
		_status.text = updater.problem
	_main.disabled = updater.state in [Updater.State.CHECKING, Updater.State.TESTING]
	_browser.visible = release != null and updater.state in [Updater.State.READY, Updater.State.FAILED]
	_bar.visible = updater.state in [Updater.State.DOWNLOADING, Updater.State.TESTING]
	_notes.text = release.notes if release and updater.state != Updater.State.CURRENT else ""


func _megabytes() -> int:
	return ceili(Flow.updater.release.size / 1048576.0)
