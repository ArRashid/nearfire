extends RefCounted
## Shapes the ground of Iron Valley and grows its woods. Started by tools/build_valley.gd.

const SIDE: int = 256
const HALF: float = SIDE / 2.0
const EDGE: float = 80.0
## From north to south: z, height.
const PROFILE: Array[Vector2] = [Vector2(-128, 34), Vector2(-96, 25), Vector2(-80, 17.5), Vector2(-62, 14.5),
		Vector2(-42, 11.0), Vector2(-24, 7.2), Vector2(-8, 4.6), Vector2(10, 4.0), Vector2(26, 3.5),
		Vector2(40, 3.0), Vector2(54, 4.8), Vector2(68, 8.6), Vector2(80, 11.5), Vector2(96, 19), Vector2(128, 30)]
## x, z, metres up, radius: hills and hollows.
const HILLS: Array[Vector4] = [Vector4(-46, -46, 6.5, 19), Vector4(9, -29, 4.6, 9), Vector4(63, -12, 5.0, 11),
		Vector4(-22, 44, 3.6, 9), Vector4(56, 70, 5.0, 13), Vector4(-70, 36, 5.5, 10), Vector4(-12, -26, -1.4, 9),
		Vector4(14, 71, 2.6, 9), Vector4(-26, -66, 2.5, 10), Vector4(70, -72, 3.0, 12), Vector4(-24, -20, 2.4, 7),
		Vector4(8, 27, 1.6, 7), Vector4(-60, 22, 2.0, 7), Vector4(-70, -66, 3.0, 12)]
## Woods: x, z, radius along x and z.
const WOODS: Array[Vector4] = [Vector4(16, 71, 25, 11), Vector4(58, 69, 17, 11), Vector4(-71, 37, 9, 11),
		Vector4(-24, -67, 16, 10), Vector4(-73, -45, 6, 20), Vector4(68, -14, 9, 10), Vector4(14, -70, 18, 8),
		Vector4(73, -68, 8, 11), Vector4(-22, 45, 8, 6), Vector4(-22, -22, 7, 6), Vector4(-70, 72, 9, 7)]
const ROAD_HALF: float = 1.9
const STREAM_HALF: float = 1.5
const SPACING: float = 3.3
## Nobody should have to run farther than this to hide.
const COVER_EVERY: float = 8.5

var _heights: PackedFloat32Array = []
var _road: PackedFloat32Array = []
var _stream: PackedFloat32Array = []
var _bed: PackedFloat32Array = []
var _noise: FastNoiseLite = FastNoiseLite.new()
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _shape: TerrainShape = TerrainShape.new()
## Everything one can hide behind: x, z.
var _cover: Array[Vector2] = []


func build() -> void:
	_noise.seed = 21
	_noise.frequency = 1.0
	_noise.fractal_octaves = 1
	_random.seed = 9
	_heights.resize((SIDE + 1) * (SIDE + 1))
	for i: int in _heights.size():
		_heights[i] = _wild(_at(i))
	for yard: Array in ValleyMap.YARDS:
		_flatten(yard[0], yard[1], yard[2], yard[3])
	_road = _distances(ValleyMap.ROADS)
	_grade_roads()
	for house: Array in ValleyMap.HOUSES:
		_flatten(house[1], ValleyMap.house_size(house) / 2.0 + Vector2.ONE * 1.7, NAN, 3.6)
	_flatten(Vector2(0.0, ValleyMap.TRACKS.x + 2.4), Vector2(200.0, 5.4), ValleyMap.RAIL_HEIGHT, 5.0)
	for bridge: Rect2 in ValleyMap.BRIDGES:
		_flatten(bridge.get_center(), bridge.size / 2.0 + Vector2(0.8, 1.6), ValleyMap.BRIDGE_HEIGHT, 4.0)
	for spot: Vector2 in ValleyMap.STARTS + ValleyMap.JEEPS:
		_flatten(spot, Vector2.ONE * 1.6, NAN, 4.0)
	for thing: Array in ValleyMap.THINGS:
		if not ValleyMap.HOUSES.any(func(house: Array) -> bool:
				var off: Vector2 = ((house[1] as Vector2) - (thing[1] as Vector2)).abs()
				return off.x < 9.0 and off.y < 8.0):
			_flatten(thing[1], Vector2.ONE * 0.8, NAN, 3.0)
	_raise_border()
	_dig_stream()
	_shape.side = SIDE
	_shape.heights = _heights
	_paint_ground()
	_grow_woods()
	_add_cover()
	_draw_picture()
	var low: float = INF
	var high: float = -INF
	for i: int in _heights.size():
		if absf(_at(i).x) < 74.0 and absf(_at(i).y) < 74.0:
			low = minf(low, _heights[i])
			high = maxf(high, _heights[i])
	print("Heights where people walk: %.1f to %.1f m" % [low, high])
	for kind: StringName in _shape.plants:
		print("%s: %d" % [kind, _shape.plants[kind].size()])
	print("Saved: ", ResourceSaver.save(_shape, ValleyMap.SHAPE, ResourceSaver.FLAG_COMPRESS))


