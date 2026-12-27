class_name AirDrop
extends RefCounted
## How everybody comes down at the start of Battle Royale: a plane crosses the map, each one
## jumps, falls, opens a parachute and lands on a place one can walk away from. Every device
## moves its own player with move(), the host its bots too, and the host checks the others with
## accepts(). DropView shows it.

## Metres above the zero of the map, for a map without size and per metre of its half.
const HEIGHT: float = 60.0
const HEIGHT_PER_METRE: float = 0.62
## The same for the seconds of the flight.
const FLIGHT: float = 7.5
const FLIGHT_PER_METRE: float = 0.075
## m/s. On small maps the plane comes from farther out instead of crawling.
const SLOWEST_PLANE: float = 9.0
## Metres from the border at which the door opens and closes, and that nobody leaves in the air.
const PLANE_INSET: float = 4.0
const BORDER: float = 1.6
## Part of the half by which the line misses the middle at most.
const OFF_CENTRE: float = 0.35
## m/s down and to the side, falling and under the parachute.
const FALL_SPEED: float = 18.0
const DIVE_SPEED: float = 27.0
const FALL_SIDE: float = 9.0
const GLIDE_SPEED: float = 6.0
const GLIDE_SIDE: float = 8.0
const TOUCH_SPEED: float = 3.0
## m/s per second.
const GRAVITY: float = 14.0
const BRAKE: float = 26.0
const FALL_TURN: float = 9.0
const GLIDE_TURN: float = 14.0
## Looking down further than this, in radians, dives; it is full speed at the second one.
const DIVE_PITCH: Vector2 = Vector2(-0.5, -1.1)
## The first look goes ahead and down to the land.
const FIRST_PITCH: float = -0.5
## Metres above whatever is below at which the parachute opens by itself.
const OPEN_AT: float = 26.0
## Seconds after the jump until it can be opened.
const FIRST_FALL: float = 0.6
## Metres above the ground from which one slows down for the touch.
const FLARE: float = 4.0
## Metres kept above roofs, trees and rocks while the wind carries somebody off them.
const CLEARANCE: float = 3.0
const RINGS: int = 48
## Metres above it from which such a place matters, and in how many frames one is looked for once.
const LOOK_FROM: float = 21.0
const LOOK_EVERY: int = 5
## Seconds of being held up by something until one simply passes it.
const HELD_UP: float = 3.0
## Metres above the ground that still count as standing on it.
const ON_GROUND: float = 0.6
## Cells looked at in every physics frame; the whole of the largest map takes 4 seconds.
const FILL_STEPS: int = 450
## What the host allows other devices: m/s to the side and down, metres on top, and how many
## seconds their clock may be behind and ahead.
const SIDE_LIMIT: float = 13.0
const DOWN_LIMIT: float = 32.0
const SLACK: float = 4.0
const RISE: float = 3.0
const LATE: float = 2.5
const EARLY: float = 1.0
## Seconds more than anybody needs, after which the host puts somebody on the ground who does
## not report: an app in the background, or somebody who wants to stay out of reach.
const PATIENCE_PLANE: float = 4.0
const PATIENCE_AIR: float = 10.0

## Where the plane starts and leaves the map, when it did (as time left), how long it takes, and
## after how many seconds the door opens. All chosen by the host.
var from: Vector3
var to: Vector3
var took_off: float = 0.0
var seconds: float
var opens: float = 0.0
## False until the host has told the line.
var ready: bool = false
var height: float

var _arena: Arena
var _map: ArenaMap
## Cells from which one gets everywhere, by index; empty until all are looked at.
var _connected: PackedByteArray = []
var _filling: PackedByteArray = []
var _open: Array[Vector2i] = []
## Cell -> nothing but sky above it.
var _sky: Dictionary[Vector2i, bool] = {}
## Id -> seconds in the air, only for those this device moves.
var _since: Dictionary[int, float] = {}
## Id -> where the wind carries somebody, and for how many seconds already.
var _way_out: Dictionary[int, Vector3] = {}
var _held: Dictionary[int, float] = {}
## Bots: id -> [where to, seconds of the flight at which they jump].
var _plans: Dictionary[int, Array] = {}
## Host only, for people on other devices: id -> Fighter.Drop as far as the host agreed.
var _phases: Dictionary[int, int] = {}
## Id -> [where the jump was, when], and the lowest height since.
var _jumps: Dictionary[int, Array] = {}
var _lowest: Dictionary[int, float] = {}


