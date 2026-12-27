class_name GameModes
## Every mode players can choose. Ids travel over the network and into the settings
## file, so do not rename them.

const DEFAULT: StringName = &"free_for_all"

static var _modes: Dictionary[StringName, GDScript] = {
	DEFAULT: FreeForAll,
	&"team_deathmatch": TeamDeathmatch,
	&"domination": Domination,
	&"bomb": BombMode,
	&"arms_race": ArmsRace,
	&"battle_royale": BattleRoyale,
}


static func ids() -> Array[StringName]:
	return _modes.keys()


static func has(id: StringName) -> bool:
	return _modes.has(id)


## 0 leaves the length to the mode.
static func is_length(minutes: int) -> bool:
	return minutes == 0 or GameMode.TIMES.has(minutes)


## A fresh copy; an unknown id gives the default mode.
static func create(id: StringName, minutes: int = 0) -> GameMode:
	var mode: GameMode = _modes.get(id, _modes[DEFAULT]).new()
	if minutes > 0:
		mode.set_minutes(minutes)
	return mode
