class_name ControlCatalog
## Every touch control: name, icon and place in the ready-made layouts.
## To add a control, add it here and handle its id in LocalController.

const JOYSTICK: StringName = &"joystick"
const FIRE: StringName = &"fire"
const FIRE_LEFT: StringName = &"fire_left"
const INTERACT: StringName = &"interact"
## Aim over the shoulder, without the sights. An extra: the ready-made layouts leave it out.
const SHOULDER_AIM: StringName = &"aim"
const COMPACT: float = 0.88
const PRESETS: Array[String] = ["Classic", "Claw", "Compact"]

const TITLES: Dictionary[StringName, String] = {
	JOYSTICK: "Joystick", FIRE: "Fire", FIRE_LEFT: "Left fire", &"aim": "Shoulder aim", &"scope": "Aim",
	&"jump": "Jump", &"crouch": "Crouch", &"prone": "Prone", &"sprint": "Sprint",
	&"reload": "Reload", &"swap": "Weapons", &"grenade": "Grenade", &"heal": "Heal",
	&"breath": "Hold breath", INTERACT: "Interact", &"bag": "Bag", &"view": "View",
}
const ICONS: Dictionary[StringName, Texture2D] = {
	FIRE: preload("res://assets/touch/icon_fire.png"),
	FIRE_LEFT: preload("res://assets/touch/icon_fire.png"),
	&"aim": preload("res://assets/touch/icon_shoulder.png"),
	&"scope": preload("res://assets/touch/icon_scope.png"),
	&"jump": preload("res://assets/touch/icon_jump.png"),
	&"crouch": preload("res://assets/touch/icon_crouch.png"),
	&"prone": preload("res://assets/touch/icon_prone.png"),
	&"sprint": preload("res://assets/touch/icon_sprint.png"),
	&"reload": preload("res://assets/touch/icon_reload.png"),
	&"swap": preload("res://assets/touch/icon_weapons.png"),
	&"grenade": preload("res://assets/touch/icon_grenade.png"),
	&"heal": preload("res://assets/touch/icon_medkit.png"),
	&"breath": preload("res://assets/touch/icon_breath.png"),
	INTERACT: preload("res://assets/touch/icon_hand.png"),
	&"bag": preload("res://assets/touch/icon_bag.png"),
	&"view": preload("res://assets/touch/icon_view.png"),
}

