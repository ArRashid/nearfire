class_name ScoreBoard
extends RefCounted
## Every device counts from the same events, so all boards agree.

var kills: Dictionary[int, int] = {}
var deaths: Dictionary[int, int] = {}
## Who was eliminated, longest ago first. For modes that rank by survival.
var fallen: Array[int] = []


func add_player(id: int) -> void:
	kills[id] = 0
	deaths[id] = 0


func remove_player(id: int) -> void:
	kills.erase(id)
	deaths.erase(id)
	fallen.erase(id)


## A new round: everybody is back.
func revive_all() -> void:
	fallen.clear()


func record(victim: int, killer: int) -> void:
	if deaths.has(victim):
		deaths[victim] += 1
		fallen.erase(victim)
		fallen.append(victim)
	if kills.has(killer) and killer != victim:
		kills[killer] += 1


## Most eliminations first; fewer deaths breaks a tie.
func ranking() -> Array[int]:
	var ids: Array[int] = kills.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		if kills[a] != kills[b]:
			return kills[a] > kills[b]
		if deaths[a] != deaths[b]:
			return deaths[a] < deaths[b]
		return a > b)
	return ids
