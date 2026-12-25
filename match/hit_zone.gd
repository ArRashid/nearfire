class_name HitZone
## Where a shot hits a body, and how much of the damage gets through there.
## The host works it out from the position the shooter saw, so it needs no animation.

enum { HEAD, CHEST, STOMACH, ARMS, LEGS }

const TITLES: Array[String] = ["Head", "Chest", "Stomach", "Arm", "Leg"]
## The head depends on the weapon: see Weapon.head_damage.
const STRENGTH: Array[float] = [1.0, 1.0, 0.85, 0.6, 0.5]
## Part of the way from the feet to the top of the head, or from the toes when lying:
## legs end at the first, the stomach at the second. By Fighter.Stance.
const BORDERS: Array[Vector2] = [Vector2(0.47, 0.61), Vector2(0.35, 0.55), Vector2(0.45, 0.6)]
## Shots this far from the middle of the body, in metres, hit an arm.
const ARM_FROM: float = 0.24


## Point is on the shot, away its distance from the middle line of the body.
static func of_body(fighter: Fighter, feet: Vector3, point: Vector3, away: float) -> int:
	var share: float = (point.y - feet.y) / Fighter.HEIGHTS[fighter.stance]
	if fighter.stance == Fighter.Stance.PRONE:
		var line: PackedVector3Array = fighter.body_line(feet)
		share = (point - line[0]).dot(line[1] - line[0]) / line[0].distance_squared_to(line[1])
	var borders: Vector2 = BORDERS[fighter.stance]
	if share < borders.x:
		return LEGS
	if away > ARM_FROM:
		return ARMS
	return STOMACH if share < borders.y else CHEST


static func damage(weapon: Weapon, distance: float, zone: int) -> float:
	return weapon.damage_at(distance) * (weapon.head_damage if zone == HEAD else STRENGTH[zone])
