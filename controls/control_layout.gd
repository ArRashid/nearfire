class_name ControlLayout
extends RefCounted
## All controls of one layout for one screen orientation.

const STEP: float = 8.0
## How far a control may be pushed aside to find a free place.
const SEARCH: float = 320.0

var items: Dictionary[StringName, ControlItem] = {}


## The place of the menu button. Controls keep clear of it.
static func menu_place(area: Vector2) -> ControlItem:
	var item: ControlItem = ControlItem.make(Vector2(1, 0), Vector2(-32, 32), 64.0)
	item.shape = ControlItem.Shape.SQUARE
	return item if area.x > 0.0 else null


func is_free(id: StringName, at: Vector2, area: Vector2) -> bool:
	if items[id].touches(at, menu_place(area), area):
		return false
	for other: StringName in items:
		if other != id and items[other].enabled and items[id].touches(at, items[other], area):
			return false
	return true


func overlaps(area: Vector2) -> Array[StringName]:
	var found: Array[StringName] = []
	for id: StringName in items:
		if items[id].enabled and not is_free(id, items[id].center(area), area):
			found.append(id)
	return found


## Nearest free place, or Vector2.INF when everything around is taken.
func free_place(id: StringName, wanted: Vector2, area: Vector2) -> Vector2:
	wanted = items[id].clamp_center(wanted, area)
	if is_free(id, wanted, area):
		return wanted
	var radius: float = STEP
	while radius <= SEARCH:
		var directions: int = ceili(TAU * radius / STEP)
		for i: int in directions:
			var at: Vector2 = wanted + Vector2.from_angle(TAU * i / directions) * radius
			if at == items[id].clamp_center(at, area) and is_free(id, at, area):
				return at
		radius += STEP
	return Vector2.INF


## Control under a finger. Where two overlap, the one whose middle is nearer wins.
func at_point(point: Vector2, area: Vector2, skip: Array[StringName] = []) -> StringName:
	var best: StringName = &""
	var best_distance: float = INF
	for id: StringName in items:
		if items[id].enabled and not skip.has(id) and items[id].contains(point, area):
			var distance: float = point.distance_to(items[id].center(area)) / items[id].size
			if distance < best_distance:
				best = id
				best_distance = distance
	return best


func is_left_handed() -> bool:
	return items[ControlCatalog.JOYSTICK].anchor.x > 0.5


func mirror() -> void:
	for item: ControlItem in items.values():
		item.mirror()


func to_dict() -> Dictionary:
	var data: Dictionary = {}
	for id: StringName in items:
		data[String(id)] = items[id].to_dict()
	return data


## Missing or unknown controls are fine: old layouts keep working in newer versions.
static func from_data(data: Variant, portrait: bool, version: int = ControlStore.VERSION) -> ControlLayout:
	var layout: ControlLayout = ControlCatalog.preset(0, portrait)
	if data is Dictionary:
		if version < 2: # What the file does not say was like this.
			ControlCatalog.place_old_aim(layout, portrait)
		for id: StringName in layout.items:
			if data.get(String(id)) is Dictionary:
				layout.items[id].read(data[String(id)])
		if version < 2:
			layout._give_sights_the_main_button(portrait)
	return layout


## Before version 2 the large button aimed over the shoulder and the small one through the
## sights. Nobody who left them there has chosen that; places that somebody chose stay.
func _give_sights_the_main_button(portrait: bool) -> void:
	var shoulder: ControlItem = items[ControlCatalog.SHOULDER_AIM]
	var sights: ControlItem = items[&"scope"]
	var untouched: bool = ControlCatalog.is_old_aim(shoulder, sights, portrait)
	if untouched or shoulder.enabled and sights.enabled and shoulder.size > sights.size:
		shoulder.trade_places(sights)
	if untouched:
		sights.enabled = sights.enabled or shoulder.enabled
		shoulder.enabled = false
