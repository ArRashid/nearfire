class_name FreeForAll
extends GameMode
## Everybody against everybody. First to the kill limit wins.

const PER_MINUTE: float = 2.5

var kill_limit: int = 20


func _init() -> void:
	title = "Free for All"


## Longer matches need more eliminations, or they would end just as early.
func set_minutes(minutes: int) -> void:
	super.set_minutes(minutes)
	kill_limit = roundi(minutes * PER_MINUTE / 5.0) * 5


func description() -> String:
	return "First to %d eliminations, %d minutes at most." % [kill_limit, int(match_time / 60.0)]


func status(score: ScoreBoard, me: int) -> Array[String]:
	var leader: int = ranking(score)[0]
	var info: PlayerInfo = Net.roster.get(leader)
	return ["%d / %d" % [score.kills.get(me, 0), kill_limit], "you",
			str(score.kills[leader]), "you lead" if leader == me else (info.name if info else "leader")]


func is_over(_referee: Referee, score: ScoreBoard) -> bool:
	return score.kills.values().any(func(kills: int) -> bool: return kills >= kill_limit)
