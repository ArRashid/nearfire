class_name TerrainShape
extends Resource
## Hills as a file, so that they are the same to the millimetre on every device. Made by
## tools/build_valley.gd. Points are one metre apart and centred on the origin.

## Metres along one side; there is one point more.
@export var side: int = 256
@export var heights: PackedFloat32Array = []
## What lies on the ground: red bare earth, green rock, blue gravel, alpha light. The rest
## is grass.
@export var ground: Image
## Seen from above, for the small map.
@export var picture: Image
## Trees, bushes and stones by kind: x, z, turn in degrees, size.
## Where trees stand close: one point every four metres, 1 in a wood.
@export var woods: PackedByteArray = []
@export var plants: Dictionary[StringName, PackedVector4Array] = {}


func point(x: int, z: int) -> float:
	return heights[clampi(z, 0, side) * (side + 1) + clampi(x, 0, side)]


## Exactly on the triangles that are drawn and that things collide with.
func height_at(x: float, z: float) -> float:
	var far: float = side - 0.001
	var fx: float = clampf(x + side / 2.0, 0.0, far)
	var fz: float = clampf(z + side / 2.0, 0.0, far)
	var ix: int = int(fx)
	var iz: int = int(fz)
	fx -= ix
	fz -= iz
	var at: int = iz * (side + 1) + ix
	var right: float = heights[at + 1]
	var below: float = heights[at + side + 1]
	if fx + fz <= 1.0:
		var here: float = heights[at]
		return here + (right - here) * fx + (below - here) * fz
	var across: float = heights[at + side + 2]
	return across + (below - across) * (1.0 - fx) + (right - across) * (1.0 - fz)


## Metres up per metre along the ground, between the neighbours of a point.
func steepness(x: int, z: int) -> float:
	return Vector2(point(x + 1, z) - point(x - 1, z), point(x, z + 1) - point(x, z - 1)).length() / 2.0


## Of the two triangles between a point and the next one on both axes.
func steepest(x: int, z: int) -> float:
	var first: Vector2 = Vector2(point(x + 1, z), point(x, z + 1)) - Vector2.ONE * point(x, z)
	var second: Vector2 = Vector2.ONE * point(x + 1, z + 1) - Vector2(point(x, z + 1), point(x + 1, z))
	return maxf(first.length(), second.length())


func wood_at(x: float, z: float) -> bool:
	var row: int = side / 4
	return woods[clampi(int((z + side / 2.0) / 4.0), 0, row - 1) * row + clampi(int((x + side / 2.0) / 4.0), 0, row - 1)] == 1


func ground_color(x: float, z: float) -> Color:
	var per_metre: float = ground.get_width() / float(side)
	return ground.get_pixel(clampi(int((x + side / 2.0) * per_metre), 0, ground.get_width() - 1),
			clampi(int((z + side / 2.0) * per_metre), 0, ground.get_height() - 1))
