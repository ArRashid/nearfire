class_name GameMode
extends RefCounted
## The rules of one kind of match. Every device makes its own copy when a match loads.
## To add a mode: extend this, change what differs, and list it in GameModes.

var title: String = ""
## The map offered first. See GameMaps for the others.
var home_map: StringName = &"dock"
var min_players: int = 2
## Seconds. The match ends here at the latest.
var match_time: float = 480.0
## False: whoever is eliminated stays out.
var respawns: bool = true
var respawn_time: float = 3.0
## Nobody can be hurt for this long after appearing.
var protection_time: float = 1.5
## With one life, bots break off a fight when hurt, use medkits and miss more from far away.
var bots_careful: bool = false
## Until a taken item is back on its pad.
var pad_time: float = 12.0


## One line for the menus.
func description() -> String:
	return ""


## What everybody carries at the start.
func equip(_weapons: WeaponState) -> void:
	pass


## Called on every device when all fighters are there. Add things to look at here.
func set_up(_arena: Arena) -> void:
	pass


## Places bots should leave; with soon, places they should not go to.
func is_danger(_at: Vector3, _soon: bool = false) -> bool:
	return false


## How far bots notice others, in metres.
func bot_sight(_armed: bool) -> float:
	return 34.0


## How far a bot goes on one patrol, in metres.
func bot_roam() -> float:
	return INF


## Seconds a bot stays where a patrol led it, once it has a real weapon.
func bot_rest() -> float:
	return 0.0


## Where bots go when they are in danger.
func refuge() -> Vector3:
	return Vector3.ZERO


## Decides who can hurt whom, and whom bots attack.
func are_enemies(a: int, b: int) -> bool:
	return a != b


## Best player first.
func ranking(score: ScoreBoard) -> Array[int]:
	return score.ranking()


## What stands beside the clock: number and title on the left, then on the right.
func status(score: ScoreBoard, me: int) -> Array[String]:
	return [str(score.kills.get(me, 0)), "eliminated", str(score.kills.size()), "players"]


## One line below the clock, or nothing.
func news_line() -> String:
	return ""


# --- Host only -----------------------------------------------------------------

## Asked after every elimination and several times a second.
func is_over(_referee: Referee, _score: ScoreBoard) -> bool:
	return false


## Called every physics frame. Use referee.hurt() and referee.tell() from here.
func tick(_referee: Referee, _delta: float) -> void:
	pass


# --- Every device ----------------------------------------------------------------

## Receives what the host's copy sent with referee.tell().
func on_told(_arena: Arena, _news: Array) -> void:
	pass
