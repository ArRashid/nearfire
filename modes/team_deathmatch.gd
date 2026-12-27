class_name TeamDeathmatch
extends TeamMode
## Two teams; every elimination of an enemy is a point. First to the limit wins.

const PER_MINUTE: float = 7.5


func _init() -> void:
	super._init()
	title = "Team Deathmatch"
	set_minutes(10)


func set_minutes(minutes: int) -> void:
	super.set_minutes(minutes)
	limit = roundi(minutes * PER_MINUTE / 5.0) * 5


func description() -> String:
	return "Two teams. First to %d eliminations, %d minutes at most." % [limit, int(match_time / 60.0)]


func on_died(_from: Arena, victim: int, killer: int, _weapon: int) -> void:
	if team_of(killer) >= 0 and are_enemies(killer, victim):
		team_score[team_of(killer)] += 1
