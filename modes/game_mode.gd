class_name GameMode
extends RefCounted
## The rules of one kind of match. Every device makes its own copy when a match loads.
## To add a mode: extend this, change what differs, and list it in GameModes.

## Minutes the host can choose.
const TIMES: Array[int] = [5, 8, 10, 15, 20, 30]

var title: String = ""
## The map offered first. See GameMaps for the others.
var home_map: StringName = &"dock"
var min_players: int = 2
## Seconds. The match ends here at the latest.
var match_time: float = 480.0
## 0 when everybody is alone. See TeamMode.
var teams: int = 0
## Player id -> team, for modes with teams.
var sides: Dictionary[int, int] = {}
## Names over heads, and shots on the small map. Off where hiding is part of the game.
var reveals_others: bool = true
## False: whoever is eliminated stays out.
var respawns: bool = true
var respawn_time: float = 3.0
## Nobody can be hurt for this long after appearing.
var protection_time: float = 1.5
## With one life, bots break off a fight when hurt, use medkits and miss more from far away.
var bots_careful: bool = false
## Until a taken item is back on its pad.
var pad_time: float = 12.0
## False: guns and ammo of the eliminated do not fall to the ground.
var drops_belongings: bool = true
## How everybody comes down from the sky at the start; null when they start on the ground.
var airdrop: AirDrop
## False: guns and attachments stay as the mode gave them. The bag only shows them.
var can_arrange: bool = true


## One line for the menus.
func description() -> String:
	return ""


## Called before the match when the host chose another length. Adapt what depends on it.
func set_minutes(minutes: int) -> void:
	match_time = minutes * 60.0


## What everybody carries at the start.
func equip(_weapons: WeaponState) -> void:
	pass


## The same for one player, where not everybody gets the same. This is what the match calls.
func equip_player(_id: int, weapons: WeaponState) -> void:
	equip(weapons)


## False keeps an item (Weapon.Id, Item or ArenaMap.HEALTH_PAD) off the map.
func has_pad(_item: int) -> bool:
	return true


## Every device, before anybody appears. The order is the same everywhere. People are shared
## out first, so that bots do not end up alone against them.
func assign(order: PackedInt32Array) -> void:
	sides.clear()
	if teams == 0:
		return
	var ids: Array[int] = []
	for bots: bool in [false, true]:
		for id: int in order:
			if (id < 0) == bots:
				ids.append(id)
	for i: int in ids.size():
		sides[ids[i]] = i % teams


## -1 when everybody is alone.
func team_of(id: int) -> int:
	return sides.get(id, -1)


## Index in map.spawns of where a player starts.
func start_spawn(map: ArenaMap, order: PackedInt32Array, index: int) -> int:
	return index % map.spawns.size() if index < order.size() else 0


## Where a player may come back. The host takes the one farthest from enemies.
func spawns_for(map: ArenaMap, _id: int) -> Array[int]:
	var all: Array[int] = []
	all.assign(range(map.spawns.size()))
	return all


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


## Where a bot should go now instead of on a patrol, for example to a point; INF for nowhere.
## It fights whoever it meets on the way, and stays near the place. Asked several times a second.
func bot_task(_id: int) -> Vector3:
	return Vector3.INF


## True: this bot shoots at whoever it sees, but does not run after them; its task comes first.
func bot_insists(_id: int) -> bool:
	return false


## Decides who can hurt whom, and whom bots attack.
func are_enemies(a: int, b: int) -> bool:
	return a != b and (teams == 0 or team_of(a) != team_of(b))


## True while a player can neither walk nor shoot, for example with both hands at a device.
## Every device asks, for its own player and for bots.
func is_busy(_id: int) -> bool:
	return false


## What the interact button offers this device's player here, or nothing. Pressing it reaches
## on_use() on the host.
func offer(_fighter: Fighter) -> String:
	return ""


## Name over the head of another player. Friends always show it.
func shows_name(viewer: int, other: int) -> bool:
	return reveals_others or not are_enemies(viewer, other)


## Whom somebody who is out may look at.
func can_watch(arena: Arena, me: int, other: int) -> bool:
	if not are_enemies(me, other):
		return true
	return not arena.fighters.values().any(func(f: Fighter) -> bool: return f.alive and f.id != me and not are_enemies(me, f.id))


## Colour of a player in lists and over the head.
func color_of(info: PlayerInfo) -> Color:
	return UiTheme.TEAM_COLORS[team_of(info.id)] if team_of(info.id) >= 0 else info.look.tag_color()


## Large letters at the end.
func headline(score: ScoreBoard, me: int) -> String:
	var first: int = ranking(score)[0]
	var info: PlayerInfo = Net.roster.get(first)
	return "YOU WIN" if first == me else "%s WINS" % (info.name if info else "?")


## Below "Eliminated by ..."; for example the place of somebody who does not come back.
func death_note(_arena: Arena) -> String:
	return ""


## Seconds on the clock.
func clock(arena: Arena) -> float:
	return arena.time_left


## Best player first.
func ranking(score: ScoreBoard) -> Array[int]:
	return score.ranking()


## What stands beside the clock: number and title on the left, then on the right.
func status(score: ScoreBoard, me: int) -> Array[String]:
	return [str(score.kills.get(me, 0)), "eliminated", str(score.kills.size()), "players"]


## Modes with teams: colour and 0 to 1 of the way to the limit, for the left and the right number.
func status_bars(_me: int) -> Array[Array]:
	return []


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


## Somebody alive pressed the button that offer() labelled. Check everything again here.
func on_use(_referee: Referee, _id: int) -> void:
	pass


# --- Every device ----------------------------------------------------------------

## Somebody is out; the score already counts it. Killer 0 is nobody. The same order everywhere.
## The host may answer with arena.referee, which is null elsewhere.
func on_died(_arena: Arena, _victim: int, _killer: int, _weapon: int) -> void:
	pass


## Somebody came back, or stands in a new round.
func on_spawned(_arena: Arena, _id: int) -> void:
	pass


## Every frame: marks, objects, map.
func update_view(_arena: Arena, _delta: float) -> void:
	pass


## Receives what the host's copy sent with referee.tell().
func on_told(_arena: Arena, _news: Array) -> void:
	pass
