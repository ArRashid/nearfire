extends MatchCase
## How players look, which maps can be played, and what the match display tells.


func after_each() -> void:
	Settings.look_row = PlayerLook.for_slot(0).to_row()
	if tree.current_scene is Arena:
		await super.after_each()


func test_looks_from_outside_are_brought_into_the_lists() -> void:
	var wild: PlayerLook = PlayerLook.from_row(PackedInt32Array([99, -5, 77, 1000]))
	equal(wild.to_row(), PackedInt32Array([PlayerLook.BODIES.size() - 1, 0, PlayerLook.FINISHES.size() - 1,
			PlayerLook.COLORS.size() - 1]), "numbers are limited")
	equal(PlayerLook.from_row(PackedInt32Array([1, 2])).to_row(), PlayerLook.new().to_row(), "short rows are ignored")
	check(PlayerInfo.from_row([1, "Ann", 0, true]) == null, "a row without a look is refused")
	check(PlayerInfo.from_row([1, "Ann", 0, true, "blue"]) == null, "a look of text is refused")
	var sent: PlayerInfo = PlayerInfo.create(1, "Ann", 0, true, PlayerLook.from_row(PackedInt32Array([2, 8, 1, 5])))
	equal(PlayerInfo.from_row(sent.to_row()).look.to_row(), PackedInt32Array([2, 8, 1, 5]), "a look survives the trip")
	equal(PlayerLook.BODY_TITLES.size(), PlayerLook.BODIES.size(), "every soldier has a name")
	equal(PlayerLook.COLOR_TITLES.size(), PlayerLook.COLORS.size(), "every colour has a name")


func test_everybody_has_another_colour() -> void:
	Settings.look_row = PackedInt32Array([0, 0, 0, 4])
	Net.host_game("Me", 24680)
	Net.set_bot_count(7)
	var colors: Dictionary[int, bool] = {}
	for player: PlayerInfo in Net.roster.values():
		colors[player.look.color] = true
	equal(colors.size(), 8, "eight players, eight colours")
	equal(Net.roster[1].look.color, 4, "a person keeps the chosen one")
	Net.leave()


func test_only_fitting_maps_can_be_chosen() -> void:
	Net.host_game("Me", 24681)
	Net.set_map(&"fort")
	equal(Net.map_id, &"fort", "a map for this mode")
	Net.set_map(&"atlantis")
	equal(Net.map_id, &"fort", "an unknown map is refused")
	Net.set_map(&"dock")
	Net.set_mode(&"battle_royale")
	equal(Net.map_id, &"valley", "the mode brings its own map when the old one does not fit")
	Net.set_map(&"dock")
	equal(Net.map_id, &"valley", "a map that does not fit is refused")
	Net.leave()
	for mode: StringName in GameModes.ids():
		check(GameMaps.for_mode(mode).size() >= 3, "%s has maps" % mode)


func test_soldier_wears_the_look_and_moves() -> void:
	Settings.look_row = PackedInt32Array([1, 8, 1, 2])
	await _start()
	equal(_me.look_of.to_row(), PackedInt32Array([1, 8, 1, 2]), "look in the match")
	check(_me.look_of.is_female(), "voice fits the soldier")
	equal(_me.color(), PlayerLook.COLORS[2], "colour")
	var gun: MeshInstance3D = _me.model._weapon.find_children("*", "MeshInstance3D", true, false)[0]
	check(gun.get_surface_override_material(0) is ShaderMaterial, "the weapon is painted")
	_me.health = 20
	_put(_me, Vector3(-9.0, 0.0, 17.0))
	Input.action_press(&"move_forward")
	await _wait(0.5)
	equal(_me.model._legs, &"limp", "badly hurt soldiers limp")
	Input.action_release(&"move_forward")
	var skeleton: Skeleton3D = _bot.model._skeleton
	_put(_bot, _me.position + Vector3(0.0, 0.0, -4.0))
	_bot.wish = Vector2(0.0, -1.0)
	var before: Quaternion = skeleton.get_bone_pose_rotation(skeleton.find_bone("L_Thigh"))
	await _wait(0.3)
	check(not before.is_equal_approx(skeleton.get_bone_pose_rotation(skeleton.find_bone("L_Thigh"))), "legs move")