func _init(arena: Arena) -> void:
	_arena = arena
	_map = arena.map
	height = HEIGHT + _map.half * HEIGHT_PER_METRE
	seconds = FLIGHT + _map.half * FLIGHT_PER_METRE
	from = Vector3(-_map.half, height, 0.0)
	to = Vector3(_map.half, height, 0.0)
	var cells: Rect2i = _map.cells()
	_filling.resize(cells.size.x * cells.size.y)
	_reach_cell(_map.cell_of(_map.spawns[0].origin))


## Seconds from the start until most people have landed.
func total_time() -> float:
	return seconds + height / 10.0


func start() -> void:
	for fighter: Fighter in _arena.fighters.values():
		fighter.airdrop = self
		fighter.position = from
		fighter.set_drop(Fighter.Drop.PLANE)


# --- The plane --------------------------------------------------------------------------

## A straight line over the map, as [from, to, seconds until the door opens].
func pick_line() -> Array:
	var way: Vector2 = Vector2.from_angle(randf() * TAU)
	var middle: Vector2 = way.orthogonal() * randf_range(-OFF_CENTRE, OFF_CENTRE) * _map.half
	var room: float = _map.half - PLANE_INSET
	var enter: float = -INF
	var leave: float = INF
	for axis: int in 2:
		if absf(way[axis]) > 0.001:
			var a: float = (-room - middle[axis]) / way[axis]
			var b: float = (room - middle[axis]) / way[axis]
			enter = maxf(enter, minf(a, b))
			leave = minf(leave, maxf(a, b))
	var speed: float = maxf((leave - enter) / seconds, SLOWEST_PLANE)
	var first: Vector2 = middle + way * (leave - speed * seconds)
	var last: Vector2 = middle + way * leave
	return [Vector3(first.x, height, first.y), Vector3(last.x, height, last.y), seconds - (leave - enter) / speed]


func set_line(new_from: Vector3, new_to: Vector3, door: float, start_time: float) -> void:
	from = new_from
	to = new_to
	opens = door
	took_off = start_time
	ready = true
	var me: Fighter = _arena.controller.fighter
	me.yaw = atan2(from.x - to.x, from.z - to.z)
	me.pitch = FIRST_PITCH


## Seconds since the plane started.
func age() -> float:
	return took_off - _arena.time_left if ready else 0.0


## Where the plane is; it flies on behind the map.
func plane_at(when: float) -> Vector3:
	return from.lerp(to, when / seconds)


func plane_velocity() -> Vector3:
	return (to - from) / seconds


## Where people in the plane are: it throws the last ones out before it leaves the map.
func _seat(when: float) -> Vector3:
	return plane_at(clampf(when, 0.0, seconds))


# --- Moving: the own player, and bots on the host ---------------------------------------------

func move(fighter: Fighter, delta: float) -> void:
	var pressed: bool = fighter.wants_jump
	fighter.wants_jump = false
	fighter.rotation.y = fighter.yaw
	if fighter.drop != Fighter.Drop.PLANE:
		_fly(fighter, pressed, delta)
	elif ready:
		fighter.position = _seat(age())
		if age() >= seconds or pressed and age() >= opens:
			fighter.velocity = plane_velocity()
			_since[fighter.id] = 0.0
			fighter.set_drop(Fighter.Drop.FALL)


