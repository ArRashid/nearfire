class_name QrDecoder
extends RefCounted
## Finds and reads a QR code made by QrEncoder in a photo, screenshot or camera frame.
## Static and free of nodes, so it can run on a worker thread.

const LIVE_SIZE: int = 640
const STILL_SIZES: Array[int] = [640, 1000, 400]
## Cells of the local brightness grid. 1 means one threshold for the whole image.
const GRIDS: Array[int] = [5, 1, 10]
const MAX_FINDERS: int = 8


## A gray, already shrunk image and what counts as dark in it.
class Picture:
	var width: int
	var height: int
	var gray: PackedByteArray
	var limit: PackedByteArray

	func _init(source: Image, grid: int) -> void:
		width = source.get_width()
		height = source.get_height()
		gray = source.get_data()
		# Shrink and enlarge: a cheap local average, done in native code.
		var average: Image = source.duplicate()
		average.resize(256, 256, Image.INTERPOLATE_BILINEAR)
		while average.get_width() > maxi(grid, 1) * 2:
			average.shrink_x2()
		average.resize(grid, grid, Image.INTERPOLATE_BILINEAR)
		average.resize(width, height, Image.INTERPOLATE_BILINEAR)
		limit = average.get_data()

	func dark(x: int, y: int) -> bool:
		if x < 0 or y < 0 or x >= width or y >= height:
			return false
		var i: int = y * width + x
		return gray[i] < limit[i]


class Finder:
	var at: Vector2
	var module: float
	var count: int = 1


## Try hard: for a picture from the gallery.
static func read_still(source: Image) -> String:
	for size: int in STILL_SIZES:
		var image: Image = _prepare(source, size)
		for grid: int in GRIDS:
			var text: String = _read(Picture.new(image, grid))
			if text:
				return text
	return ""


## One quick try per camera frame. The attempt number rotates through the options,
## so a steady hand gets all of them within a second.
static func read_frame(source: Image, attempt: int) -> String:
	var image: Image = source
	if attempt % 2 == 1: # Closer look at the middle, for a code that is far away.
		var side: int = mini(source.get_width(), source.get_height()) * 2 / 3
		image = source.get_region(Rect2i((source.get_size() - Vector2i(side, side)) / 2, Vector2i(side, side)))
	return _read(Picture.new(_prepare(image, LIVE_SIZE), GRIDS[(attempt / 2) % 2]))


static func _prepare(source: Image, longest: int) -> Image:
	var image: Image = source.duplicate()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	var scale: float = float(longest) / maxi(image.get_width(), image.get_height())
	if scale < 1.0:
		# Halving first averages all pixels, so fine patterns do not turn into noise.
		while scale < 0.5:
			image.shrink_x2()
			scale *= 2.0
		image.resize(maxi(int(image.get_width() * scale), 1), maxi(int(image.get_height() * scale), 1),
				Image.INTERPOLATE_BILINEAR)
	if image.detect_alpha() != Image.ALPHA_NONE: # Transparent means paper, not ink.
		image.convert(Image.FORMAT_RGBA8)
		var paper: Image = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
		paper.fill(Color.WHITE)
		paper.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
		image = paper
	if image.get_format() == Image.FORMAT_R8:
		# Camera brightness. L8 has the same bytes; converting would darken it.
		return Image.create_from_data(image.get_width(), image.get_height(), false,
				Image.FORMAT_L8, image.get_data())
	image.convert(Image.FORMAT_L8)
	return image


static func _read(picture: Picture) -> String:
	var finders: Array[Finder] = _find_finders(picture)
	for corners: Array in _corner_candidates(finders):
		var text: String = _read_code(picture, corners)
		if text:
			return text
	return ""


# --- Step 1: the three corner squares --------------------------------------------

