extends MatchCase
## Hills: what is drawn, asked for and walked on must be the same ground.

const VALLEY: StringName = &"valley"


func _start_valley() -> ValleyMap:
	await _start_quiet(VALLEY)
	return _arena.map as ValleyMap


## A match on any map in which nobody moves by himself.
func _start_quiet(id: StringName) -> void:
	Net.start_solo("Me", 1, &"battle_royale", id)
	await until(func() -> bool: return tree.current_scene is Arena \
			and tree.current_scene.fighters.size() == 2, "match starts", 20.0)
	_arena = tree.current_scene
	_me = _arena.fighters[1]
	_bot = _arena.fighters[-1]
	_controller = _arena.controller
	_controller.process_mode = Node.PROCESS_MODE_DISABLED
	_referee = _arena.referee
	for brain: Node in _arena._brains.values():
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for record: Referee.Record in _referee.records.values():
		record.protected_until = INF
	await _wait(0.1)


func _ground_below(at: Vector3) -> Vector3:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 100.0,
			at + Vector3.DOWN * 100.0, 1)
	return _arena.get_world_3d().direct_space_state.intersect_ray(query).get("position", Vector3.INF)


func test_ground_is_where_it_is_drawn() -> void:
	var map: ValleyMap = await _start_valley()
	var bare: HillMap = HillMap.new() # Only the ground, without anything on it.
	bare.shape = map.shape
	bare.half = map.half
	tree.root.add_child(bare)
	bare._build_terrain()
	bare.position = Vector3(1000.0, 0.0, 0.0)
	await tree.physics_frame
	await tree.physics_frame
	var worst: float = 0.0
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 1
	for i: int in 1500:
		var x: float = random.randf_range(-100.0, 100.0)
		var z: float = random.randf_range(-100.0, 100.0)
		worst = maxf(worst, absf(_ground_below(Vector3(x + 1000.0, 0.0, z)).y - map.shape.height_at(x, z)))
	check(worst < 0.03, "collision differs by %.3f m" % worst)
	worst = 0.0
	for tile: MeshInstance3D in bare.find_children("*", "MeshInstance3D", true, false):
		if tile.mesh.surface_get_array_len(0) == (HillMap.TILE + 1) * (HillMap.TILE + 1):
			var faces: PackedVector3Array = tile.mesh.get_faces()
			for face: int in range(0, 600, 3):
				var middle: Vector3 = (faces[face] + faces[face + 1] + faces[face + 2]) / 3.0
				worst = maxf(worst, absf(middle.y - map.shape.height_at(middle.x, middle.z)))
	check(worst < 0.001, "the picture differs by %.3f m" % worst)
	bare.free()
	var low: float = INF
	var high: float = -INF
	for point: Vector3 in map.waypoints:
		low = minf(low, point.y)
		high = maxf(high, point.y)
	check(high - low > 12.0, "real hills: %.1f m" % (high - low))


## Every place a person can stand on is connected with every other one, so there are no traps.
func test_no_place_is_a_trap() -> void:
	var map: ValleyMap = await _start_valley()
	var region: Rect2i = map._grid.region
	var seen: Dictionary[Vector2i, bool] = {}
	var open: Array[Vector2i] = [map._free_cell(map.spawns[0].origin)]
	seen[open[0]] = true
	while not open.is_empty():
		var cell: Vector2i = open.pop_back()
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + step
			if region.has_point(next) and not seen.has(next) and not map._grid.is_point_solid(next):
				seen[next] = true
				open.append(next)
	var cut_off: int = 0
	var where: Array[Vector3] = []
	for point: Vector3 in map.waypoints:
		var cell: Vector2i = Vector2i(roundi(point.x / ArenaMap.GRID_CELL), roundi(point.z / ArenaMap.GRID_CELL))
		if not seen.has(cell) and not map._grid.is_point_solid(cell): # Jeeps are parked on some.
			cut_off += 1
			where.append(point)
	check(cut_off == 0, "%d waypoints are cut off: %s" % [cut_off, where.slice(0, 8)])
	check(map.waypoints.size() > 700, "there is room: %d waypoints" % map.waypoints.size())


