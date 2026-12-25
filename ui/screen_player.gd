class_name ScreenPlayer
extends MenuScreen
## Name, soldier, uniform, weapon paint and colour. The soldier in the background shows the
## choice at once; everybody in a match sees it too.

signal look_changed(look: PlayerLook)

var _name: LineEdit
var _pickers: Dictionary[StringName, Callable] = {}


func _ready() -> void:
	add_title("PLAYER")
	_name = LineEdit.new()
	_name.max_length = NetConfig.MAX_NAME_LENGTH
	_name.size_flags_horizontal = SIZE_EXPAND_FILL
	var row: HBoxContainer = add_row()
	add_label("Name", false, row)
	row.add_child(_name)
	_add_picker("Soldier", &"body", PlayerLook.BODY_TITLES)
	_add_picker("Uniform", &"uniform", _titles(PlayerLook.UNIFORMS))
	_add_picker("Weapon", &"finish", _titles(PlayerLook.FINISHES))
	_add_picker("Colour", &"color", PlayerLook.COLOR_TITLES)
	add_label("Drag the soldier to turn around.")
	var buttons: HBoxContainer = add_row()
	add_button("Random", _on_random, false, buttons)
	add_button("Save", back, true, buttons, &"confirm")


func enter() -> void:
	_name.text = Settings.player_name
	_show()


func back() -> void:
	Settings.player_name = NetConfig.clean_name(_name.text)
	Settings.save()
	super.back()


func _titles(list: Array[Array]) -> Array[String]:
	var titles: Array[String] = []
	for entry: Array in list:
		titles.append(entry[0])
	return titles


func _add_picker(text: String, part: StringName, options: Array[String]) -> void:
	_pickers[part] = add_picker(text, options, Settings.look().get(part), func(index: int) -> void:
		var look: PlayerLook = Settings.look()
		look.set(part, index)
		Settings.look_row = look.to_row()
		look_changed.emit(look))


func _on_random() -> void:
	Settings.look_row = PackedInt32Array([randi() % PlayerLook.BODIES.size(), randi() % PlayerLook.UNIFORMS.size(),
			randi() % PlayerLook.FINISHES.size(), randi() % PlayerLook.COLORS.size()])
	_show()


func _show() -> void:
	var look: PlayerLook = Settings.look()
	for part: StringName in _pickers:
		_pickers[part].call(look.get(part))
	look_changed.emit(look)
