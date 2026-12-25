class_name MenuScreen
extends VBoxContainer
## Base for menu screens: a title plus small builders for touch-sized controls.

## Ask the owner to show another screen, or go back when the name is empty.
signal navigate(screen: StringName)
signal message(text: String)

const BOT_LEVELS: Array[String] = ["Easy", "Normal", "Hard"]


## Called every time the screen becomes visible.
func enter() -> void:
	pass


## Called when leaving with the back button. Clean up sessions here.
func back() -> void:
	navigate.emit(&"home")


func add_title(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = &"TitleLabel"
	add_child(label)
	return label


func add_label(text: String, muted: bool = true, parent: Node = self) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	if muted:
		label.theme_type_variation = &"MutedLabel"
	parent.add_child(label)
	return label


func add_button(text: String, action: Callable, primary: bool = false, parent: Node = self,
		sound: StringName = &"click") -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size.y = UiTheme.TOUCH_HEIGHT
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	button.pressed.connect(Sfx.play.bind(sound))
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func add_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	add_child(row)
	return row


func add_gap() -> void:
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(spacer)


func add_list() -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	return list


## "Label   -  3  +" control. on_change receives the new value.
func add_stepper(text: String, value: int, low: int, high: int, on_change: Callable) -> HBoxContainer:
	var row: HBoxContainer = add_row()
	add_label(text, false, row)
	var number: Label = Label.new()
	number.custom_minimum_size.x = 48.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.text = str(value)
	var step: Callable = func(amount: int) -> void:
		number.text = str(clampi(int(number.text) + amount, low, high))
		on_change.call(int(number.text))
	for amount: int in [-1, 1]:
		var button: Button = add_button("-" if amount < 0 else "+", step.bind(amount), false, row)
		button.size_flags_horizontal = SIZE_SHRINK_END
		button.custom_minimum_size.x = UiTheme.TOUCH_HEIGHT
		if amount < 0:
			row.add_child(number)
	row.set_meta(&"number", number)
	return row


## One row with a button that cycles through the options.
func add_choice(text: String, options: Array[String], selected: int,
		on_pick: Callable) -> HBoxContainer:
	var row: HBoxContainer = add_row()
	add_label(text, false, row)
	# One button that cycles is easier to hit on a phone than a drop-down list.
	var button: Button = add_button(options[selected], func() -> void: pass, false, row)
	button.pressed.connect(func() -> void:
		var next: int = (options.find(button.text) + 1) % options.size()
		button.text = options[next]
		on_pick.call(next))
	return row


static func clear(list: Node) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()


## "Label   <  Olive  >" control. Returns a function that shows another option.
func add_picker(text: String, options: Array[String], selected: int, on_pick: Callable) -> Callable:
	var row: HBoxContainer = add_row()
	row.add_theme_constant_override("separation", 6)
	add_label(text, false, row).size_flags_stretch_ratio = 0.7
	var shown: Label = Label.new()
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.size_flags_horizontal = SIZE_EXPAND_FILL
	shown.text = options[selected]
	for way: int in [-1, 1]:
		var button: Button = add_button("<" if way < 0 else ">", func() -> void:
			var next: int = posmod(options.find(shown.text) + way, options.size())
			shown.text = options[next]
			on_pick.call(next), false, row)
		button.add_theme_font_override("font", ThemeDB.fallback_font)
		button.add_theme_font_size_override("font_size", 32)
		button.size_flags_horizontal = SIZE_SHRINK_END
		button.custom_minimum_size = Vector2.ONE * UiTheme.TOUCH_HEIGHT
		if way < 0:
			row.add_child(shown)
	return func(index: int) -> void: shown.text = options[index]


## Mode and map, and the rules in words. Compact puts both in one row without the rules.
## on_pick runs after the choice was saved.
func add_match_choice(on_pick: Callable = func() -> void: pass, compact: bool = false) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	add_child(box)
	var mode: Button
	var map: Button
	var rules: Label = Label.new()
	rules.theme_type_variation = &"MutedLabel"
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules.visible = not compact
	var row: HBoxContainer = HBoxContainer.new()
	box.add_child(row)
	if not compact:
		add_label("Mode", false, row)
	mode = add_button("", func() -> void: pass, false, row)
	if not compact:
		row = HBoxContainer.new()
		box.add_child(row)
		add_label("Map", false, row)
	map = add_button("", func() -> void: pass, false, row)
	box.add_child(rules)
	var show_choice: Callable = func() -> void:
		mode.text = GameModes.create(Settings.game_mode).title
		map.text = GameMaps.title(Settings.game_map)
		rules.text = "%s\n%s: %s." % [GameModes.create(Settings.game_mode).description(),
				GameMaps.title(Settings.game_map), GameMaps.description(Settings.game_map)]
	var picked: Callable = func() -> void:
		Settings.save()
		show_choice.call()
		on_pick.call()
	mode.pressed.connect(func() -> void:
		var ids: Array[StringName] = GameModes.ids()
		Settings.game_mode = ids[(ids.find(Settings.game_mode) + 1) % ids.size()]
		Settings.game_map = GameMaps.for_mode(Settings.game_mode)[0]
		picked.call())
	map.pressed.connect(func() -> void:
		var ids: Array[StringName] = GameMaps.for_mode(Settings.game_mode)
		Settings.game_map = ids[(ids.find(Settings.game_map) + 1) % ids.size()]
		picked.call())
	# Another screen may have changed the choice since.
	visibility_changed.connect(show_choice)
	show_choice.call()
	return box


func add_bot_level() -> HBoxContainer:
	var row: HBoxContainer = add_choice("Bot level", BOT_LEVELS, Settings.bot_level,
			func(index: int) -> void:
				Settings.bot_level = index
				Settings.save())
	var button: Button = row.get_child(1)
	visibility_changed.connect(func() -> void: button.text = BOT_LEVELS[Settings.bot_level])
	return row
