class_name PlayerLook
extends RefCounted
## What a player chose to look like: four numbers into the lists below, so that it is easy
## to save, to send and to check. Never change the order; add at the end.

const BODIES: Array[String] = ["male_01", "female_01", "male_03", "male_05", "male_04", "female_02",
		"male_02", "male_06"]
const BODY_TITLES: Array[String] = ["Mason", "Elena", "Tariq", "Jonas", "Diego", "Naomi", "Viktor", "Samuel"]
## title, cloth, and the two colours of the spots on it.
const UNIFORMS: Array[Array] = [
	["Olive", Color(0.56, 0.62, 0.44)],
	["Field grey", Color(0.62, 0.63, 0.55)],
	["Khaki", Color(1.0, 0.86, 0.64)],
	["Coyote", Color(0.70, 0.56, 0.42)],
	["Slate", Color(0.55, 0.56, 0.58)],
	["Navy", Color(0.46, 0.53, 0.68)],
	["Black", Color(0.27, 0.27, 0.29)],
	["Woodland", Color(0.56, 0.60, 0.40), Color(0.27, 0.33, 0.20), Color(0.40, 0.31, 0.22)],
	["Desert", Color(1.0, 0.87, 0.66), Color(0.76, 0.58, 0.40), Color(0.56, 0.44, 0.31)],
	["Urban", Color(0.82, 0.83, 0.84), Color(0.47, 0.49, 0.52), Color(0.24, 0.25, 0.27)],
]
## title, colour of the paint; the first one leaves the weapon as it is.
const FINISHES: Array[Array] = [
	["Factory", Color.WHITE],
	["Sand", Color(0.62, 0.50, 0.34)],
	["Olive drab", Color(0.30, 0.33, 0.20)],
	["Snow", Color(0.82, 0.83, 0.84)],
	["Bronze", Color(0.46, 0.31, 0.18)],
]
## The colour of the name and of the mark on the map.
const COLORS: Array[Color] = [
	Color("3b9eff"), Color("ff5a4f"), Color("3ddc84"), Color("ffc53d"),
	Color("a58cd6"), Color("ff8a3d"), Color("36d6d0"), Color("d9a3b5"),
]
const COLOR_TITLES: Array[String] = ["Blue", "Red", "Green", "Yellow", "Violet", "Orange", "Teal", "Pink"]
const SIZE: int = 4
## Armband: radius and height in metres, and how far down the upper arm it sits.
const BAND_SIZE: Vector2 = Vector2(0.078, 0.085)
const BAND_AT: float = 0.55

static var _bands: Dictionary[int, CylinderMesh] = {}

var body: int = 0
var uniform: int = 0
var finish: int = 0
var color: int = 0
## Set by the match in modes with teams, and never sent: the uniform shows it.
var team: int = -1


## Bots get one look per place in the match.
static func for_slot(slot: int) -> PlayerLook:
	return from_row(PackedInt32Array([slot, [7, 1, 4, 9, 3, 0, 8, 6][slot % 8], [0, 0, 2, 0, 1, 0, 4, 0][slot % 8],
			slot]))


## Looks come from other devices, so every number is brought into its list.
static func from_row(row: PackedInt32Array) -> PlayerLook:
	var look: PlayerLook = PlayerLook.new()
	if row.size() == SIZE:
		look.body = clampi(row[0], 0, BODIES.size() - 1)
		look.uniform = clampi(row[1], 0, UNIFORMS.size() - 1)
		look.finish = clampi(row[2], 0, FINISHES.size() - 1)
		look.color = clampi(row[3], 0, COLORS.size() - 1)
	return look


func to_row() -> PackedInt32Array:
	return PackedInt32Array([body, uniform, finish, color])


func tag_color() -> Color:
	return COLORS[color]


func is_female() -> bool:
	return BODIES[body].begins_with("female")


## Path of the model without its ending.
func file() -> String:
	return "res://assets/soldiers/" + BODIES[body]


## A soldier in this uniform. Part is "Body", or "Arms" for first person.
func make_body(part: String) -> Node3D:
	var node: Node3D = (load(file() + ".glb") as PackedScene).instantiate()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.name != part:
			mesh.free()
			continue
		mesh.material_override = WorldStyle.cloth(self)
	if team >= 0 and part == "Body":
		_add_armbands(node.find_child("Skeleton3D", true, false))
	return node


## A band in the colour of the team around each upper arm.
func _add_armbands(skeleton: Skeleton3D) -> void:
	if not _bands.has(team):
		var band: CylinderMesh = CylinderMesh.new()
		band.top_radius = BAND_SIZE.x
		band.bottom_radius = BAND_SIZE.x * 0.94
		band.height = BAND_SIZE.y
		band.radial_segments = 14
		band.rings = 1
		var paint: StandardMaterial3D = StandardMaterial3D.new()
		paint.albedo_color = WorldStyle.TEAM_CLOTH[team]
		paint.roughness = 0.9
		band.material = paint
		_bands[team] = band
	for side: String in ["L", "R"]:
		var arm: BoneAttachment3D = BoneAttachment3D.new()
		arm.bone_name = side + "_UpperArm"
		skeleton.add_child(arm)
		var along: Vector3 = skeleton.get_bone_rest(skeleton.find_bone(side + "_Forearm")).origin
		var mesh: MeshInstance3D = MeshInstance3D.new()
		mesh.mesh = _bands[team]
		mesh.position = along * BAND_AT
		mesh.quaternion = Quaternion(Vector3.UP, along.normalized())
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.add_child(mesh)


## Paints a weapon, but not the scope on it.
func paint_weapon(model: Node3D) -> void:
	if finish == 0:
		return
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.get_meta(&"is_scope", false):
			continue
		for i: int in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, WorldStyle.painted(
					mesh.mesh.surface_get_material(i), finish))
