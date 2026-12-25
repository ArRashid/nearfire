class_name ControlInspector
extends PanelContainer
## Look and feel of the selected control.

## A slider is still moving when done is false.
signal changed(done: bool)
signal resize_wanted(size: float)
signal hide_wanted

const COLORS: Array[Color] = [
	Color.WHITE, Color("36a9ff"), Color("3ddc84"), Color("ffc53d"), Color("ff8a3d"),
	Color("ff5a4f"), Color("ff7ac3"), Color("b47bff"),
]
const SHAPES: Array[String] = ["Circle", "Rounded", "Square", "Hexagon"]
const WIDTH: float = 350.0

var _item: ControlItem
var _layout: ControlLayout
var _title: Label
var _size: HSlider
var _opacity: HSlider
var _sensitivity: HSlider
var _hue: HSlider
var _shape: Button
var _shape_row: HBoxContainer
var _loading: bool = false


func _ready() -> void:
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 10, 16.0))
	var column: MenuScreen = MenuScreen.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	_title = column.add_label("", false)
	_title.add_theme_font_size_override("font_size", 28)
	_size = _add_slider(column, "Size", ControlItem.SIZE_MIN, ControlItem.SIZE_MAX, 2.0,
			func(value: float) -> void: resize_wanted.emit(value))
	_opacity = _add_slider(column, "Opacity", ControlItem.OPACITY_MIN, 1.0, 0.05,
			func(value: float) -> void: _item.opacity = value)
	_sensitivity = _add_slider(column, "Speed", 0.0, ControlItem.SENSITIVITY_MAX, 0.05,
			func(value: float) -> void: _item.sensitivity = value)
	_hue = _add_slider(column, "Hue", 0.0, 1.0, 0.01,
			func(value: float) -> void: _item.color = Color.from_hsv(value, 0.7, 1.0))
	var swatches: HBoxContainer = column.add_row()
	swatches.add_theme_constant_override("separation", 4)
	for color: Color in COLORS:
		swatches.add_child(_make_swatch(color))
	_shape_row = column.add_choice("Shape", SHAPES, 0, func(index: int) -> void:
		_item.shape = index as ControlItem.Shape
		changed.emit(true))
	_shape = _shape_row.get_child(1)
	var row: HBoxContainer = column.add_row()
	column.add_button("Same for all", _copy_to_all, false, row)
	column.add_button("Hide", hide_wanted.emit, false, row).size_flags_stretch_ratio = 0.5
	# Wrapping labels report a great height before their first layout.
	for label: Label in find_children("*", "Label", true, false):
		label.autowrap_mode = TextServer.AUTOWRAP_OFF


func show_item(id: StringName, layout: ControlLayout) -> void:
	_layout = layout
	_item = layout.items[id]
	_title.text = ControlCatalog.TITLES[id]
	_shape_row.visible = id != ControlCatalog.JOYSTICK
	read_item()


func read_item() -> void:
	_loading = true
	_size.value = _item.size
	_opacity.value = _item.opacity
	_sensitivity.value = _item.sensitivity
	_hue.value = _item.color.h
	_shape.text = SHAPES[_item.shape]
	_loading = false


func _copy_to_all() -> void:
	for item: ControlItem in _layout.items.values():
		item.opacity = _item.opacity
		item.color = _item.color
		item.shape = _item.shape
	changed.emit(true)


func _make_swatch(color: Color) -> Button:
	var swatch: Button = Button.new()
	swatch.custom_minimum_size = Vector2(34.0, 48.0)
	swatch.size_flags_horizontal = SIZE_EXPAND_FILL
	swatch.focus_mode = FOCUS_NONE
	for state: String in ["normal", "hover", "pressed"]:
		swatch.add_theme_stylebox_override(state, UiTheme.box(color, 8, 0.0))
	swatch.pressed.connect(func() -> void:
		_item.color = color
		read_item()
		changed.emit(true))
	return swatch


func _add_slider(column: MenuScreen, text: String, low: float, high: float, step: float,
		apply: Callable) -> HSlider:
	var row: HBoxContainer = column.add_row()
	var label: Label = column.add_label(text, false, row)
	label.add_theme_font_size_override("font_size", 20)
	label.size_flags_stretch_ratio = 0.5
	var slider: HSlider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size.y = 44.0
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.focus_mode = FOCUS_NONE
	slider.value_changed.connect(func(value: float) -> void:
		if not _loading:
			apply.call(value)
			changed.emit(false))
	slider.drag_ended.connect(func(_changed: bool) -> void: changed.emit(true))
	row.add_child(slider)
	return slider