func _at(index: int) -> Vector2:
	return Vector2(index % (SIDE + 1) - HALF, index / (SIDE + 1) - HALF)


func _index(at: Vector2) -> int:
	return clampi(roundi(at.y + HALF), 0, SIDE) * (SIDE + 1) + clampi(roundi(at.x + HALF), 0, SIDE)


## From -1 to 1; size is how many metres a hill is wide.
func _bumps(at: Vector2, size: float) -> float:
	return clampf(_noise.get_noise_2dv(at / size) * 1.6, -1.0, 1.0)


func _wild(at: Vector2) -> float:
	var z: float = at.y + _bumps(at + Vector2(300.0, 0.0), 70.0) * 9.0
	var height: float = PROFILE.back().y
	for i: int in PROFILE.size() - 1:
		if z < PROFILE[i + 1].x:
			var share: float = clampf(inverse_lerp(PROFILE[i].x, PROFILE[i + 1].x, z), 0.0, 1.0)
			height = cubic_interpolate(PROFILE[i].y, PROFILE[i + 1].y, PROFILE[maxi(i - 1, 0)].y,
					PROFILE[mini(i + 2, PROFILE.size() - 1)].y, share)
			break
	for hill: Vector4 in HILLS:
		height += hill.z * exp(-at.distance_squared_to(Vector2(hill.x, hill.y)) / (hill.w * hill.w))
	return maxf(height + _bumps(at, 32.0) * 1.3 + _bumps(at, 13.0) * 0.45 + _bumps(at, 5.0) * 0.12, 1.6)


## Height NAN keeps the average of what was there.
func _flatten(middle: Vector2, half_size: Vector2, height: float, blend: float) -> void:
	if is_nan(height):
		var sum: float = 0.0
		var count: int = 0
		for i: int in _heights.size():
			var off: Vector2 = (_at(i) - middle).abs() - half_size
			if off.x <= 0.0 and off.y <= 0.0:
				sum += _heights[i]
				count += 1
		height = snappedf(sum / count, 0.1)
	for i: int in _heights.size():
		var away: float = ((_at(i) - middle).abs() - half_size).max(Vector2.ZERO).length()
		if away < blend:
			_heights[i] = lerpf(height, _heights[i], smoothstep(0.0, blend, away))


func _along(line: Array, step: float) -> PackedVector2Array:
	var points: PackedVector2Array = []
	for i: int in line.size() - 1:
		var from: Vector2 = line[i]
		var to: Vector2 = line[i + 1]
		var count: int = ceili(from.distance_to(to) / step)
		for k: int in count:
			points.append(from.lerp(to, float(k) / count))
	points.append(line.back())
	# Corners become curves.
	for turn: int in 40:
		var before: PackedVector2Array = points.duplicate()
		for i: int in range(1, points.size() - 1):
			points[i] = (before[i - 1] + before[i] * 2.0 + before[i + 1]) / 4.0
	return points


