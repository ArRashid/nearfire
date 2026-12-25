class_name GameModes
## Every mode players can choose. Ids travel over the network and into the settings
## file, so do not rename them.

const DEFAULT: StringName = &"free_for_all"

static var _modes: Dictionary[StringName, GDScript] = {
	DEFAULT: FreeForAll,
	&"battle_royale": BattleRoyale,
}


static func ids() -> Array[StringName]:
	return _modes.keys()


static func has(id: StringName) -> bool:
	return _modes.has(id)


## A fresh copy; an unknown id gives the default mode.
static func create(id: StringName) -> GameMode:
	return _modes.get(id, _modes[DEFAULT]).new()