## A run up to the fort and back, without hopping.
func test_slopes_are_walked_without_hopping() -> void:
	var map: ValleyMap = await _start_valley()
	for way: Array in [[Vector3(-58, 0, -23), Vector3(-66, 0, -35)], [Vector3(-66, 0, -35), Vector3(-58, 0, -23)]]:
		_put(_me, map.on_ground(way[0]) + Vector3.UP * 0.05)
		await _wait(0.2)
		var offset: Vector3 = way[1] - way[0]
		_me.yaw = atan2(-offset.x, -offset.z)
		_me.wish = Vector2.UP
		_me.sprinting = true
		var in_air: int = 0
		var steps: int = 0
		for i: int in 90:
			await tree.physics_frame
			steps += 1
			in_air += 0 if _me.is_on_floor() else 1
		_me.wish = Vector2.ZERO
		_me.sprinting = false
		check(in_air <= 2, "in the air for %d of %d steps" % [in_air, steps])
		check(Vector2(_me.position.x - way[0].x, _me.position.z - way[0].z).length() > 6.0, "gets along")
		check(absf(_me.position.y - map.height_at(_me.position.x, _me.position.z)) < 0.25, "feet on the ground")
	await _wait(0.4)
	var before: Vector3 = _me.position
	await _wait(0.5)
	check(before.distance_to(_me.position) < 0.02, "does not slide while standing")


func test_things_and_jeeps_follow_the_ground() -> void:
	var map: ValleyMap = await _start_valley()
	var slope: Vector3 = map.on_ground(Vector3(-61, 0, -26))
	_referee._drop([Item.AMMO, -1, {}], slope + Vector3.UP * 0.5)
	var dropped: LootItem = _arena.loot.values().back()
	check(absf(dropped.position.y - slope.y) < 0.05, "a drop lies on the slope")
	check(dropped.global_basis.y.dot(map.ground_normal(slope.x, slope.z)) > 0.98, "and is tilted like it")
	var jeep: Vehicle = _arena.vehicles[0]
	_put(_me, jeep.position + Vector3.RIGHT * 2.0)
	_referee.use_vehicle(1, 0)
	_put(_me, map.on_ground(Vector3(-52, 0, -18.5)) + Vector3.UP * 0.1, deg_to_rad(52.0))
	_me.wish = Vector2.UP
	var tilt: float = 0.0
	for i: int in 70:
		await tree.physics_frame
		tilt = maxf(tilt, jeep.global_basis.y.angle_to(Vector3.UP))
	_me.wish = Vector2.ZERO
	check(tilt > deg_to_rad(6.0), "the jeep tilts: %.0f degrees" % rad_to_deg(tilt))
	check(jeep.position.y > slope.y - 2.0 and _me.velocity.length() > 3.0, "and climbs")
	_referee.use_vehicle(1, -1)
	await _wait(0.2)
	check(absf(jeep.position.y - map.height_at(jeep.position.x, jeep.position.z)) < 0.01, "parked on the ground")
	equal(_me.model.rotation, Vector3.ZERO, "the driver stands upright again")
	_me.position = map.on_ground(Vector3(5, 0, -30)) + Vector3.DOWN * 4.0
	await _wait(0.1)
	check(_me.position.y > map.height_at(_me.position.x, _me.position.z) - 0.2, "nobody stays below the ground")


## Freight wagons can be entered from the platform.
func test_wagons_are_entered_from_the_platform() -> void:
	var map: ValleyMap = await _start_valley()
	for wagon: Array in ValleyMap.TRAIN:
		if wagon[0] == &"box" and wagon[2] == 0:
			_put(_me, map.on_ground(Vector3(wagon[1], 0.0, 7.0)) + Vector3.UP * 0.05, PI)
			await _wait(0.1)
			_me.wish = Vector2.UP
			await until(func() -> bool: return _me.position.z > 9.8, "walks into the wagon", 2.0)
			_me.wish = Vector2.ZERO
			check(absf(_me.position.y - ValleyMap.RAIL_HEIGHT - ValleyMap.WAGON_FLOOR) < 0.15, "stands on its floor")