## Distance of every point to the nearest of some lines, up to 14 metres.
func _distances(lines: Array) -> PackedFloat32Array:
	var found: PackedFloat32Array = []
	found.resize(_heights.size())
	found.fill(99.0)
	for line: Array in lines:
		for spot: Vector2 in _along(line, 0.5):
			_near(spot, 14, func(index: int, away: float) -> void: found[index] = minf(found[index], away))
	return found


func _near(spot: Vector2, reach: int, what: Callable) -> void:
	var middle: Vector2i = Vector2i(spot.round())
	for x: int in range(middle.x - reach, middle.x + reach + 1):
		for z: int in range(middle.y - reach, middle.y + reach + 1):
			if absi(x) <= HALF and absi(z) <= HALF:
				what.call(_index(Vector2(x, z)), spot.distance_to(Vector2(x, z)))


## Roads climb evenly and lie level from side to side.
func _grade_roads() -> void:
	var sums: PackedFloat32Array = []
	var weights: PackedFloat32Array = []
	sums.resize(_heights.size())
	weights.resize(_heights.size())
	for line: Array in ValleyMap.ROADS:
		var points: PackedVector2Array = _along(line, 0.5)
		var levels: PackedFloat32Array = []
		for spot: Vector2 in points:
			levels.append(_heights[_index(spot)])
		for turn: int in 160:
			var before: PackedFloat32Array = levels.duplicate()
			for i: int in range(1, levels.size() - 1):
				levels[i] = (before[i - 1] + before[i] + before[i + 1]) / 3.0
		for i: int in points.size():
			_near(points[i], 7, func(index: int, away: float) -> void:
				var weight: float = exp(-away * away * 1.2)
				sums[index] += levels[i] * weight
				weights[index] += weight)
	for i: int in _heights.size():
		if _road[i] < 6.5 and weights[i] > 0.0:
			_heights[i] = lerpf(sums[i] / weights[i], _heights[i], smoothstep(ROAD_HALF + 0.3, 6.5, _road[i]))


## Steep rock on all sides instead of a wall.
func _raise_border() -> void:
	for i: int in _heights.size():
		var at: Vector2 = _at(i)
		var out: float = maxf(absf(at.x), absf(at.y)) + _bumps(at + Vector2(0.0, 500.0), 14.0) * 1.8
		var up: float = smoothstep(EDGE - 4.5, EDGE + 2.5, out)
		var cliff: float = 10.5 + _bumps(at + Vector2(900.0, 0.0), 40.0) * 4.0
		var behind: float = maxf(out - EDGE - 2.0, 0.0)
		_heights[i] += up * cliff + behind * 0.16 + behind * 0.14 * _bumps(at, 28.0)
		if absf(at.x) > EDGE - 5.0: # The railway leaves through a cutting.
			var away: float = maxf(absf(at.y - ValleyMap.TRACKS.x - 2.4) - 5.0, 0.0)
			_heights[i] = minf(_heights[i], ValleyMap.RAIL_HEIGHT + away * 1.9 + maxf(absf(at.x) - 112.0, 0.0) * 4.0)


func _dig_stream() -> void:
	_stream = _distances([ValleyMap.STREAM])
	_bed.resize(_heights.size())
	var points: PackedVector2Array = _along(ValleyMap.STREAM, 0.5)
	for i: int in points.size():
		var level: float = lerpf(ValleyMap.STREAM_LEVELS.x, ValleyMap.STREAM_LEVELS.y, float(i) / points.size())
		_near(points[i], 14, func(index: int, away: float) -> void:
			if away <= _stream[index] + 0.001:
				_bed[index] = level)
	for i: int in _heights.size():
		if _stream[i] < 14.0:
			var steep: float = 0.5 + _bumps(_at(i), 9.0) * 0.12
			if maxf(absf(_at(i).x), absf(_at(i).y)) > EDGE - 3.0:
				steep = 1.7
			var bank: float = maxf(_stream[i] - STREAM_HALF, 0.0) * steep
			_heights[i] = minf(_heights[i], _bed[i] + bank)


# --- Ground --------------------------------------------------------------------------

