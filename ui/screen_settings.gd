class_name ScreenSettings
extends MenuScreen
## Used by the main menu and by the in-match pause panel.

const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High"]
const SCREEN_NAMES: Array[String] = ["Landscape", "Portrait", "Automatic"]
const GYRO_NAMES: Array[String] = ["Off", "While aiming", "Always"]
const YES_NO: Array[String] = ["Off", "On"]
const PAGES: Array[String] = ["Game", "Controls", "Display", "Credits"]
const CREDITS: Array[String] = [
	"Soldiers and moves: Microsoft Rocketbox, MIT licence (text below).",
	"Moves: 100STYLE by Ian Mason, Sebastian Starke and Taku Komura, CC BY 4.0 " \
			+ "(creativecommons.org/licenses/by/4.0), doi.org/10.1145/3522618; adapted to our soldiers.",
	"Moves: Quaternius and Mesh2Motion, CC0.",
	"Button pictures: FPS Shooter HUD by Ali Hamieh; hand and grenade by Lorc, backpack, lungs and " \
			+ "first aid kit by Delapouite (game-icons.net). CC BY 3.0 (creativecommons.org/licenses/by/3.0), "
			+ "cut out and recoloured.",
	"Letters: Barlow by the Barlow Project Authors, SIL Open Font License (text below).",
	"Models, surfaces and skies: Poly Haven and artists of OpenGameArt, CC0.",
	"Sounds: Ben Jaszczak and artists of OpenGameArt, CC0. Menu: Kenney, CC0.",
]
const LOW: float = Settings.SENSITIVITY_MIN
const HIGH: float = Settings.SENSITIVITY_MAX

var _pages: Array[MenuScreen] = []
var _tabs: Array[Button] = []


func _ready() -> void:
	add_title("SETTINGS")
	var row: HBoxContainer = add_row()
	for i: int in PAGES.size():
		_tabs.append(add_button(PAGES[i], _open_page.bind(i), false, row))
		_pages.append(MenuScreen.new())
		add_child(_pages[i])
	_fill_game(_pages[0])
	_fill_controls(_pages[1])
	_fill_display(_pages[2])
	_fill_credits(_pages[3])
	_open_page(0)
	add_gap()
	add_button("Save", back, true, self, &"confirm")


func back() -> void:
	Settings.save()
	Settings.apply()
	super.back()


func _fill_game(page: MenuScreen) -> void:
	page.add_choice("Camera", ["First person", "Third person"], int(Settings.third_person),
			func(index: int) -> void: Settings.third_person = index == 1)
	_add_switch(page, "Auto pickup", &"auto_pickup")
	_add_switch(page, "Auto reload", &"auto_reload")
	_add_switch(page, "Aim help", &"aim_help")
	if Updater.is_offered():
		_add_switch(page, "Look for updates", &"look_for_updates")
		page.add_button("Check now", func() -> void:
			Settings.save()
			navigate.emit(&"update"), false, page.get_child(-1)).visible = not Flow.in_match()


func _fill_controls(page: MenuScreen) -> void:
	page.add_button("Customize controls", _customize, true)
	_add_slider(page, "Move speed", &"move_sensitivity", 0.5, 2.0)
	_add_slider(page, "Look speed", &"sensitivity", LOW, HIGH)
	_add_slider(page, "Aim speed", &"aim_sensitivity", LOW, HIGH)
	_add_switch(page, "Hold to aim", &"hold_to_aim")
	page.add_choice("Gyroscope", GYRO_NAMES, Settings.gyro,
			func(index: int) -> void: Settings.gyro = index)
	_add_slider(page, "Gyro speed", &"gyro_speed", LOW, HIGH)


func _customize() -> void:
	var editor: LayoutEditor = LayoutEditor.open(self)
	var panel: Node = get_parent()
	while panel and not panel is PanelContainer:
		panel = panel.get_parent()
	if panel: # Out of sight, so only the game shows behind the controls.
		panel.modulate.a = 0.0
		editor.closed.connect(func() -> void: panel.modulate.a = 1.0)


func _fill_display(page: MenuScreen) -> void:
	page.add_choice("Graphics", QUALITY_NAMES, Settings.quality,
			func(index: int) -> void: Settings.quality = index)
	page.add_choice("Screen", SCREEN_NAMES, Settings.screen,
			func(index: int) -> void: Settings.screen = index)
	_add_switch(page, "Adapt to the device", &"auto_quality")
	_add_switch(page, "Show speed", &"show_speed")
	_add_slider(page, "Volume", &"volume", 0.0, 1.0)
	_add_slider(page, "Game sounds", &"effects_volume", 0.0, 1.0)


## The licences of the soldiers and their moves demand to be shown.
func _fill_credits(page: MenuScreen) -> void:
	page.size_flags_vertical = SIZE_EXPAND_FILL
	page.size_flags_stretch_ratio = 50.0 # The gap above the button needs no room here.
	var list: VBoxContainer = page.add_list()
	page.add_label("Nearfire %s. Free software, GPL 3.0 or later: github.com/%s" % [Updater.own_version(), ReleaseInfo.REPOSITORY], false, list)
	for text: String in CREDITS:
		page.add_label(text, true, list)
	for file: String in ["soldiers/LICENSE.txt", "fonts/OFL.txt"]:
		page.add_label(FileAccess.get_file_as_string("res://assets/" + file), true, list)


func _open_page(index: int) -> void:
	for i: int in _pages.size():
		_pages[i].visible = i == index
		_tabs[i].theme_type_variation = &"PrimaryButton" if i == index else &""


func _add_switch(page: MenuScreen, text: String, setting: StringName) -> void:
	page.add_choice(text, YES_NO, int(Settings.get(setting) as bool),
			func(index: int) -> void: Settings.set(setting, index == 1))


func _add_slider(page: MenuScreen, text: String, setting: StringName, low: float, high: float) -> void:
	var row: HBoxContainer = page.add_row()
	page.add_label(text, false, row)
	var slider: HSlider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = Settings.get(setting)
	slider.custom_minimum_size.y = UiTheme.TOUCH_HEIGHT * 0.75
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.value_changed.connect(func(value: float) -> void: Settings.set(setting, value))
	row.add_child(slider)
