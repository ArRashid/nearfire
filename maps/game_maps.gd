class_name GameMaps
## Every map players can choose. Ids travel over the network and into the settings file,
## so do not rename them. To add one: extend ArenaMap and list it here.

const DEFAULT: StringName = &"dock"

## title, one line about it, script, modes it is too small or too large for
static var _maps: Dictionary[StringName, Array] = {
	DEFAULT: ["Dock 7", "Container yard, short distances", DockMap, [&"battle_royale"]],
	&"fort": ["Old Fort", "Desert fortress with courtyards", FortMap, []],
	&"street": ["Brick Street", "City crossroads and a factory hall", StreetMap, []],
	&"village": ["Last Village", "Houses with rooms on a green", VillageMap, []],
	&"valley": ["Iron Valley", "Hills, a village and a railway, 160 metres wide", ValleyMap, [&"free_for_all"]],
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


## An unknown id gives the default map.
static func create(id: StringName) -> ArenaMap:
	return _maps.get(id, _maps[DEFAULT])[2].new()