func _smooth(values: PackedFloat32Array, at: Vector2) -> float:
	var fx: float = clampf(at.x + HALF, 0.0, SIDE - 0.001)
	var fz: float = clampf(at.y + HALF, 0.0, SIDE - 0.001)
	var i: int = int(fz) * (SIDE + 1) + int(fx)
	return lerpf(lerpf(values[i], values[i + 1], fposmod(fx, 1.0)),
			lerpf(values[i + SIDE + 1], values[i + SIDE + 2], fposmod(fx, 1.0)), fposmod(fz, 1.0))


func _wood_at(at: Vector2) -> float:
	var most: float = 0.0
	for wood: Vector4 in WOODS:
		var off: Vector2 = (at - Vector2(wood.x, wood.y)) / Vector2(wood.z, wood.w)
		most = maxf(most, 1.0 - smoothstep(0.7, 1.05, off.length() + _bumps(at, 9.0) * 0.15))
	return most


func _paint_ground() -> void:
	var steep: PackedFloat32Array = []
	var hollow: PackedFloat32Array = []
	for i: int in _heights.size():
		var x: int = i % (SIDE + 1)
		var z: int = i / (SIDE + 1)
		steep.append(_shape.steepness(x, z))
		var around: float = 0.0
		for turn: int in 8:
			var ring: Vector2 = Vector2.from_angle(turn * PI / 4.0) * 3.5
			around += _shape.point(roundi(x + ring.x), roundi(z + ring.y)) / 8.0
		hollow.append(around - _heights[i])
	var size: int = SIDE * 2
	var image: Image = Image.create_empty(size, size, true, Image.FORMAT_RGBA8)
	for px: int in size:
		for pz: int in size:
			var at: Vector2 = (Vector2(px, pz) + Vector2.ONE * 0.5) / 2.0 - Vector2.ONE * HALF
			var rough: float = _bumps(at, 3.2) * 0.5 + _bumps(at + Vector2(77.0, 0.0), 1.3) * 0.4
			var rock: float = smoothstep(0.62, 0.92, _smooth(steep, at) + rough * 0.18)
			var road: float = _smooth(_road, at)
			var gravel: float = 1.0 - smoothstep(ROAD_HALF - 0.5, ROAD_HALF + 0.5, road + rough * 0.7)
			gravel *= 0.55 + 0.45 * (1.0 - smoothstep(0.0, 0.45, absf(road - 0.85))) # Two worn tracks.
			var earth: float = 1.0 - smoothstep(ROAD_HALF, ROAD_HALF + 1.5, road + rough)
			for track: float in [ValleyMap.TRACKS.x, ValleyMap.TRACKS.y]:
				gravel = maxf(gravel, 1.0 - smoothstep(1.7, 2.5, absf(at.y - track) + rough * 0.5))
			var stream: float = _smooth(_stream, at)
			gravel = maxf(gravel, 1.0 - smoothstep(1.4, 2.6, stream + rough))
			earth = maxf(earth, 0.8 - smoothstep(2.0, 4.5, stream + rough))
			for yard: Array in ValleyMap.YARDS:
				var away: float = ((at - (yard[0] as Vector2)).abs() - (yard[1] as Vector2)).max(Vector2.ZERO).length()
				var inside: float = 1.0 - smoothstep(0.0, 2.5, away + rough * 1.5)
				gravel = maxf(gravel, inside * float(yard[4]) * clampf(0.6 + rough, 0.0, 1.0))
				earth = maxf(earth, inside * float(yard[5]) * clampf(0.75 + rough, 0.0, 1.0))
			var shade: float = clampf(_smooth(hollow, at) * 0.22, -0.12, 0.3)
			for house: Array in ValleyMap.HOUSES:
				var out: float = ((at - (house[1] as Vector2)).abs() - ValleyMap.house_size(house) / 2.0).max(Vector2.ZERO).length()
				earth = maxf(earth, 1.0 - smoothstep(0.6, 2.6, out + rough * 1.2))
				shade = maxf(shade, 0.35 * (1.0 - smoothstep(0.0, 1.3, out)))
			var wood: float = _wood_at(at)
			earth = maxf(earth, wood * clampf(0.55 + rough, 0.0, 0.85))
			shade += wood * 0.16
			gravel *= 1.0 - rock
			earth *= 1.0 - maxf(rock, gravel)
			image.set_pixel(px, pz, Color(earth, rock, gravel, clampf(0.85 - shade, 0.0, 1.0)))
	image.generate_mipmaps()
	_shape.ground = image


