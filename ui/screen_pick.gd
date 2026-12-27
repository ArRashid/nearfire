class_name ScreenPick
extends MenuScreen
## Base of the pages where one of several cards is chosen. A tap chooses and goes back.
## They open from Solo and from the lobby, and return there without touching the session.

const GAP: int = 14
## A finger may move this far, in pixels of the interface, before a tap becomes scrolling.
const TAP_SLACK: int = 14

## The screen to return to; Menu sets it.
var from: StringName = &"home"

var _grid: GridContainer = GridContainer.new()
var _scroll: ScrollContainer = ScrollContainer.new()


func _build(title_text: String) -> void:
	var row: HBoxContainer = add_row()
	var title: Label = add_title(title_text)
	title.reparent(row)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	var button: Button = add_button("Back", back, false, row, &"back")
	button.size_flags_horizontal = SIZE_SHRINK_END
	button.custom_minimum_size.x = 150.0
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = TAP_SLACK
	add_child(_scroll)
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.size_flags_vertical = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(_grid)


func enter() -> void:
	clear(_grid)
	_fill()
	_scroll.scroll_vertical = 0


func back() -> void:
	navigate.emit(from)


func cards() -> Array[MapCard]:
	var found: Array[MapCard] = []
	found.assign(_grid.get_children())
	return found


## Adds the cards.
func _fill() -> void:
	pass


func _add_card(height: float, chosen: bool, on_pick: Callable) -> MapCard:
	var card: MapCard = MapCard.new()
	card.custom_minimum_size.y = height
	card.mark("Chosen" if chosen else "", chosen)
	card.pressed.connect(func() -> void:
		Sfx.play(&"confirm")
		on_pick.call()
		back())
	_grid.add_child(card)
	return card
