class_name ScreenMap
extends ScreenPick
## All maps that fit the chosen mode, with pictures.

const CARD: Vector2 = Vector2(480.0, 230.0)


func _ready() -> void:
	_build("CHOOSE A MAP")


func _fill() -> void:
	for id: StringName in GameMaps.for_mode(Settings.game_mode):
		_add_card(CARD.y, id == Settings.game_map, func() -> void:
			MatchChoice.use(Settings.game_mode, id, Settings.match_minutes)).show_map(id)


## Four maps in two rows of two leave a view of the soldiers.
func fit(room: float, portrait: bool) -> float:
	var most: int = 3
	_grid.columns = 1 if portrait else (2 if _grid.get_child_count() <= 4 else most)
	var card: float = minf(CARD.x, (room - EDGES - GAP * (most - 1)) / most)
	return room if portrait else card * _grid.columns + GAP * (_grid.columns - 1) + EDGES
