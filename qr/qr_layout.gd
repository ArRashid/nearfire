class_name QrLayout
extends RefCounted
## Facts about QR codes that the encoder and decoder share (ISO/IEC 18004).
## Versions 1 to 6 with error correction level M: enough for a join link.

const MAX_VERSION: int = 6
## version -> [data bytes per block, error bytes per block, blocks]
const BLOCKS: Array[Array] = [[], [16, 10, 1], [28, 16, 1], [44, 26, 1], [32, 18, 2], [43, 24, 2], [27, 16, 4]]
const FORMAT_MASK: int = 0x5412
const FORMAT_POLY: int = 0x537

static var _exp: PackedInt32Array = []
static var _log: PackedInt32Array = []


static func size_of(version: int) -> int:
	return version * 4 + 17


static func data_bytes(version: int) -> int:
	return BLOCKS[version][0] * BLOCKS[version][2]


## 1 where a module is part of the fixed pattern or format area, 0 where data goes.
static func reserved(version: int) -> PackedByteArray:
	var size: int = size_of(version)
	var map: PackedByteArray = []
	map.resize(size * size)
	for y: int in size:
		for x: int in size:
			var corner: bool = (x < 9 and y < 9) or (x >= size - 8 and y < 9) or (x < 9 and y >= size - 8)
			var align: bool = version > 1 and absi(x - (size - 7)) <= 2 and absi(y - (size - 7)) <= 2
			map[y * size + x] = int(corner or align or x == 6 or y == 6)
	return map


## Data modules in reading order: two columns at a time, from the bottom right.
static func data_path(version: int) -> PackedInt32Array:
	var size: int = size_of(version)
	var fixed: PackedByteArray = reserved(version)
	var path: PackedInt32Array = []
	var right: int = size - 1
	var up: bool = true
	while right > 0:
		if right == 6:
			right -= 1 # The timing column is skipped.
		for step: int in size:
			var y: int = size - 1 - step if up else step
			for x: int in [right, right - 1]:
				if fixed[y * size + x] == 0:
					path.append(y * size + x)
		up = not up
		right -= 2
	return path


static func mask_bit(mask: int, x: int, y: int) -> int:
	match mask:
		0: return int((x + y) % 2 == 0)
		1: return int(y % 2 == 0)
		2: return int(x % 3 == 0)
		3: return int((x + y) % 3 == 0)
		4: return int((y / 2 + x / 3) % 2 == 0)
		5: return int((x * y) % 2 + (x * y) % 3 == 0)
		6: return int(((x * y) % 2 + (x * y) % 3) % 2 == 0)
	return int(((x + y) % 2 + (x * y) % 3) % 2 == 0)


## 15 bits: level M (00), the mask, and their error correction.
static func format_bits(mask: int) -> int:
	var rest: int = mask << 10
	for bit: int in range(14, 9, -1):
		if rest & (1 << bit):
			rest ^= FORMAT_POLY << (bit - 10)
	return ((mask << 10) | rest) ^ FORMAT_MASK


## Where format bit i is stored, in both copies: [first, second] as Vector2i(x, y).
static func format_cells(bit: int, size: int) -> Array[Vector2i]:
	var first: Vector2i
	if bit < 6:
		first = Vector2i(8, bit)
	elif bit < 8:
		first = Vector2i(8, bit + 1)
	elif bit == 8:
		first = Vector2i(7, 8)
	else:
		first = Vector2i(14 - bit, 8)
	var second: Vector2i = Vector2i(size - 1 - bit, 8) if bit < 8 else Vector2i(8, size - 15 + bit)
	return [first, second]


# --- Arithmetic in GF(256), used by Reed-Solomon error correction --------------

static func exp_of(power: int) -> int:
	_build_tables()
	return _exp[posmod(power, 255)]


static func log_of(value: int) -> int:
	_build_tables()
	return _log[value]


static func multiply(a: int, b: int) -> int:
	return 0 if a == 0 or b == 0 else exp_of(log_of(a) + log_of(b))


static func _build_tables() -> void:
	if not _exp.is_empty():
		return
	var exps: PackedInt32Array = []
	var logs: PackedInt32Array = []
	exps.resize(255)
	logs.resize(256)
	var value: int = 1
	for i: int in 255:
		exps[i] = value
		logs[value] = i
		value <<= 1
		if value > 255:
			value ^= 0x11D
	_log = logs
	_exp = exps
