extends TestCase


func test_world_to_map() -> void:
	var map: ZoneMap = ZoneMap.new()
	map.size = Vector2(150, 150)
	map.half = 22.0
	var centre: Vector2 = map.to_map(Vector2.ZERO)
	check(is_equal_approx(centre.x, 75.0) and is_equal_approx(centre.y, 75.0),
		"center maps to centre: %s" % centre)
	var low: Vector2 = map.to_map(Vector2(-22, -22))
	check(is_equal_approx(low.x, 0.0) and is_equal_approx(low.y, 0.0),
		"edge low maps to corner: %s" % low)
	var high: Vector2 = map.to_map(Vector2(22, 22))
	check(is_equal_approx(high.x, 150.0) and is_equal_approx(high.y, 150.0),
		"edge high maps to corner: %s" % high)
	map.free()


func test_draws_without_errors() -> void:
	var map: ZoneMap = ZoneMap.new()
	tree.root.add_child(map)
	map.size = Vector2(150, 150)
	map.has_zone = true
	map.shots = {Vector2(3, 3): 0.5}
	map.plans = [Rect2(-6, -4.5, 12, 9)]
	var radii: Array[float] = [34.0, 11.0, 0.2, 0.0]
	for radius: float in radii:
		map.zone = Vector3(0, 0, radius)
		map.next_zone = Vector3(2, 1, radius / 2.0)
		map.queue_redraw()
		await tree.process_frame
		await tree.process_frame
	check(map.is_inside_tree(), "still there")
	map.free()
