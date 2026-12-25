class_name ScreenHome
extends MenuScreen

var _update: Button
var _hint: Label


func _ready() -> void:
	var logo: TextureRect = TextureRect.new()
	logo.texture = LoadingScreen.LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.custom_minimum_size.y = 68.0
	add_child(logo)
	add_label("No internet. No mercy.").add_theme_color_override("font_color", UiTheme.ACCENT)
	_hint = add_label("Fight friends nearby on the same Wi-Fi or hotspot.")
	add_gap()
	_update = add_button("", func() -> void: navigate.emit(&"update"), true)
	add_button("Play solo", func() -> void: navigate.emit(&"solo"), true)
	add_button("Host a match", _host)
	add_button("Join nearby", func() -> void: navigate.emit(&"join"))
	var row: HBoxContainer = add_row()
	add_button("Player", func() -> void: navigate.emit(&"player"), false, row)
	add_button("Settings", func() -> void: navigate.emit(&"settings"), false, row)
	Flow.updater.changed.connect(_show_update)
	add_button("Quit", func() -> void: get_tree().quit())


func enter() -> void:
	Flow.updater.check_if_due()
	_show_update()


func _show_update() -> void:
	_update.visible = Flow.updater.state in [Updater.State.AVAILABLE, Updater.State.DOWNLOADING,
			Updater.State.TESTING, Updater.State.READY]
	_hint.visible = not _update.visible # Its place is needed.
	if _update.visible:
		_update.text = "Update to %s" % Flow.updater.release.version


func back() -> void:
	get_tree().quit()


func _host() -> void:
	var error: Error = Flow.host()
	if error == OK:
		navigate.emit(&"lobby")
	else:
		message.emit("Could not host: port %d is already in use." % NetConfig.GAME_PORT)
