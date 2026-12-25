class_name Item
## Everything that can lie on the ground. Numbers below 10 are Weapon.Id.

enum { AMMO = 10, MEDKIT, SCOPE_2X = 20, SCOPE_4X, COMPENSATOR, GRIP, LONG_MAGAZINE }
## Places for attachments on a weapon.
enum Part { SCOPE, MUZZLE, GRIP, MAGAZINE }

const TITLES: Dictionary[int, String] = {
	-1: "Health", AMMO: "Ammo", MEDKIT: "Medkit", SCOPE_2X: "2x scope", SCOPE_4X: "4x scope",
	COMPENSATOR: "Muzzle brake", GRIP: "Grip", LONG_MAGAZINE: "Long magazine",
}
const HINTS: Dictionary[int, String] = {
	SCOPE_2X: "Scope zooms 2.5x", SCOPE_4X: "Scope zooms 4x, on the sniper 8x", COMPENSATOR: "35% less recoil",
	GRIP: "25% less spread", LONG_MAGAZINE: "50% more rounds",
}
const PART_NAMES: Array[String] = ["Scope", "Muzzle", "Grip", "Magazine"]
const MODELS: Dictionary[int, String] = {
	-1: "world/medical_box.glb", MEDKIT: "world/medical_box.glb", AMMO: "world/ammo_box.glb",
	SCOPE_2X: "arms/scope.glb", SCOPE_4X: "arms/scope.glb", COMPENSATOR: "guns/muzzle.obj",
	GRIP: "guns/grip.obj",
}
const HEALTH_COLOR: Color = Color("3ddc84")


static func is_gun(item: int) -> bool:
	return item >= Weapon.Id.RIFLE and item <= Weapon.Id.MARKSMAN


## The Part this item goes on, or -1 when it is not an attachment.
static func part(item: int) -> int:
	match item:
		SCOPE_2X, SCOPE_4X:
			return Part.SCOPE
		COMPENSATOR:
			return Part.MUZZLE
		GRIP:
			return Part.GRIP
		LONG_MAGAZINE:
			return Part.MAGAZINE
	return -1


static func title(item: int) -> String:
	return TITLES[item] if TITLES.has(item) else Weapon.of(item).title


static func color(item: int) -> Color:
	if item == MEDKIT or item == ArenaMap.HEALTH_PAD:
		return HEALTH_COLOR
	return Color("ffc53d") if item == AMMO or part(item) >= 0 else Color("36a9ff")


## Stands on the ground, lying on its side when it is a gun.
static func make_model(item: int) -> Node3D:
	var root: Node3D = Node3D.new()
	var model: Node3D
	if item == LONG_MAGAZINE:
		model = Weapon.of(Weapon.Id.RIFLE).make_model()
		model.find_child("Gun", true, false).free()
	elif MODELS.has(item):
		var file: Resource = load("res://assets/" + MODELS[item])
		model = Weapon.small_part(file) if file is Mesh else (file as PackedScene).instantiate()
	else:
		model = Weapon.of(item).make_model()
	root.add_child(model)
	# A little larger than life, or nobody finds them on a small screen.
	model.scale = Vector3.ONE * (1.2 if item < AMMO and item >= 0 else 1.6)
	if not MODELS.has(item) or part(item) >= 0:
		model.rotation.z = PI / 2.0
	var bounds: AABB = bounds_of(root)
	model.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	return root


static func bounds_of(root: Node3D) -> AABB:
	var bounds: AABB = AABB()
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var place: Transform3D = mesh.transform
		var parent: Node = mesh.get_parent()
		while parent != root:
			place = (parent as Node3D).transform * place
			parent = parent.get_parent()
		var box: AABB = place * mesh.get_aabb()
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	return bounds


## A faint ring on the ground, so that things can be found in the grass.
static func ring(tint: Color, radius: float) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var mesh: TorusMesh = TorusMesh.new()
	mesh.outer_radius = radius
	mesh.inner_radius = radius - 0.035
	mesh.rings = 28
	mesh.ring_segments = 4
	node.mesh = mesh
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(tint, 0.35)
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale.y = 0.3
	node.position.y = 0.03
	return node