func test_slow_devices_get_a_smaller_picture() -> void:
	var guard: FrameGuard = FrameGuard.new()
	tree.root.add_child(guard)
	guard.set_process(false)
	var best: float = Settings.RENDER_SCALE[Settings.quality]
	tree.root.scaling_3d_scale = best
	guard.judge(30.0)
	check(tree.root.scaling_3d_scale < best, "less to draw")
	for i: int in 30:
		guard.judge(30.0)
	check(is_equal_approx(tree.root.scaling_3d_scale, FrameGuard.LOWEST), "but not below the limit")
	for i: int in 200:
		guard.judge(12.0)
	check(is_equal_approx(tree.root.scaling_3d_scale, best), "and back when there is time")
	FrameGuard.through_lens = true
	guard._change_lens()
	for i: int in 3:
		guard.judge(25.0)
	check(tree.root.scaling_3d_scale < FrameGuard.LENS_SCALE, "less behind the lens too")
	for i: int in 200:
		guard.judge(12.0)
	check(is_equal_approx(tree.root.scaling_3d_scale, FrameGuard.LENS_SCALE), "and it comes back")
	guard.judge(25.0)
	check(guard._lens_patience > FrameGuard.PATIENCE, "but a failed try makes careful")
	FrameGuard.through_lens = false
	guard._change_lens()
	check(is_equal_approx(tree.root.scaling_3d_scale, best), "the rest is not touched")
	guard.free()


func test_match_display() -> void:
	await _start()
	var combat: CombatHud = _arena._hud.combat
	equal(combat._status._values[0], "0 / 20", "own score and goal")
	equal(combat.small_map.half, _arena.map.half, "the small map fits the map")
	_put(_me, Vector3(0.0, 0.0, 5.0))
	_put(_bot, Vector3(0.0, 0.0, 0.0))
	_referee.hurt(-1, 1, 200, Weapon.Id.RIFLE, HitZone.HEAD)
	await _wait(0.1)
	check(combat._kill.text.contains("Headshot"), "own elimination is announced")
	equal(combat._feed.get_child_count(), 1, "kill list")
	equal(combat._status._values[0], "1 / 20", "score counts")
	_arena._hud.toggle_scores()
	check(_arena._hud._scores.visible, "score list opens")
	equal(_arena._hud._scores._rows.get_child_count(), 3, "title and two players")
	_arena._hud.toggle_scores()
	check(not _arena._hud._scores.visible, "and closes")
	_arena.time_left = Arena.LAST_CALL + 0.02
	await _wait(0.1)
	equal(combat._note.text, "One minute left", "last call")


## Models from tools/blender/build_valley.py and build_trees.py carry no pictures of their own.
func test_models_without_pictures_are_dressed_by_the_game() -> void:
	for piece: String in ["wagon_box", "track", "barn", "station", "pine#Near", "broad#OakFar", "plants#Grass"]:
		var scene: Node3D = WorldStyle.open_piece("world/" + piece)
		var parts: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		check(not parts.is_empty(), piece + " has a mesh")
		for part: MeshInstance3D in parts:
			for i: int in part.mesh.get_surface_count():
				var paint: Material = part.mesh.surface_get_material(i)
				check(paint is ShaderMaterial or (paint as StandardMaterial3D).albedo_texture != null, piece + " has a picture")
		scene.free()


func test_a_forest_shows_one_level_at_a_time() -> void:
	var wood: Node3D = Node3D.new()
	WorldStyle.add_forest(wood, "world/pine#", [Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3(90.0, 0.0, 0.0))], 30.0, 70.0)
	equal(wood.get_child_count(), 6, "two squares with three levels")
	for i: int in 2:
		equal((wood.get_child(i * 3) as GeometryInstance3D).visibility_range_end, 30.0, "whole trees end")
		equal((wood.get_child(i * 3 + 1) as GeometryInstance3D).visibility_range_begin, 30.0, "simple ones begin")
		equal((wood.get_child(i * 3 + 2) as GeometryInstance3D).visibility_range_begin, 70.0, "pictures begin")
	wood.free()


