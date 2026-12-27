class_name BotLevels
## How good bots are. Better ones aim better, and also notice more and make better decisions.

enum { BEGINNER, EASY, NORMAL, HARD, EXPERT, MIXED }

const TITLES: Array[String] = ["Beginner", "Easy", "Normal", "Hard", "Expert", "Mixed"]
## reaction: seconds. error: degrees. burst: shots. turn: speed of turning.
## view: radians to each side in which they notice others. ears: metres from which they come to
## look after a shot. agility: how much they move sideways in a fight. head: share of bursts at
## the head. grenades: how often they throw one after somebody who got out of sight.
## clever: take cover and heal when hurt, prefer weak enemies, guess where somebody ran.
const TABLE: Array[Dictionary] = [
	{"reaction": 1.2, "error": 9.0, "burst": 1, "turn": 3.0, "view": 0.8, "ears": 0.0,
			"agility": 0.4, "head": 0.0, "grenades": 0.0, "clever": false},
	{"reaction": 0.9, "error": 7.0, "burst": 2, "turn": 4.0, "view": 0.95, "ears": 12.0,
			"agility": 0.6, "head": 0.0, "grenades": 0.0, "clever": false},
	{"reaction": 0.5, "error": 3.5, "burst": 4, "turn": 7.0, "view": 1.05, "ears": 22.0,
			"agility": 1.0, "head": 0.08, "grenades": 0.25, "clever": false},
	{"reaction": 0.25, "error": 1.5, "burst": 6, "turn": 11.0, "view": 1.2, "ears": 34.0,
			"agility": 1.0, "head": 0.2, "grenades": 0.5, "clever": true},
	{"reaction": 0.15, "error": 0.8, "burst": 8, "turn": 15.0, "view": 1.35, "ears": 48.0,
			"agility": 1.0, "head": 0.35, "grenades": 0.75, "clever": true},
]


## Mixed gives neighbours in the list different levels, and all five to five bots.
static func of(choice: int, bot: int) -> Dictionary:
	return TABLE[choice if choice < MIXED else absi(bot) * 2 % TABLE.size()]