func _fly(fighter: Fighter, pressed: bool, delta: float) -> void:
	var id: int = fighter.id
	_since[id] = _since.get(id, 0.0) + delta
	var above: float = fighter.position.y - surface_below(fighter.position)
	if fighter.drop == Fighter.Drop.FALL and (pressed and _since[id] > FIRST_FALL or above < OPEN_AT):
		fighter.set_drop(Fighter.Drop.GLIDE)
	var gliding: bool = fighter.drop == Fighter.Drop.GLIDE
	var wanted: Vector2 = fighter.wish.limit_length().rotated(-fighter.yaw) * (GLIDE_SIDE if gliding else FALL_SIDE)
	var down: float = lerpf(FALL_SPEED, DIVE_SPEED, clampf(inverse_lerp(DIVE_PITCH.x, DIVE_PITCH.y, fighter.pitch), 0.0, 1.0))
	if gliding:
		down = lerpf(TOUCH_SPEED, GLIDE_SPEED, clampf(above / FLARE, 0.0, 1.0))
		var out: Vector3 = _find_way_out(fighter, above, delta)
		if out.is_finite():
			var way: Vector2 = Vector2(out.x - fighter.position.x, out.z - fighter.position.z)
			if _held.get(id, 0.0) > HELD_UP: # Through whatever holds them: across, then down.
				var there: Vector3 = out if way.length() < 0.05 else Vector3(out.x, fighter.position.y, out.z)
				fighter.position = fighter.position.move_toward(there, GLIDE_SPEED * delta)
				fighter.velocity = Vector3.ZERO
				if fighter.position.is_equal_approx(out):
					fighter.set_drop(Fighter.Drop.NONE)
				return
			wanted = (way * 3.0).limit_length(GLIDE_SIDE)
			if not _is_good_place(fighter):
				down = 0.0 if above < CLEARANCE * 0.8 else TOUCH_SPEED * 0.8
	var flat: Vector2 = Vector2(fighter.velocity.x, fighter.velocity.z).move_toward(wanted,
			(GLIDE_TURN if gliding else FALL_TURN) * delta)
	fighter.velocity = Vector3(flat.x, move_toward(fighter.velocity.y, -down, (BRAKE if gliding else GRAVITY) * delta), flat.y)
	fighter.move_and_slide()
	_stay_inside(fighter)
	if fighter.is_on_floor() and _is_good_place(fighter):
		fighter.velocity = Vector3(flat.x, 0.0, flat.y)
		fighter.set_drop(Fighter.Drop.NONE)


## The walls around the map do not reach up here.
func _stay_inside(fighter: Fighter) -> void:
	var edge: float = _map.half - BORDER
	if absf(fighter.position.x) > edge:
		fighter.position.x = clampf(fighter.position.x, -edge, edge)
		fighter.velocity.x = 0.0
	if absf(fighter.position.z) > edge:
		fighter.position.z = clampf(fighter.position.z, -edge, edge)
		fighter.velocity.z = 0.0


## Height of whatever is solid below a point.
func surface_below(at: Vector3) -> float:
	var hit: Dictionary = _ray(at + Vector3.UP * 0.5, minf(_map.soil_at(at.x, at.z), at.y) - 1.0)
	return hit["position"].y if hit else _map.soil_at(at.x, at.z)


func _ray(start_at: Vector3, end_height: float) -> Dictionary:
	return _arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			start_at, Vector3(start_at.x, end_height, start_at.z), Fighter.BODY_MASK))


## What the button for jumping does now.
func offer(fighter: Fighter) -> String:
	if fighter.drop == Fighter.Drop.PLANE:
		return "Jump out" if ready and age() >= opens else ""
	return "Open parachute" if fighter.drop == Fighter.Drop.FALL else ""


# --- Places to land ----------------------------------------------------------------------------

## INF while one may land where one likes. Above roofs, trees, rocks and places without a way
## out, the wind takes over just in time to reach the nearest good place, and does not let go
## before the landing: whoever pushes against a wall would hang there for ever.
func _find_way_out(fighter: Fighter, above: float, delta: float) -> Vector3:
	var id: int = fighter.id
	if _is_good_place(fighter):
		return _way_out.get(id, Vector3.INF)
	if not _way_out.has(id) or not _is_good(_map.cell_of(_way_out[id])):
		# On a ledge there is only air below the middle of the body, however far down.
		var on_ledge: bool = fighter.is_on_floor()
		if not on_ledge and above > LOOK_FROM or Engine.get_physics_frames() % LOOK_EVERY != 0:
			return Vector3.INF
		var spot: Vector3 = place_near(fighter.position, fighter.position.y - 0.3)
		var away: float = Vector2(spot.x - fighter.position.x, spot.z - fighter.position.z).length()
		if not on_ledge and above > away / GLIDE_SIDE * GLIDE_SPEED + CLEARANCE:
			return Vector3.INF
		_way_out[id] = spot
	_held[id] = _held.get(id, 0.0) + delta
	return _way_out[id]