func test_all_far_trees_are_two_draw_calls() -> void:
	var map: Node3D = Node3D.new()
	var here: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3(9.0, 0.0, 0.0))]
	var groups: Array[Array] = []
	for piece: String in ["pine#", "broad#Oak", "broad#Birch"]:
		groups.append(["world/%sFar" % piece, here, Vector3(4.5, 3.0, 0.0)])
	WorldStyle.add_far_trees(map, groups, 72.0)
	equal(map.get_child_count(), 2, "one mesh for each sheet of leaves")
	for node: MeshInstance3D in map.get_children():
		equal((node.material_override as ShaderMaterial).get_shader_parameter("seen_after"), 72.0, "hides nearby")
		var middles: PackedFloat32Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
		equal(Vector3(middles[0], middles[1], middles[2]), Vector3(4.5, 3.0, 0.0), "knows the middle of its group")
	var near: MeshInstance3D = WorldStyle.open_piece("world/pine#Far").find_children("*", "MeshInstance3D", true, false)[0]
	check((near.mesh.surface_get_material(0) as ShaderMaterial).get_shader_parameter("seen_after") == null,
			"trees nearby keep their own material")
	near.owner.free()
	map.free()


func test_a_jeep_takes_few_draw_calls() -> void:
	var jeep: Node3D = (load("res://assets/world/jeep.glb") as PackedScene).instantiate()
	var surfaces: int = 0
	for mesh: MeshInstance3D in jeep.find_children("*", "MeshInstance3D", true, false):
		surfaces += mesh.mesh.get_surface_count()
	equal(surfaces, 6, "body, glass and four wheels")
	jeep.free()


func test_graphics_setting_changes_the_shadows() -> void:
	var before: int = Settings.quality
	var place: Node3D = Node3D.new()
	tree.root.add_child(place)
	WorldStyle.add_lighting(place)
	var sun: DirectionalLight3D = place.find_children("*", "DirectionalLight3D", true, false)[0]
	for level: int in 3:
		Settings.quality = level
		Settings.changed.emit()
		equal(sun.shadow_enabled, level > 0, "shadows from Medium on")
	check(sun.directional_shadow_max_distance > 50.0, "High shows shadows further away")
	place.free()
	Settings.quality = before
	Settings.changed.emit()


## A soldier on level ground, moved by hand: 60 steps a second, without waiting for them.
func _soldier() -> SoldierModel:
	var soldier: SoldierModel = SoldierModel.new()
	tree.root.add_child(soldier)
	soldier.set_process(false)
	soldier.set_render_layer(2) # Always in full detail.
	return soldier


func _steps(soldier: SoldierModel, velocity: Vector3, seconds: float, stance: Fighter.Stance = Fighter.Stance.STAND,
		each: Callable = Callable()) -> void:
	for i: int in int(seconds * 60.0):
		soldier.position += velocity / 60.0
		soldier.animate(velocity, true, stance)
		soldier._process(1.0 / 60.0)
		soldier._skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
		if each.is_valid():
			each.call()