# --- Plants and cover ------------------------------------------------------------------

func _is_free(at: Vector2, room: float) -> bool:
	var index: int = _index(at)
	if _road[index] < ROAD_HALF + room or _stream[index] < STREAM_HALF + room:
		return false
	if absf(at.y - ValleyMap.TRACKS.x - 2.4) < 5.0 + room:
		return false
	for yard: Array in ValleyMap.YARDS:
		if ((at - (yard[0] as Vector2)).abs() - (yard[1] as Vector2)).max(Vector2.ZERO).length() < room:
			return false
	for house: Array in ValleyMap.HOUSES:
		if ((at - (house[1] as Vector2)).abs() - ValleyMap.house_size(house) / 2.0).max(Vector2.ZERO).length() < 2.2 + room:
			return false
	for keep: Array in ValleyMap.COVER:
		if at.distance_to(keep[1]) < 2.4 + room:
			return false
	for pad: Array in ValleyMap.THINGS:
		if at.distance_to(pad[1]) < 1.6 + room:
			return false
	for line: Array in ValleyMap.WALLS:
		for i: int in line.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])) < 0.6 + room:
				return false
	for fence: Array in ValleyMap.FENCES:
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, fence[0], fence[1])) < 0.6 + room:
			return false
	if at.distance_to(ValleyMap.WATER_TOWER) < 3.0 + room or absf(at.y - ValleyMap.POLES_Z) < 0.8 + room and at.x < EDGE:
		return false
	for barrel: Vector2 in ValleyMap.BARRELS + ValleyMap.JEEPS:
		if at.distance_to(barrel) < 2.0 + room:
			return false
	for start: Vector2 in ValleyMap.STARTS:
		if at.distance_to(start) < 2.0 + room:
			return false
	return true


## Turn NAN is a random one.
func _plant(kind: StringName, at: Vector2, size: float, turn: float = NAN) -> void:
	if not _shape.plants.has(kind):
		_shape.plants[kind] = PackedVector4Array()
	_shape.plants[kind].append(Vector4(at.x, at.y, roundf(_random.randf() * 360.0) if is_nan(turn) else turn, size))


func _grow_woods() -> void:
	var trunks: Dictionary[Vector2i, bool] = {}
	for attempt: int in 16000:
		var at: Vector2 = Vector2(_random.randf_range(-112.0, 112.0), _random.randf_range(-112.0, 112.0))
		var out: float = maxf(absf(at.x), absf(at.y))
		var wanted: float = _wood_at(at)
		if out > EDGE - 1.0:
			wanted = 0.55 if out < 94.0 else 0.2
		elif _shape.steepness(roundi(at.x + HALF), roundi(at.y + HALF)) > 0.75:
			continue
		elif wanted < 0.1:
			wanted = 0.012 # A few stand alone.
		if _random.randf() > wanted or not _is_free(at, 0.8):
			continue
		var cell: Vector2i = Vector2i((at / SPACING).floor())
		var crowded: bool = false
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				crowded = crowded or trunks.has(cell + Vector2i(x, z)) and (x == 0 or z == 0 or out < EDGE)
		if crowded:
			continue
		trunks[cell] = true
		# Pines in the north and on the hills around, broad leaves near the water.
		var kind: StringName = &"pine" if _random.randf() < 0.72 else &"oak"
		if out < EDGE:
			var damp: float = at.y / 60.0 + _bumps(at + Vector2(40.0, 0.0), 40.0) * 0.7
			kind = &"pine" if damp < 0.35 else &"oak" if damp < 0.95 else &"birch"
			if kind == &"pine" and _random.randf() < 0.28:
				kind = &"young_pine"
		_plant(kind, at, snappedf(_random.randf_range(0.8, 1.2), 0.01))
		if out < EDGE:
			_cover.append(at)
	var row: int = SIDE / 4
	_shape.woods.resize(row * row)
	for i: int in row * row:
		_shape.woods[i] = int(_wood_at((Vector2(i % row, i / row) + Vector2.ONE * 0.5) * 4.0 - Vector2.ONE * HALF) > 0.45)
	for side: int in 4: # Real rock in front of the cliffs around the map.
		for i: int in 17:
			var spot: Vector2 = Vector2((i - 8) * 9.4 + _random.randf_range(-2.0, 2.0), -EDGE - 1.6).rotated(side * PI / 2.0)
			if absf(spot.y - ValleyMap.TRACKS.x - 2.4) < 9.0 or _stream[_index(spot)] < 6.0:
				continue
			_plant([&"cliff_a", &"cliff_b", &"cliff_c"][_random.randi() % 3], spot, snappedf(_random.randf_range(1.1, 1.6), 0.01), -side * 90.0)
	for attempt: int in 2600: # Undergrowth.
		var at: Vector2 = Vector2(_random.randf_range(-78.0, 78.0), _random.randf_range(-78.0, 78.0))
		if _random.randf() < 0.02 + _wood_at(at) * 0.12 and _is_free(at, 0.6):
			_plant(&"bush", at, snappedf(_random.randf_range(0.7, 1.2), 0.01))


