class_name GameMaps
## Every map players can choose. Ids travel over the network and into the settings file,
## so do not rename them. To add one: extend ArenaMap and list it here, then take its picture
## with tools/make_map_previews.gd.

const DEFAULT: StringName = &"dock"
const PREVIEW: String = "res://assets/maps/%s.jpg"

## title, one line about it, script, modes it is too small or too large for
static var _maps: Dictionary[StringName, Array] = {
	DEFAULT: ["Dock 7", "Container yard, short distances", DockMap, [&"battle_royale"]],
	&"fort": ["Old Fort", "Desert fortress with courtyards", FortMap, []],
	&"street": ["Brick Street", "City crossroads and a factory hall", StreetMap, []],
	&"village": ["Last Village", "Houses with rooms on a green", VillageMap, []],
	&"valley": ["Iron Valley", "Hills, a village and a railway, 160 metres wide", ValleyMap,
			[&"free_for_all", &"team_deathmatch", &"domination", &"bomb", &"arms_race"]],
}


static func ids() -> Array[StringName]:
	return _maps.keys()


## Best map first.
static func for_mode(mode: StringName) -> Array[StringName]:
	var found: Array[StringName] = ids().filter(func(id: StringName) -> bool: return fits(id, mode))
	var home: StringName = GameModes.create(mode).home_map
	if found.has(home):
		found.erase(home)
		found.push_front(home)
	return found


static func fits(id: StringName, mode: StringName) -> bool:
	return _maps.has(id) and not _maps[id][3].has(mode)


static func title(id: StringName) -> String:
	return _maps[id][0]


static func description(id: StringName) -> String:
	return _maps[id][1]


## What the map looks like, for menus; null when nobody took a picture yet.
static func preview(id: StringName) -> Texture2D:
	var file: String = PREVIEW % id
	return load(file) if ResourceLoader.exists(file) else null


## An unknown id gives the default map.
static func create(id: StringName) -> ArenaMap:
	return _maps.get(id, _maps[DEFAULT])[2].new()