## Not on top of something that reaches over the edge of a good place, such as a crate.
func _is_good_place(fighter: Fighter) -> bool:
	var at: Vector3 = fighter.position
	return _is_good(_map.cell_of(at)) \
			and (not fighter.is_on_floor() or at.y - _map.height_at(at.x, at.z) < ON_GROUND)


## Bots walk here, a way leads out, and nothing is above.
func _is_good(cell: Vector2i) -> bool:
	if not _map.is_free(cell):
		return false
	var index: int = _index(cell)
	if not _connected.is_empty() and _connected[index] == 0:
		return false
	if not _sky.has(cell):
		var at: Vector2 = Vector2(cell) * ArenaMap.GRID_CELL
		var ground: float = _map.height_at(at.x, at.y)
		var hit: Dictionary = _ray(Vector3(at.x, height, at.y), ground - 1.0)
		_sky[cell] = hit.is_empty() or hit["position"].y < ground + ON_GROUND
	return _sky[cell]


## The nearest good place that is not higher than the given height.
func place_near(at: Vector3, highest: float = INF) -> Vector3:
	var middle: Vector2i = _map.cell_of(at)
	for ring: int in RINGS:
		var best: Vector3 = Vector3.INF
		for x: int in range(-ring, ring + 1):
			for y: int in range(-ring, ring + 1) if absi(x) == ring else [-ring, ring]:
				var cell: Vector2i = middle + Vector2i(x, y)
				var spot: Vector3 = _map.on_ground(Vector3(cell.x, 0.0, cell.y) * ArenaMap.GRID_CELL)
				if spot.y <= highest and spot.distance_squared_to(at) < best.distance_squared_to(at) and _is_good(cell):
					best = spot
		if best.is_finite():
			return best
	return _map.spawns[0].origin


## Every device, every physics frame: looks a little further for cells that hang together.
func explore() -> void:
	if not _connected.is_empty():
		return
	for i: int in FILL_STEPS:
		if _open.is_empty():
			_connected = _filling
			return
		var cell: Vector2i = _open.pop_back()
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if _map.is_free(cell + step) and _filling[_index(cell + step)] == 0:
				_reach_cell(cell + step)


func _reach_cell(cell: Vector2i) -> void:
	_filling[_index(cell)] = 1
	_open.append(cell)


func _index(cell: Vector2i) -> int:
	var at: Vector2i = cell - _map.cells().position
	return at.y * _map.cells().size.x + at.x


# --- Bots --------------------------------------------------------------------------------------

## Sets what the controls of a bot would do in the air.
func steer(bot: Fighter) -> void:
	bot.wish = Vector2.ZERO
	if not ready:
		return
	if not _plans.has(bot.id):
		_plans[bot.id] = _make_plan()
	var goal: Vector3 = _plans[bot.id][0]
	if bot.drop == Fighter.Drop.PLANE:
		bot.wants_jump = age() >= float(_plans[bot.id][1])
		return
	var way: Vector2 = Vector2(goal.x - bot.position.x, goal.z - bot.position.z)
	if way.length() > 0.5:
		bot.yaw = lerp_angle(bot.yaw, atan2(-way.x, -way.y), 0.06)
	bot.wish = (way / 3.0).limit_length().rotated(bot.yaw)
	bot.pitch = -0.4
	# Far from the goal it opens early, for under the parachute one gets farther.
	var free: float = maxf(bot.position.y - _map.height_at(bot.position.x, bot.position.z) - OPEN_AT, 0.0)
	bot.wants_jump = bot.drop == Fighter.Drop.FALL \
			and way.length() > free / FALL_SPEED * FALL_SIDE + OPEN_AT / GLIDE_SPEED * GLIDE_SIDE * 0.7