## Stones and logs wherever one would stand in the open for too long.
func _add_cover() -> void:
	for entry: Array in ValleyMap.COVER:
		_cover.append(entry[1])
	for house: Array in ValleyMap.HOUSES:
		_cover.append(house[1])
	for attempt: int in 9000:
		var at: Vector2 = Vector2(_random.randf_range(-75.0, 75.0), _random.randf_range(-75.0, 75.0))
		if not _is_free(at, 1.2) or _shape.steepness(roundi(at.x + HALF), roundi(at.y + HALF)) > 0.6:
			continue
		if _cover.any(func(other: Vector2) -> bool: return other.distance_to(at) < COVER_EVERY):
			continue
		_cover.append(at)
		var on_farm: bool = at.distance_to(ValleyMap.FIELD) < 17.0
		_plant(&"hay" if on_farm else [&"rock", &"rock", &"slab", &"boulder", &"log"][_random.randi() % 5], at,
				snappedf(_random.randf_range(0.85, 1.3), 0.01))


# --- Small map ---------------------------------------------------------------------------

func _draw_picture() -> void:
	var size: int = int(EDGE) * 2
	var image: Image = Image.create_empty(size * 2, size * 2, false, Image.FORMAT_RGB8)
	for px: int in size * 2:
		for pz: int in size * 2:
			var at: Vector2 = Vector2(px, pz) / 2.0 - Vector2.ONE * EDGE
			var ground: Color = _shape.ground_color(at.x, at.y)
			var color: Color = Color(0.29, 0.33, 0.22).lerp(Color(0.36, 0.33, 0.25), ground.r)
			color = color.lerp(Color(0.17, 0.23, 0.15), _wood_at(at) * 0.8)
			color = color.lerp(Color(0.36, 0.35, 0.33), ground.g)
			color = color.lerp(Color(0.58, 0.54, 0.45), ground.b * 0.8)
			if _smooth(_stream, at) < 1.9:
				color = Color(0.24, 0.36, 0.42)
			var slope: float = _shape.height_at(at.x + 1.0, at.y + 1.0) - _shape.height_at(at.x - 1.0, at.y - 1.0)
			color *= clampf(1.0 + slope * 0.2, 0.55, 1.45) * (1.15 + _shape.height_at(at.x, at.y) * 0.03)
			for track: float in [ValleyMap.TRACKS.x, ValleyMap.TRACKS.y]:
				if absf(at.y - track) < 0.8:
					color = Color(0.13, 0.13, 0.13) if int(at.x * 2.0) % 4 < 3 else Color(0.5, 0.48, 0.44)
			image.set_pixel(px, pz, color)
	_shape.picture = image
