class_name BagPanel
extends PanelContainer
## Inventory: weapons with their attachments, the bag, and the ground to drop things on.
## It only sends requests. What it shows changes when the host has agreed.

signal closed

const WIDTH: float = 660.0

var _controller: LocalController
var _slots: Array[BagSlot] = []
var _selected: BagSlot
var _hint: Label


func _ready() -> void:
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL, 0.94), 10, 18.0))
	var column: MenuScreen = MenuScreen.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var top: HBoxContainer = column.add_row()
	var title: Label = column.add_label("BAG", false, top)
	title.theme_type_variation = &"TitleLabel"
	title.add_theme_font_size_override("font_size", 30)
	column.add_button("Close", func() -> void: closed.emit(), true, top, &"back") \
			.size_flags_horizontal = SIZE_SHRINK_END
	for gun: int in 3:
		var row: HBoxContainer = _add_slot_row(column)
		_add_slot(row, BagSlot.Kind.GUN, gun).size_flags_stretch_ratio = 1.7
		for part: int in Item.Part.size():
			_add_slot(row, BagSlot.Kind.PART, gun, part)
	var bag: HBoxContainer = _add_slot_row(column)
	for i: int in WeaponState.BAG_SIZE:
		_add_slot(bag, BagSlot.Kind.BAG, i)
	var supplies: HBoxContainer = _add_slot_row(column)
	_add_slot(supplies, BagSlot.Kind.MEDKIT, 0)
	_add_slot(supplies, BagSlot.Kind.GRENADE, 0)
	_add_slot(supplies, BagSlot.Kind.GROUND, 0).size_flags_stretch_ratio = 2.0
	_hint = column.add_label("")
	hide()


func open(controller: LocalController) -> void:
	_controller = controller
	if not controller.bag_changed.is_connected(refresh):
		controller.bag_changed.connect(refresh)
	_select(null)
	show()
	refresh()


func refresh() -> void:
	if not visible or _controller == null:
		return
	var weapons: WeaponState = _controller.weapons
	for slot: BagSlot in _slots:
		match slot.kind:
			BagSlot.Kind.GUN:
				var gun: int = weapons.slots[slot.index]
				var text: String = "Empty"
				if gun != WeaponState.EMPTY:
					var spare: String = "--" if slot.index == WeaponState.PISTOL_SLOT \
							else str(weapons.reserve.get(gun, 0))
					text = "%s%s\n%d / %s" % ["> " if weapons.slot == slot.index else "",
							Weapon.of(gun).title, weapons.magazines[slot.index], spare]
				slot.show_item(gun, text)
			BagSlot.Kind.PART:
				var on_gun: int = weapons.parts[slot.index].get(slot.part, WeaponState.EMPTY)
				slot.show_item(on_gun, Item.PART_NAMES[slot.part] if on_gun < 0 else Item.title(on_gun))
			BagSlot.Kind.BAG:
				var item: int = weapons.bag[slot.index] if slot.index < weapons.bag.size() \
						else WeaponState.EMPTY
				slot.show_item(item, "" if item < 0 else Item.title(item))
			BagSlot.Kind.MEDKIT:
				slot.show_item(Item.MEDKIT if weapons.medkits else WeaponState.EMPTY,
						"Medkits: %d" % weapons.medkits)
			BagSlot.Kind.GRENADE:
				slot.show_item(Weapon.Id.GRENADE if weapons.grenades else WeaponState.EMPTY,
						"Grenades: %d" % weapons.grenades)
			BagSlot.Kind.GROUND:
				slot.show_item(WeaponState.EMPTY, "Drop on the ground")


## The request that moves one place's content to another: [move, a, b], or [] when it
## makes no sense.
static func move_for(from: BagSlot, to: BagSlot) -> Array:
	var ground: bool = to.kind == BagSlot.Kind.GROUND
	match from.kind:
		BagSlot.Kind.GUN:
			if from.index == WeaponState.PISTOL_SLOT:
				return []
			if ground:
				return [WeaponState.Move.DROP_GUN, from.index, 0]
			if to.kind == BagSlot.Kind.GUN and to.index != WeaponState.PISTOL_SLOT:
				return [WeaponState.Move.SWAP, 0, 0]
		BagSlot.Kind.PART:
			if to.kind == BagSlot.Kind.BAG:
				return [WeaponState.Move.DETACH, from.index, from.part]
		BagSlot.Kind.BAG:
			if ground:
				return [WeaponState.Move.DROP_PART, from.index, 0]
			if to.kind == BagSlot.Kind.GUN and to.item != WeaponState.EMPTY \
					or to.kind == BagSlot.Kind.PART and to.part == Item.part(from.item):
				return [WeaponState.Move.ATTACH, from.index, to.index]
		BagSlot.Kind.MEDKIT:
			if ground:
				return [WeaponState.Move.DROP_MEDKIT, 0, 0]
		BagSlot.Kind.GRENADE:
			if ground:
				return [WeaponState.Move.DROP_GRENADE, 0, 0]
	return []


func _on_moved(from: BagSlot, to: BagSlot) -> void:
	var move: Array = move_for(from, to)
	_select(null)
	if move:
		Sfx.play(&"click")
		_controller.arrange(move[0], move[1], move[2])


func _on_tapped(slot: BagSlot) -> void:
	if _selected and _selected != slot and move_for(_selected, slot) != []:
		_on_moved(_selected, slot)
	elif _selected == slot and slot.kind == BagSlot.Kind.GUN:
		_controller.use_slot(slot.index)
		_select(null)
	else:
		_select(slot if slot.item != WeaponState.EMPTY else null)


func _select(slot: BagSlot) -> void:
	if _selected:
		_selected.set_selected(false)
	_selected = slot
	if not _controller.arena.mode.can_arrange:
		_hint.text = "In this mode the guns stay as they are."
		return
	if slot == null:
		_hint.text = "Drag things, or tap one and then its new place."
		return
	slot.set_selected(true)
	if slot.kind == BagSlot.Kind.GUN:
		_hint.text = "Tap again to hold it. Tap the ground to drop it." \
				if slot.index != WeaponState.PISTOL_SLOT else "Tap again to hold it."
	else:
		_hint.text = "%s: %s. Tap where it goes." % [Item.title(slot.item), Item.HINTS[slot.item]] \
				if Item.HINTS.has(slot.item) else "Tap the ground to drop one."


func _add_slot_row(column: MenuScreen) -> HBoxContainer:
	var row: HBoxContainer = column.add_row()
	row.add_theme_constant_override("separation", 6)
	return row


func _add_slot(row: HBoxContainer, kind: BagSlot.Kind, index: int, part: int = -1) -> BagSlot:
	var slot: BagSlot = BagSlot.new().setup(kind, index, part, UiTheme.TOUCH_HEIGHT + 4.0)
	slot.moved.connect(_on_moved)
	slot.tapped.connect(_on_tapped)
	row.add_child(slot)
	_slots.append(slot)
	return slot