static func _find_finders(picture: Picture) -> Array[Finder]:
	var found: Array[Finder] = []
	var gray: PackedByteArray = picture.gray
	var limit: PackedByteArray = picture.limit
	for y: int in range(1, picture.height, 2):
		# Lengths of the last five runs; a corner square reads 1:1:3:1:1.
		var a: int = 0
		var b: int = 0
		var c: int = 0
		var d: int = 0
		var run: int = 0
		var was_dark: bool = false
		var row: int = y * picture.width
		for x: int in picture.width + 1:
			var is_dark: bool = x < picture.width and gray[row + x] < limit[row + x]
			if is_dark == was_dark:
				run += 1
				continue
			if was_dark and _is_finder(a, b, c, d, run):
				_check_finder(picture, found, x - run - d - c / 2.0, y, a + b + c + d + run)
			a = b
			b = c
			c = d
			d = run
			run = 1
			was_dark = is_dark
	found.sort_custom(func(p: Finder, q: Finder) -> bool: return p.count > q.count)
	return found.slice(0, MAX_FINDERS)


static func _is_finder(a: int, b: int, c: int, d: int, e: int) -> bool:
	var total: int = a + b + c + d + e
	if a == 0 or total < 7:
		return false
	var module: float = total / 7.0
	var slack: float = module * 0.6 + 0.5
	return absf(a - module) < slack and absf(b - module) < slack and absf(d - module) < slack \
			and absf(e - module) < slack and absf(c - module * 3.0) < slack * 2.0


static func _check_finder(picture: Picture, found: Array[Finder], x: float, y: float, width: int) -> void:
	var down: Vector2 = _measure(picture, Vector2(x, y), Vector2i.DOWN, width)
	if down.y == 0.0:
		return
	var across: Vector2 = _measure(picture, Vector2(x, down.x), Vector2i.RIGHT, width)
	if across.y == 0.0:
		return
	var at: Vector2 = Vector2(across.x, down.x)
	var module: float = (across.y + down.y) / 14.0
	for other: Finder in found:
		if other.at.distance_to(at) < other.module * 2.5:
			other.at = (other.at * other.count + at) / (other.count + 1)
			other.module = (other.module * other.count + module) / (other.count + 1)
			other.count += 1
			return
	var finder: Finder = Finder.new()
	finder.at = at
	finder.module = module
	found.append(finder)


## Checks 1:1:3:1:1 along one direction. Returns (center, total length), or zero length.
static func _measure(picture: Picture, from: Vector2, step: Vector2i, expected: int) -> Vector2:
	var start: Vector2i = Vector2i(from)
	if not picture.dark(start.x, start.y):
		return Vector2.ZERO
	var runs: Array[PackedInt32Array] = []
	for side: int in [-1, 1]:
		var lengths: PackedInt32Array = [0, 0, 0]
		var at: Vector2i = start + step * side
		for part: int in 3:
			while picture.dark(at.x, at.y) == (part != 1) and lengths[part] <= expected:
				if not Rect2i(0, 0, picture.width, picture.height).has_point(at):
					break
				lengths[part] += 1
				at += step * side
		runs.append(lengths)
	var before: PackedInt32Array = runs[0]
	var after: PackedInt32Array = runs[1]
	var middle: int = before[0] + after[0] + 1
	if not _is_finder(before[2], before[1], middle, after[1], after[2]):
		return Vector2.ZERO
	var origin: float = start.x if step.x else start.y
	var total: int = middle + before[1] + before[2] + after[1] + after[2]
	return Vector2(origin + 0.5 + (after[0] - before[0]) / 2.0, total)