## Most bots go for a gun that no other bot has chosen, some for anywhere.
func _make_plan() -> Array:
	var goal: Vector3 = _map.waypoints.pick_random()
	if randf() < 0.8:
		var guns: Array[Vector3] = []
		for i: int in _map.bot_pads:
			if Item.is_gun(_map.pads[i][0]) and not _plans.values().any(func(plan: Array) -> bool:
					return (plan[0] as Vector3).distance_to(_map.pads[i][1]) < 5.0):
				guns.append(_map.pads[i][1])
		if not guns.is_empty():
			goal = guns.pick_random()
	goal = place_near(goal)
	# Where the plane comes closest, a little earlier or later.
	var line: Vector2 = Vector2(to.x - from.x, to.z - from.z)
	var share: float = Vector2(goal.x - from.x, goal.z - from.z).dot(line) / line.length_squared()
	return [goal, clampf(share * seconds + randf_range(-2.0, 1.0), opens + randf_range(0.2, 1.5), seconds)]


# --- Host only ------------------------------------------------------------------------------------

func watch_over(referee: Referee) -> void:
	for id: int in referee.records:
		if _arena.fighters[id].role == Fighter.Role.REMOTE:
			_phases[id] = Fighter.Drop.PLANE


## False once somebody has landed, for good.
func is_up(id: int) -> bool:
	return _phases.get(id, Fighter.Drop.NONE) != Fighter.Drop.NONE


## Somebody on another device says where they are. In the plane they are where the plane is; out
## of it they get as far as falling and steering carries them, never up again, and the only way
## back to walking is something under the feet. Before is their last place, gap the seconds since.
func accepts(referee: Referee, id: int, at: Vector3, drop: int, before: Vector3, gap: float) -> bool:
	var phase: int = _phases[id]
	if drop == Fighter.Drop.PLANE:
		return phase == drop and _from_plane(at, age() - LATE, age() + EARLY).length() < SLACK
	if drop != Fighter.Drop.NONE and drop < phase:
		return false
	var edge: float = _map.half - BORDER + 0.5
	if absf(at.x) > edge or absf(at.z) > edge:
		return false
	var jump: Array = _jumps.get(id, [])
	if phase == Fighter.Drop.PLANE:
		if age() + EARLY < opens:
			return false
		var past: Vector3 = _from_plane(at, maxf(age() - gap - EARLY, opens - EARLY), age() + EARLY)
		if Vector2(past.x, past.z).length() > SIDE_LIMIT * gap + SLACK * 2.0 or past.y > 1.0 \
				or past.y < -DOWN_LIMIT * (gap + EARLY) - SLACK:
			return false
		jump = [at - past, referee.now() - gap - EARLY]
	elif at.y > _lowest[id] + RISE or before.y - at.y > DOWN_LIMIT * gap + SLACK \
			or _flat(at - before) > SIDE_LIMIT * gap + SLACK \
			or _flat(at - (jump[0] as Vector3)) > SIDE_LIMIT * (referee.now() - float(jump[1])) + SLACK * 2.0:
		return false
	if drop == Fighter.Drop.NONE and not _touches(at):
		return false
	_phases[id] = drop
	_jumps[id] = jump
	_lowest[id] = minf(_lowest.get(id, INF), at.y)
	return true


## Whoever does not report is put on the ground, where the plane or the parachute was.
func check_late(referee: Referee) -> void:
	for id: int in referee.records:
		if not is_up(id) or not ready:
			continue
		var late: bool = age() > seconds + PATIENCE_PLANE if _phases[id] == Fighter.Drop.PLANE \
				else referee.now() - float(_jumps[id][1]) > height / GLIDE_SPEED + PATIENCE_AIR
		if late:
			var fighter: Fighter = _arena.fighters[id]
			var place: Vector3 = place_near(_seat(age()) if _phases[id] == Fighter.Drop.PLANE \
					else fighter.network_position()) + Vector3.UP * 0.05
			_phases[id] = Fighter.Drop.NONE
			referee.place(id, place, fighter.yaw)
			referee.tell([BattleRoyale.News.LANDED, id, place])


## From the closest point of the line between two moments of the flight.
func _from_plane(at: Vector3, first: float, last: float) -> Vector3:
	return at - Geometry3D.get_closest_point_to_segment(at, _seat(first), _seat(last))


## Something solid is at the feet.
func _touches(at: Vector3) -> bool:
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 0.55
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = Fighter.BODY_MASK
	query.transform.origin = at + Vector3.UP * 0.2
	return not _arena.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()
