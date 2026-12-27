class_name ScreenMode
extends ScreenPick
## All game modes, each with its rules in one line. Another mode starts with its own length and
## its best map.

const CARD: Vector2 = Vector2(480.0, 150.0)


func _ready() -> void:
	_build("CHOOSE A MODE")


func _fill() -> void:
	for id: StringName in GameModes.ids():
		var mode: GameMode = GameModes.create(id)
		_add_card(CARD.y, id == Settings.game_mode, func() -> void:
			if id != Settings.game_mode:
				MatchChoice.use(id, GameMaps.for_mode(id)[0], 0)).fill(mode.title, mode.description())


func fit(room: float, portrait: bool) -> float:
	_grid.columns = 1 if portrait else 2
	return room if portrait else minf(room, CARD.x * 2.0 + GAP + EDGES)