func test_feet_on_the_ground_stay_where_they_are() -> void:
	var soldier: SoldierModel = _soldier()
	var skeleton: Skeleton3D = soldier._skeleton
	var toe: int = skeleton.find_bone("L_Toe0")
	# The bones go back to the animation after the skeleton was drawn, so look at them in between.
	var seen: Array[Vector3] = [Vector3.ZERO]
	soldier._rig.modification_processed.connect(func() -> void:
			seen[0] = skeleton.global_transform * skeleton.get_bone_global_pose(toe).origin)
	for way: Array in [["ahead", Vector3(0.0, 0.0, -4.7), 0], ["left", Vector3(-4.1, 0.0, 0.0), 0],
			["back", Vector3(0.0, 0.0, 3.5), 0], ["sprinting", Vector3(0.0, 0.0, -6.58), 0],
			["crouching", Vector3(0.0, 0.0, -2.35), 1]]:
		_steps(soldier, way[1], 1.0, way[2])
		var result: Array = [0.0, 0, Vector3.INF] # Longest way of a standing foot, times it stood, where.
		_steps(soldier, way[1], 1.5, way[2], func() -> void:
			if soldier._moves.swing(true) > 0.0:
				result[2] = Vector3.INF
			elif result[2] == Vector3.INF:
				result[2] = seen[0]
				result[1] += 1
			else:
				result[0] = maxf(result[0], Vector2(seen[0].x - result[2].x, seen[0].z - result[2].z).length()))
		check(result[1] >= 2, "%s: takes steps" % way[0])
		check(result[0] < 0.06, "%s: a standing foot slides %.1f cm" % [way[0], result[0] * 100.0])
	soldier.free()


func test_every_direction_has_its_own_steps() -> void:
	var soldier: SoldierModel = _soldier()
	for way: Array in [[Vector3(-4.1, 0.0, 0.0), &"RunL"], [Vector3(4.1, 0.0, 0.0), &"RunR"],
			[Vector3(0.0, 0.0, 3.5), &"RunB"], [Vector3(0.0, 0.0, -4.7), &"RunF"]]:
		_steps(soldier, way[0], 1.2)
		var weights: Dictionary[StringName, float] = soldier._moves._weights
		var most: StringName = weights.keys().reduce(func(a: StringName, b: StringName) -> StringName:
			return a if weights[a] >= weights[b] else b)
		equal(most, way[1], "legs for %s" % way[0])
	check(absf(soldier._leg_turn) < 0.1, "hips look ahead when running ahead")
	soldier.free()


func test_hits_push_away_from_the_shooter() -> void:
	var soldier: SoldierModel = _soldier()
	_steps(soldier, Vector3.ZERO, 0.5)
	for from: Vector3 in [Vector3(0.0, 0.0, -9.0), Vector3(9.0, 0.0, 0.0)]:
		soldier.flinch(HitZone.HEAD, from)
		_steps(soldier, Vector3.ZERO, 0.08)
		var top: Vector3 = soldier._bent.cross(Vector3.UP) # Where the head goes.
		check(top.dot(-from.normalized()) > 0.1, "the head goes away from %s: %s" % [from, top])
		_steps(soldier, Vector3.ZERO, 1.5)
		check(soldier._bent.length() < 0.02, "and comes back")
	for zone: int in [HitZone.HEAD, HitZone.CHEST, HitZone.STOMACH, HitZone.ARMS, HitZone.LEGS]:
		for i: int in 20:
			soldier.flinch(zone, Vector3(0.0, 0.0, -9.0))
		check(soldier._bending.length() < 17.1, "many hits at once do not break the back")
	soldier.flinch() # A blast from nowhere.
	_steps(soldier, Vector3.ZERO, 0.1)
	soldier.free()


func test_the_dead_fall_away_from_the_shooter() -> void:
	for from: Vector3 in [Vector3(0.0, 0.0, -9.0), Vector3(0.0, 0.0, 9.0)]:
		for i: int in 6:
			var soldier: SoldierModel = _soldier()
			_steps(soldier, Vector3.ZERO, 0.3)
			soldier.set_alive(false, from)
			var move: StringName = soldier._moves.death
			var known: Array[StringName] = SoldierModel.FALL_AHEAD if from.z > 0.0 else SoldierModel.FALL_BACK
			check(move in known or move == &"DeathKnees", "%s for a shot from %s" % [move, from])
			_steps(soldier, Vector3.ZERO, 2.5)
			var head: Vector3 = soldier._skeleton.global_transform \
					* soldier._skeleton.get_bone_global_pose(soldier._skeleton.find_bone("Head")).origin
			check(head.y < 0.5 and head.y > 0.0, "%s ends on the ground: %.2f m" % [move, head.y])
			if move != &"DeathKnees":
				check(head.z * signf(from.z) < 0.0, "%s goes away from the shot: %s" % [move, head])
			soldier.free()