## Triples that could be one code, best first: [top left, top right, bottom left, module].
static func _corner_candidates(finders: Array[Finder]) -> Array[Array]:
	var found: Array[Array] = []
	for i: int in finders.size():
		for j: int in finders.size():
			for k: int in range(j + 1, finders.size()):
				if i == j or i == k:
					continue
				var one: Vector2 = finders[j].at - finders[i].at
				var two: Vector2 = finders[k].at - finders[i].at
				var module: float = (finders[i].module + finders[j].module + finders[k].module) / 3.0
				var shape: float = absf(one.normalized().dot(two.normalized())) \
						+ absf(log(one.length() / two.length()))
				shape += absf(log(finders[j].module / finders[k].module)) \
						+ absf(log(finders[i].module / module))
				if shape > 1.1 or minf(one.length(), two.length()) < module * 10.0:
					continue
				# Clockwise from the top right to the bottom left, so the code is not mirrored.
				var turned: bool = one.cross(two) < 0.0
				found.append([shape, finders[i].at, finders[k].at if turned else finders[j].at,
						finders[j].at if turned else finders[k].at, module])
	found.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	return found.slice(0, 6).map(func(c: Array) -> Array: return c.slice(1)) as Array[Array]


# --- Step 2: read the modules ------------------------------------------------------

static func _read_code(picture: Picture, corners: Array) -> String:
	var top_left: Vector2 = corners[0]
	var right: Vector2 = corners[1] - top_left
	var down: Vector2 = corners[2] - top_left
	var estimate: float = (_modules_along(right, corners[3]) + _modules_along(down, corners[3])) / 2.0
	var likely: int = clampi(roundi((estimate + 7.0 - 17.0) / 4.0), 1, QrLayout.MAX_VERSION)
	for version: int in [likely, likely + 1, likely - 1]:
		if version < 1 or version > QrLayout.MAX_VERSION:
			continue
		var size: int = QrLayout.size_of(version)
		var fourth: Vector2 = top_left + right + down
		var fourth_module: float = size - 3.5
		if version > 1:
			var inward: float = (size - 10.0) / (size - 7.0)
			var guess: Vector2 = top_left + (right + down) * inward
			var match_at: Vector3 = _find_alignment(picture, guess, right / (size - 7.0), down / (size - 7.0))
			if match_at.z >= 20.0: # out of 25 modules
				fourth = Vector2(match_at.x, match_at.y)
				fourth_module = size - 6.5
		var to_image: Projection = _perspective(
				[Vector2(3.5, 3.5), Vector2(size - 3.5, 3.5), Vector2(3.5, size - 3.5),
				Vector2(fourth_module, fourth_module)], [top_left, corners[1], corners[2], fourth])
		var text: String = _read_modules(_sample(picture, to_image, size), version)
		if text:
			return text
	return ""


## Runs are measured along the image rows, where a turned code looks wider than it is.
static func _modules_along(edge: Vector2, module: float) -> float:
	var direction: Vector2 = edge.normalized()
	return edge.length() / (module * maxf(absf(direction.x), absf(direction.y)))


## Best place for the small square near the fourth corner: (x, y, matching modules).
static func _find_alignment(picture: Picture, guess: Vector2, right: Vector2, down: Vector2) -> Vector3:
	var best: Vector3 = Vector3(guess.x, guess.y, 0.0)
	var best_distance: float = INF
	for u: int in range(-16, 17):
		for v: int in range(-16, 17):
			var at: Vector2 = guess + (right * u + down * v) * 0.25
			if not picture.dark(int(at.x), int(at.y)):
				continue
			var score: int = 0
			for dy: int in range(-2, 3):
				for dx: int in range(-2, 3):
					var point: Vector2 = at + right * dx + down * dy
					var ink: bool = maxi(absi(dx), absi(dy)) != 1
					score += int(picture.dark(int(point.x), int(point.y)) == ink)
			var distance: float = u * u + v * v
			if score > best.z or (score == int(best.z) and distance < best_distance):
				best = Vector3(at.x, at.y, score)
				best_distance = distance
	return _center_alignment(picture, best, right, down)


