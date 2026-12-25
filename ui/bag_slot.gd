class_name BagSlot
extends PanelContainer
## One place in the bag screen. Drag it onto another place, or tap it and tap where it goes.

## Asks the BagPanel to move the content of one place to another.
signal moved(from: BagSlot, to: BagSlot)
signal tapped(place: BagSlot)

enum Kind { GUN, PART, BAG, MEDKIT, GRENADE, GROUND }

var kind: Kind
## Weapon slot for GUN and PART, position for BAG.
var index: int = 0
## Item.Part for PART.
var part: int = -1
var item: int = WeaponState.EMPTY

var _text: Label = Label.new()


func setup(new_kind: Kind, new_index: int, new_part: int, height: float) -> BagSlot:
	kind = new_kind
	index = new_index
	part = new_part
	custom_minimum_size.y = height
	size_flags_horizontal = SIZE_EXPAND_FILL
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 18)
	_text.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_text)
	set_selected(false)
	return self


func show_item(new_item: int, text: String) -> void:
	item = new_item
	_text.text = text
	_text.modulate.a = 1.0 if item != WeaponState.EMPTY or kind == Kind.GROUND else 0.45


func set_selected(yes: bool) -> void:
	var style: StyleBoxFlat = UiTheme.box(Color(UiTheme.ACCENT, 0.35) if yes else UiTheme.ROW, 8, 6.0)
	style.set_border_width_all(2)
	style.border_color = UiTheme.ACCENT if yes else Color(1.0, 1.0, 1.0, 0.18)
	add_theme_stylebox_override("panel", style)


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed \
			and not get_viewport().gui_is_dragging():
		tapped.emit(self)


func _get_drag_data(_at: Vector2) -> Variant:
	if item == WeaponState.EMPTY or kind == Kind.GROUND:
		return null
	var ghost: Label = Label.new()
	ghost.theme = UiTheme.get_theme()
	ghost.text = _text.text
	ghost.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.ACCENT, 8, 10.0))
	set_drag_preview(ghost)
	return self


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is BagSlot and data != self and BagPanel.move_for(data, self) != []


func _drop_data(_at: Vector2, data: Variant) -> void:
	moved.emit(data, self)