func test_paths_are_found_quickly() -> void:
	var map: ValleyMap = await _start_valley()
	var worst: float = 0.0
	var sum: float = 0.0
	for i: int in 40:
		var start: int = Time.get_ticks_usec()
		map.path_between(map.spawns[i % 8].origin, map.pads[(i * 7) % map.bot_pads][1])
		var spent: float = (Time.get_ticks_usec() - start) / 1000.0
		worst = maxf(worst, spent)
		sum += spent
	print("     paths: %.1f ms on average, %.1f at most" % [sum / 40.0, worst])
	check(worst < 60.0, "a path takes %.0f ms" % worst)


## Through every gate, both ways, upright and crouched, without jumping.
func test_gates_are_walked_through() -> void:
	for id: StringName in [VALLEY, &"fort"]:
		await _start_quiet(id)
		var middle: Vector3 = Vector3(-46.0, 0.0, -46.0) if id == VALLEY else Vector3.ZERO
		for gate: float in [-10.0, 10.0]:
			for way: float in [-1.0, 1.0]:
				for stance: Fighter.Stance in [Fighter.Stance.STAND, Fighter.Stance.CROUCH]:
					for side: float in [-0.7, 0.0, 0.7]:
						_put(_me, _arena.map.on_ground(middle + Vector3(gate - way * 2.4, 0.0, side)) + Vector3.UP * 0.05,
								-way * PI / 2.0)
						_me.set_stance(stance)
						await tree.physics_frame
						_me.wish = Vector2.UP
						var highest: float = 0.0
						var passed: bool = false
						for i: int in 260:
							await tree.physics_frame
							highest = maxf(highest, _me.position.y - _arena.map.height_at(_me.position.x, _me.position.z))
							passed = (_me.position.x - middle.x - gate) * way > 2.2
							if passed:
								break
						_me.wish = Vector2.ZERO
						check(passed, "%s: gate %.0f, way %.0f, stance %d, side %.1f stops at %s" \
								% [id, gate, way, stance, side, _me.position])
						check(highest < 0.6, "no flying: %.2f m" % highest)
		_me.set_stance(Fighter.Stance.STAND)
		await after_each()


## Stepping up must not become climbing.
func test_only_low_edges_are_stepped_on() -> void:
	await _start_quiet(&"dock")
	for high: float in [0.3, 0.5]:
		var at: Vector3 = Vector3(0.0, 40.0, 0.0)
		_arena.map._add_box(at + Vector3.DOWN * 0.5, Vector3(20.0, 1.0, 20.0), 0.0, false)
		_arena.map._add_box(at + Vector3(0.0, high / 2.0, -4.0), Vector3(20.0, high, 4.0), 0.0, false)
		_put(_me, at + Vector3.UP * 0.05)
		await _wait(0.2)
		_me.wish = Vector2.UP
		await _wait(1.0)
		_me.wish = Vector2.ZERO
		check((_me.position.z < -2.5) == (high < 0.4), "an edge of %.1f m: %s" % [high, _me.position])
		for i: int in 2:
			_arena.map.get_child(-1).free()


