class_name FreeForAll
extends GameMode
## Everybody against everybody. First to the kill limit wins.

var kill_limit: int = 20


func _init() -> void:
	title = "Free for All"


func description() -> String:
	return "First to %d eliminations, %d minutes at most." % [kill_limit, int(match_time / 60.0)]


func status(score: ScoreBoard, me: int) -> Array[String]:
	var leader: int = ranking(score)[0]
	var info: PlayerInfo = Net.roster.get(leader)
	return ["%d / %d" % [score.kills.get(me, 0), kill_limit], "you",
			str(score.kills[leader]), "you lead" if leader == me else (info.name if info else "leader")]


func is_over(_referee: Referee, score: ScoreBoard) -> bool:
	return score.kills.values().any(func(kills: int) -> bool: return kills >= kill_limit)