## The best matches form a patch; its middle is more exact than any single one.
static func _center_alignment(picture: Picture, best: Vector3, right: Vector2, down: Vector2) -> Vector3:
	var at: Vector2 = Vector2(best.x, best.y)
	for axis: Vector2 in [right, down, right]:
		var step: Vector2 = axis * 0.1
		var ahead: int = 0
		var behind: int = 0
		while ahead < 12 and picture.dark(int(at.x + step.x * (ahead + 1)), int(at.y + step.y * (ahead + 1))):
			ahead += 1
		while behind < 12 and picture.dark(int(at.x - step.x * (behind + 1)), int(at.y - step.y * (behind + 1))):
			behind += 1
		at += step * (ahead - behind) / 2.0
	return Vector3(at.x, at.y, best.z)


## The perspective that moves four code points to four image points.
## Solved as eight linear equations; stored in the first three columns.
static func _perspective(from: Array[Vector2], to: Array[Vector2]) -> Projection:
	var rows: Array[PackedFloat64Array] = []
	for i: int in 4:
		var p: Vector2 = from[i]
		var q: Vector2 = to[i]
		rows.append(PackedFloat64Array([p.x, p.y, 1, 0, 0, 0, -p.x * q.x, -p.y * q.x, q.x]))
		rows.append(PackedFloat64Array([0, 0, 0, p.x, p.y, 1, -p.x * q.y, -p.y * q.y, q.y]))
	for column: int in 8:
		var pivot: int = column
		for row: int in range(column + 1, 8):
			if absf(rows[row][column]) > absf(rows[pivot][column]):
				pivot = row
		var swap: PackedFloat64Array = rows[pivot]
		rows[pivot] = rows[column]
		rows[column] = swap
		if absf(swap[column]) < 1e-9:
			return Projection.IDENTITY
		for row: int in 8:
			if row != column:
				var factor: float = rows[row][column] / rows[column][column]
				for i: int in range(column, 9):
					rows[row][i] -= factor * rows[column][i]
	var h: PackedFloat64Array = []
	for i: int in 8:
		h.append(rows[i][8] / rows[i][i])
	return Projection(Vector4(h[0], h[3], h[6], 0), Vector4(h[1], h[4], h[7], 0),
			Vector4(h[2], h[5], 1, 0), Vector4(0, 0, 0, 1))


static func _sample(picture: Picture, to_image: Projection, size: int) -> PackedByteArray:
	var modules: PackedByteArray = []
	modules.resize(size * size)
	for y: int in size:
		for x: int in size:
			var votes: int = 0
			for offset: Vector2 in [Vector2.ZERO, Vector2(0.2, 0.0), Vector2(-0.2, 0.0),
					Vector2(0.0, 0.2), Vector2(0.0, -0.2)]:
				var point: Vector4 = to_image * Vector4(x + 0.5 + offset.x, y + 0.5 + offset.y, 1.0, 0.0)
				votes += int(picture.dark(int(point.x / point.z), int(point.y / point.z)))
			modules[y * size + x] = int(votes >= 3)
	return modules


# --- Step 3: modules to text ----------------------------------------------------------

static func _read_modules(modules: PackedByteArray, version: int) -> String:
	var size: int = QrLayout.size_of(version)
	var mask: int = _read_mask(modules, size)
	if mask < 0:
		return ""
	var stream: PackedByteArray = []
	var byte: int = 0
	var path: PackedInt32Array = QrLayout.data_path(version)
	for i: int in path.size() / 8 * 8:
		var cell: int = path[i]
		byte = (byte << 1) | (modules[cell] ^ QrLayout.mask_bit(mask, cell % size, cell / size))
		if i % 8 == 7:
			stream.append(byte)
			byte = 0
	var layout: Array = QrLayout.BLOCKS[version]
	var data: PackedByteArray = []
	for index: int in int(layout[2]):
		var block: PackedByteArray = []
		for i: int in int(layout[0]) + int(layout[1]):
			block.append(stream[i * int(layout[2]) + index])
		if not _repair(block, layout[1]):
			return ""
		data.append_array(block.slice(0, layout[0]))
	return _unpack(data)