func test_below_bridges() -> void:
	var map: ValleyMap = await _start_valley()
	for bridge: Rect2 in ValleyMap.BRIDGES:
		var middle: Vector2 = bridge.get_center()
		var bed: Vector3 = map.shape_spot(middle)
		_put(_me, bed + Vector3.UP * 0.05)
		_me.set_stance(Fighter.Stance.CROUCH)
		await _wait(0.3)
		check(_me.position.y < bed.y + 0.5, "stays below the bridge: %.1f" % _me.position.y)
		_referee._drop([Item.AMMO, -1, {}], _me.position)
		check(absf(_referee.loot.values().back().at.y - map.soil_at(_me.position.x, _me.position.z)) < 0.3, "so does loot")
		_put(_me, map.on_ground(bed) + Vector3.UP * 0.05)
		await _wait(0.2)
		check(_me.position.y > ValleyMap.BRIDGE_HEIGHT, "and one can stand on it")
		_referee._drop([Item.AMMO, -1, {}], _me.position)
		check(_referee.loot.values().back().at.y > ValleyMap.BRIDGE_HEIGHT, "loot too")
		var path: PackedVector3Array = map.path_between(bed, map.spawns[0].origin)
		check(not path.is_empty() and not map._is_deck(Vector2i((Vector2(path[0].x, path[0].z) / ArenaMap.GRID_CELL).round())),
				"the way out begins beside the bridge")
		# The railing holds people, but lets shots through its gap.
		_put(_me, Vector3(middle.x, ValleyMap.BRIDGE_HEIGHT + 0.1, middle.y), -PI / 2.0)
		_me.set_stance(Fighter.Stance.STAND)
		_me.wish = Vector2.UP
		for i: int in 90:
			_me.wants_jump = i % 30 == 10
			await tree.physics_frame
		_me.wish = Vector2.ZERO
		check(_me.position.x < bridge.end.x and _me.position.y > ValleyMap.BRIDGE_HEIGHT, "nobody falls off")
		var out: Vector3 = Vector3(middle.x, ValleyMap.BRIDGE_HEIGHT + 0.76, middle.y + 0.1)
		check(not _referee.wall_between(out, out + Vector3.RIGHT * 4.0), "a gap between the rails")
		check(_referee.wall_between(out + Vector3.UP * 0.22, out + Vector3(4.0, 0.22, 0.0)), "a rail stops shots")


## Nobody leaves a jeep through a wall.
func test_leaving_a_jeep_beside_walls() -> void:
	var map: ValleyMap = await _start_valley()
	for jeep: Vehicle in _arena.vehicles:
		jeep.position.y -= 50.0
	await tree.physics_frame
	await tree.physics_frame
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 3
	var tries: int = 0
	var through: int = 0
	var refused: int = 0
	for i: int in 20000:
		var at: Vector3 = map.on_ground(Vector3(random.randf_range(-78.0, 78.0), 0.0, random.randf_range(-78.0, 78.0)))
		var yaw: float = random.randf() * TAU
		var left: Vector3 = Vector3.LEFT.rotated(Vector3.UP, yaw) * 1.3
		if not _me._fits(at + Vector3.UP * 0.03, 1.8, 0.8) or not _referee.wall_between(at + Vector3.UP, at + Vector3.UP + left):
			continue
		tries += 1
		_put(_me, at + Vector3.UP * 0.03, yaw)
		var place: Vector3 = _me.exit_place()
		if not place.is_finite():
			refused += 1
		elif _referee.wall_between(at + Vector3.UP * 1.1, place + Vector3.UP * 1.1):
			through += 1
	print("     jeep: %d places beside walls, %d without room" % [tries, refused])
	check(tries > 100 and through == 0, "%d of %d go through a wall" % [through, tries])
	check(refused * 20 < tries, "there is nearly always room: %d" % refused)


func test_grenades_stay_above_the_ground() -> void:
	var map: ValleyMap = await _start_valley()
	seed(5)
	var deep: int = 0
	for i: int in 3000:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.RIGHT, randf_range(-0.6, 0.8)).rotated(Vector3.UP, randf() * TAU)
		for point: Vector3 in _referee._flight(map.waypoints.pick_random() + Vector3.UP * 1.55, way):
			deep += 1 if point.y < map.soil_at(point.x, point.z) else 0
	randomize()
	check(deep == 0, "%d points below the ground" % deep)


