class_name QrEncoder
extends RefCounted
## Turns text into a QR code image. Byte mode, error correction level M.

const QUIET_ZONE: int = 4


## Returns null when the text is too long.
static func image(text: String, pixels_per_module: int = 12) -> Image:
	var modules: PackedByteArray = encode(text)
	if modules.is_empty():
		return null
	var size: int = roundi(sqrt(modules.size()))
	var small: Image = Image.create_empty(size + QUIET_ZONE * 2, size + QUIET_ZONE * 2, false, Image.FORMAT_L8)
	small.fill(Color.WHITE)
	for y: int in size:
		for x: int in size:
			if modules[y * size + x]:
				small.set_pixel(x + QUIET_ZONE, y + QUIET_ZONE, Color.BLACK)
	var width: int = small.get_width() * pixels_per_module
	small.resize(width, width, Image.INTERPOLATE_NEAREST)
	return small


## One byte per module, 1 is dark. Empty when the text does not fit.
static func encode(text: String) -> PackedByteArray:
	var bytes: PackedByteArray = text.to_utf8_buffer()
	var version: int = 1
	while version <= QrLayout.MAX_VERSION and bytes.size() + 2 > QrLayout.data_bytes(version):
		version += 1
	if version > QrLayout.MAX_VERSION:
		return PackedByteArray()
	var stream: PackedByteArray = _add_error_correction(_pack(bytes, version), version)
	var best: PackedByteArray = []
	var best_penalty: int = 0
	for mask: int in 8:
		var modules: PackedByteArray = _draw(stream, version, mask)
		var penalty: int = _penalty(modules, QrLayout.size_of(version))
		if best.is_empty() or penalty < best_penalty:
			best = modules
			best_penalty = penalty
	return best


## 4-bit mode, 8-bit length, the bytes, a 4-bit end mark, then padding.
static func _pack(bytes: PackedByteArray, version: int) -> PackedByteArray:
	var data: PackedByteArray = [0x40 | (bytes.size() >> 4)]
	var carry: int = bytes.size() & 15
	for byte: int in bytes:
		data.append((carry << 4) | (byte >> 4))
		carry = byte & 15
	data.append(carry << 4)
	var pad: int = 0xEC
	while data.size() < QrLayout.data_bytes(version):
		data.append(pad)
		pad ^= 0xEC ^ 0x11
	return data


static func _add_error_correction(data: PackedByteArray, version: int) -> PackedByteArray:
	var layout: Array = QrLayout.BLOCKS[version]
	var blocks: Array[PackedByteArray] = []
	for i: int in int(layout[2]):
		var block: PackedByteArray = data.slice(i * layout[0], (i + 1) * layout[0])
		blocks.append(block + _remainder(block, layout[1]))
	var stream: PackedByteArray = []
	for i: int in int(layout[0]) + int(layout[1]):
		for block: PackedByteArray in blocks:
			stream.append(block[i])
	return stream


static func _remainder(block: PackedByteArray, count: int) -> PackedByteArray:
	var generator: PackedByteArray = [1]
	for i: int in count:
		var next: PackedByteArray = generator + PackedByteArray([0])
		for j: int in generator.size():
			next[j + 1] ^= QrLayout.multiply(generator[j], QrLayout.exp_of(i))
		generator = next
	var rest: PackedByteArray = block.duplicate()
	rest.resize(block.size() + count)
	for i: int in block.size():
		var factor: int = rest[i]
		if factor:
			for j: int in generator.size():
				rest[i + j] ^= QrLayout.multiply(generator[j], factor)
	return rest.slice(block.size())


static func _draw(stream: PackedByteArray, version: int, mask: int) -> PackedByteArray:
	var size: int = QrLayout.size_of(version)
	var modules: PackedByteArray = []
	modules.resize(size * size)
	for i: int in size:
		modules[6 * size + i] = int(i % 2 == 0)
		modules[i * size + 6] = int(i % 2 == 0)
	for corner: Vector2i in [Vector2i(3, 3), Vector2i(size - 4, 3), Vector2i(3, size - 4)]:
		_draw_rings(modules, size, corner, 4, [1, 1, 0, 1, 0])
	if version > 1:
		_draw_rings(modules, size, Vector2i(size - 7, size - 7), 2, [1, 0, 1])
	modules[(size - 8) * size + 8] = 1
	var format: int = QrLayout.format_bits(mask)
	for bit: int in 15:
		for cell: Vector2i in QrLayout.format_cells(bit, size):
			modules[cell.y * size + cell.x] = (format >> bit) & 1
	var path: PackedInt32Array = QrLayout.data_path(version)
	for i: int in path.size():
		var value: int = 0
		if i >> 3 < stream.size():
			value = (stream[i >> 3] >> (7 - (i & 7))) & 1
		modules[path[i]] = value ^ QrLayout.mask_bit(mask, path[i] % size, path[i] / size)
	return modules


static func _draw_rings(modules: PackedByteArray, size: int, center: Vector2i, radius: int,
		rings: Array[int]) -> void:
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var at: Vector2i = center + Vector2i(dx, dy)
			if at.x >= 0 and at.y >= 0 and at.x < size and at.y < size:
				modules[at.y * size + at.x] = rings[maxi(absi(dx), absi(dy))]


## Any mask is valid; long runs and big blocks are only harder to scan.
static func _penalty(modules: PackedByteArray, size: int) -> int:
	var penalty: int = 0
	for a: int in size:
		for step: Vector2i in [Vector2i(1, size), Vector2i(size, 1)]:
			var run: int = 0
			var last: int = -1
			for b: int in size:
				var value: int = modules[b * step.x + a * step.y]
				run = run + 1 if value == last else 1
				last = value
				if run == 5:
					penalty += 3
				elif run > 5:
					penalty += 1
	for y: int in size - 1:
		for x: int in size - 1:
			var i: int = y * size + x
			if modules[i] + modules[i + 1] + modules[i + size] + modules[i + size + 1] in [0, 4]:
				penalty += 3
	return penalty