## Compares with all eight valid formats and allows three wrong bits.
static func _read_mask(modules: PackedByteArray, size: int) -> int:
	var best: int = -1
	var best_errors: int = 4
	for mask: int in 8:
		var format: int = QrLayout.format_bits(mask)
		for copy: int in 2:
			var errors: int = 0
			for bit: int in 15:
				var cell: Vector2i = QrLayout.format_cells(bit, size)[copy]
				errors += int(modules[cell.y * size + cell.x] != (format >> bit) & 1)
			if errors < best_errors:
				best_errors = errors
				best = mask
	return best


## Reed-Solomon: fixes up to count / 2 wrong bytes in place. False when there are more.
static func _repair(block: PackedByteArray, count: int) -> bool:
	var syndromes: PackedInt32Array = _syndromes(block, count)
	if syndromes.count(0) == count:
		return true
	# Berlekamp-Massey: the shortest polynomial whose roots are the wrong positions.
	var locator: PackedInt32Array = [1]
	var previous: PackedInt32Array = [1]
	var errors: int = 0
	var gap: int = 1
	var last: int = 1
	for n: int in count:
		var delta: int = syndromes[n]
		for i: int in range(1, mini(errors, locator.size() - 1) + 1):
			delta ^= QrLayout.multiply(locator[i], syndromes[n - i])
		if delta == 0:
			gap += 1
			continue
		var factor: int = QrLayout.exp_of(QrLayout.log_of(delta) - QrLayout.log_of(last))
		var next: PackedInt32Array = locator.duplicate()
		if next.size() < previous.size() + gap:
			next.resize(previous.size() + gap)
		for i: int in previous.size():
			next[i + gap] ^= QrLayout.multiply(factor, previous[i])
		if errors * 2 <= n:
			errors = n + 1 - errors
			previous = locator
			last = delta
			gap = 1
		else:
			gap += 1
		locator = next
	if errors * 2 > count:
		return false
	return _fix_bytes(block, syndromes, locator, errors) and _syndromes(block, count).count(0) == count


static func _syndromes(block: PackedByteArray, count: int) -> PackedInt32Array:
	var result: PackedInt32Array = []
	for power: int in count:
		var value: int = 0
		for byte: int in block:
			value = QrLayout.multiply(value, QrLayout.exp_of(power)) ^ byte
		result.append(value)
	return result


## Forney's formula gives the size of the error at every root of the locator.
static func _fix_bytes(block: PackedByteArray, syndromes: PackedInt32Array, locator: PackedInt32Array,
		errors: int) -> bool:
	var evaluator: PackedInt32Array = []
	for i: int in syndromes.size():
		var value: int = 0
		for j: int in mini(i, locator.size() - 1) + 1:
			value ^= QrLayout.multiply(locator[j], syndromes[i - j])
		evaluator.append(value)
	var fixed: int = 0
	for position: int in block.size():
		var power: int = block.size() - 1 - position
		if _evaluate(locator, -power) != 0:
			continue
		var slope: int = 0
		for i: int in range(1, locator.size(), 2):
			slope ^= QrLayout.multiply(locator[i], QrLayout.exp_of(-power * (i - 1)))
		if slope == 0:
			return false
		var top: int = QrLayout.multiply(_evaluate(evaluator, -power), QrLayout.exp_of(power))
		if top:
			block[position] ^= QrLayout.exp_of(QrLayout.log_of(top) - QrLayout.log_of(slope))
		fixed += 1
	return fixed == errors


static func _evaluate(polynomial: PackedInt32Array, power: int) -> int:
	var value: int = 0
	for i: int in polynomial.size():
		value ^= QrLayout.multiply(polynomial[i], QrLayout.exp_of(power * i))
	return value


static func _unpack(data: PackedByteArray) -> String:
	var length: int = ((data[0] & 15) << 4) | (data[1] >> 4)
	if data[0] >> 4 != 4 or length + 2 > data.size():
		return ""
	var bytes: PackedByteArray = []
	for i: int in length:
		bytes.append(((data[i + 1] & 15) << 4) | (data[i + 2] >> 4))
	return bytes.get_string_from_utf8()