## Twenty walkers follow bot paths all over the map; nobody may get stuck for good.
func test_paths_can_be_walked() -> void:
	var map: ValleyMap = await _start_valley()
	seed(11)
	for door: Door in map.doors:
		door.set_open(true)
	var walkers: Array[Fighter] = []
	var paths: Dictionary[Fighter, PackedVector3Array] = {}
	var still: Dictionary[Fighter, float] = {}
	for i: int in 20:
		var info: PlayerInfo = PlayerInfo.new()
		info.id = -100 - i
		var walker: Fighter = Fighter.new()
		walker.setup(info, Fighter.Role.BOT, Transform3D(Basis(), map.waypoints.pick_random() + Vector3.UP * 0.1))
		_arena.add_child(walker)
		walker.model.process_mode = Node.PROCESS_MODE_DISABLED
		walkers.append(walker)
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 64
	var arrived: int = 0
	var stuck: Array[Vector3] = []
	for step: int in 60 * 90:
		await tree.physics_frame
		for walker: Fighter in walkers:
			var path: PackedVector3Array = paths.get(walker, PackedVector3Array())
			while not path.is_empty() and Vector2(path[0].x - walker.position.x, path[0].z - walker.position.z).length() < 0.6:
				path.remove_at(0)
				arrived += 1 if path.is_empty() else 0
			if path.is_empty():
				path = map.path_between(walker.position, map.waypoints.pick_random())
			paths[walker] = path
			if path.is_empty():
				continue
			var way: Vector3 = path[0] - walker.position
			walker.yaw = lerp_angle(walker.yaw, atan2(-way.x, -way.z), 0.12)
			walker.wish = Vector2(way.x, way.z).normalized().rotated(walker.yaw) * 0.8
			still[walker] = 0.0 if walker.velocity.length() > 0.5 else still.get(walker, 0.0) + 1.0 / 60.0
			if still[walker] > 3.0:
				stuck.append(walker.position)
				walker.position = map.waypoints.pick_random() + Vector3.UP * 0.1
				still[walker] = 0.0
				paths[walker] = PackedVector3Array()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	randomize()
	print("     walkers: %d ways walked" % arrived)
	check(arrived > 40, "they get somewhere: %d" % arrived)
	check(stuck.is_empty(), "stuck at %s" % [stuck.slice(0, 8)])


## The bank behind the long house is high enough to jump from, but the roof is closed.
func test_nobody_jumps_onto_a_roof() -> void:
	var map: ValleyMap = await _start_valley()
	for z: float in [-31.0, -29.5, -28.0]:
		_put(_me, map.on_ground(Vector3(11.0, 0.0, z)) + Vector3.UP * 0.1, -PI / 2.0)
		await _wait(0.1)
		_me.wish = Vector2.UP
		_me.sprinting = true
		var on_roof: bool = false
		for i: int in 150:
			_me.wants_jump = _me.position.x > 13.6
			await tree.physics_frame
			on_roof = on_roof or map._is_indoors(_me.position) and _me.position.y > 10.0
		_me.wish = Vector2.ZERO
		_me.sprinting = false
		check(not on_roof, "on the roof from z %.1f" % z)


## A stuck bot jumps, then closes the place for a while and goes around it.
func test_stuck_bots_go_around() -> void:
	var map: ValleyMap = await _start_valley()
	var brain: BotBrain = _arena._brains[-1]
	_put(_bot, map.on_ground(Vector3(5.0, 0.0, -30.0)) + Vector3.UP * 0.05)
	var goal: Vector3 = map.on_ground(Vector3(-5.0, 0.0, -30.0))
	brain._path = map.path_between(_bot.position, goal)
	while brain._path.size() > 1 and brain._path[0].distance_to(_bot.position) < 1.0:
		brain._path.remove_at(0)
	var next: Vector3 = brain._path[0]
	brain._get_unstuck()
	check(_bot.wants_jump, "first a jump")
	brain._get_unstuck()
	var cell: Vector2i = Vector2i((Vector2(next.x, next.z) / ArenaMap.GRID_CELL).round())
	check(map._grid.is_point_solid(cell), "then the place is closed")
	check(not brain._path.is_empty() and not brain._path.has(next), "and the way leads around it")
	check(brain._path[-1].distance_to(goal) < 1.0, "to the same goal")
	Engine.time_scale = 20.0
	await tree.create_timer(ArenaMap.AVOID_TIME + 1.0).timeout
	Engine.time_scale = 1.0
	check(not map._grid.is_point_solid(cell), "later it is open again")
