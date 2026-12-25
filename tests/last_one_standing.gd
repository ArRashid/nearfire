class_name LastOneStanding
extends GameMode
## Test only. Uses every part a battle royale needs: no respawn, a danger zone
## that belongs to nobody, news for all devices, and ranking by survival.

const RADIUS: float = 10.0

var zone_on: bool = false
var told: Array = []

var _clock: float = 0.0


func _init() -> void:
	title = "Last One Standing"
	respawns = false
	min_players = 3
	protection_time = 0.0
	pad_time = INF


func description() -> String:
	return "Stay alive."


func status(score: ScoreBoard, _me: int) -> Array[String]:
	return [str(score.kills.size() - score.fallen.size()), "left", "", ""]


func ranking(score: ScoreBoard) -> Array[int]:
	var ids: Array[int] = score.ranking()
	ids.sort_custom(func(a: int, b: int) -> bool: return _survival(score, a) > _survival(score, b))
	return ids


func is_over(_referee: Referee, score: ScoreBoard) -> bool:
	return score.kills.size() - score.fallen.size() <= 1


func tick(referee: Referee, delta: float) -> void:
	if not zone_on:
		return
	_clock += delta
	if _clock < 0.1:
		return
	_clock = 0.0
	referee.tell([RADIUS])
	for id: int in referee.records.keys():
		if referee._arena.fighters[id].position.length() > RADIUS:
			referee.hurt(id, 0, 50, -1)


func on_told(_arena: Arena, news: Array) -> void:
	told = news


func _survival(score: ScoreBoard, id: int) -> int:
	var place: int = score.fallen.find(id)
	return place if place >= 0 else 1000 - score.ranking().find(id)