## id: [anchor, offset from it, size]
const CLASSIC: Dictionary[StringName, Array] = {
	JOYSTICK: [Vector2(0, 1), Vector2(150, -150), 180.0],
	FIRE: [Vector2(1, 1), Vector2(-115, -175), 150.0],
	FIRE_LEFT: [Vector2(0, 1), Vector2(50, -365), 100.0],
	&"aim": [Vector2(1, 1), Vector2(-118, -310), 84.0],
	&"scope": [Vector2(1, 1), Vector2(-215, -262), 96.0],
	&"jump": [Vector2(1, 1), Vector2(-79, -46), 92.0],
	&"crouch": [Vector2(1, 1), Vector2(-290, -54), 80.0],
	&"prone": [Vector2(1, 1), Vector2(-372, -54), 80.0],
	&"sprint": [Vector2(0, 1), Vector2(150, -300), 84.0],
	&"reload": [Vector2(1, 1), Vector2(-193, -54), 84.0],
	&"swap": [Vector2(1, 1), Vector2(-248, -158), 84.0],
	&"grenade": [Vector2(1, 1), Vector2(-345, -158), 84.0],
	&"heal": [Vector2(0, 1), Vector2(285, -44), 76.0],
	&"breath": [Vector2(0, 1), Vector2(262, -285), 80.0],
	INTERACT: [Vector2(0.5, 0.5), Vector2(190, 60), 88.0],
	&"bag": [Vector2(0, 1), Vector2(36, -36), 72.0],
	&"view": [Vector2(1, 1), Vector2(-36, -290), 72.0],
}
## Index fingers on the top corners, thumbs below.
const CLAW: Dictionary[StringName, Array] = {
	FIRE_LEFT: [Vector2(0, 0), Vector2(70, 200), 100.0],
	&"grenade": [Vector2(0, 0), Vector2(60, 310), 84.0],
	&"aim": [Vector2(1, 0), Vector2(-165, 110), 84.0],
	&"scope": [Vector2(1, 0), Vector2(-60, 150), 100.0],
}
const CLASSIC_PORTRAIT: Dictionary[StringName, Array] = {
	JOYSTICK: [Vector2(0, 1), Vector2(120, -260), 180.0],
	&"sprint": [Vector2(0, 1), Vector2(120, -410), 84.0],
	FIRE_LEFT: [Vector2(0, 1), Vector2(50, -520), 100.0],
	&"heal": [Vector2(0, 1), Vector2(235, -330), 76.0],
	&"breath": [Vector2(0, 1), Vector2(232, -425), 80.0],
	&"bag": [Vector2(0, 1), Vector2(36, -146), 72.0],
	INTERACT: [Vector2(0.5, 0.5), Vector2(0, 170), 88.0],
}
const CLAW_PORTRAIT: Dictionary[StringName, Array] = {
	FIRE_LEFT: [Vector2(0, 0.5), Vector2(60, -30), 100.0],
	&"grenade": [Vector2(0, 0.5), Vector2(60, 75), 84.0],
	&"aim": [Vector2(1, 0.5), Vector2(-165, -30), 84.0],
	&"scope": [Vector2(1, 0.5), Vector2(-60, -30), 100.0],
}
## Where the shoulder aim and the sights were before version 2: Classic, Claw.
const OLD_AIM: Array[Array] = [
	[[Vector2(1, 1), Vector2(-215, -262), 92.0], [Vector2(1, 1), Vector2(-118, -310), 84.0]],
	[[Vector2(1, 0), Vector2(-60, 150), 100.0], [Vector2(1, 0), Vector2(-165, 110), 84.0]],
]
const OLD_AIM_PORTRAIT: Array[Array] = [
	[[Vector2(1, 1), Vector2(-215, -372), 92.0], [Vector2(1, 1), Vector2(-118, -420), 84.0]],
	[[Vector2(1, 0.5), Vector2(-60, -30), 100.0], [Vector2(1, 0.5), Vector2(-165, -30), 84.0]],
]
## In portrait the right-hand buttons move up to leave room for health and ammo.
const PORTRAIT_LIFT: Vector2 = Vector2(0.0, -110.0)


static func preset(index: int, portrait: bool) -> ControlLayout:
	var layout: ControlLayout = ControlLayout.new()
	for id: StringName in CLASSIC:
		var place: Array = CLASSIC[id].duplicate()
		if portrait:
			place[1] += PORTRAIT_LIFT
			place = CLASSIC_PORTRAIT.get(id, place)
		if index == 1:
			place = (CLAW_PORTRAIT if portrait else CLAW).get(id, place)
		var item: ControlItem = ControlItem.make(place[0], place[1], place[2],
				id != SHOULDER_AIM and (id != FIRE_LEFT or index == 1))
		if index == 2:
			item.offset *= COMPACT
			item.size = maxf(item.size * 0.85, ControlItem.SIZE_MIN)
			item.opacity = 0.5
		layout.items[id] = item
	return layout


static func place_old_aim(layout: ControlLayout, portrait: bool) -> void:
	var places: Array = (OLD_AIM_PORTRAIT if portrait else OLD_AIM)[0]
	for i: int in 2:
		var id: StringName = [SHOULDER_AIM, &"scope"][i]
		layout.items[id] = ControlItem.make(places[i][0], places[i][1], places[i][2])


## True when both buttons are where an old ready-made layout put them, on either side.
static func is_old_aim(shoulder: ControlItem, sights: ControlItem, portrait: bool) -> bool:
	var layouts: Array[Array] = OLD_AIM_PORTRAIT if portrait else OLD_AIM
	for places: Array in layouts:
		for shrink: float in [1.0, COMPACT]:
			for left_handed: bool in [false, true]:
				if _is_at(shoulder, places[0], shrink, left_handed) and _is_at(sights, places[1], shrink, left_handed):
					return true
	return false


static func _is_at(item: ControlItem, place: Array, shrink: float, left_handed: bool) -> bool:
	var wanted: ControlItem = ControlItem.make(place[0], place[1] * shrink, place[2])
	if left_handed:
		wanted.mirror()
	return item.anchor.is_equal_approx(wanted.anchor) and item.offset.distance_to(wanted.offset) < 1.0
