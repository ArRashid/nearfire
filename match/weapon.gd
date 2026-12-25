class_name Weapon
extends RefCounted
## Weapon table. All balance values are here; docs/strategy-nearfire-game-plan.md explains them.

enum Id { RIFLE, PISTOL, SCATTER, MARKSMAN, GRENADE, RAM }

var title: String
var model: Resource
## Where shots leave the model.
var muzzle: Vector3
var damage: int
var pellets: int = 1
## Seconds between shots.
var interval: float
## Keeps firing while the trigger is held.
var automatic: bool = false
var magazine: int
var reload: float
var reach: float
## Metres up to which it does full damage, and at which bots like to open fire.
var near: float = 0.0
var bot_reach: float = 0.0
## Part of the damage left at full range.
var far_damage: float = 0.7
var head_damage: float = 2.0
## Degrees when standing still and firing from the hip.
var spread: float = 0.0
## Part of the spread left while aiming.
var aim_spread: float = 0.4
## Degrees added by every shot, until the player pauses.
var bloom: float = 0.0
## Radians the view climbs and wanders with every shot.
var kick: float = 0.0
var kick_side: float = 0.0
## Magnification of its own sights.
var scope: float = 1.5
## True when its own sight is a scope and not just iron sights.
var optic: bool = false

# How it is held, in metres from the right hand; -z is towards the muzzle.
## Where the left hand holds it.
var fore: Vector3 = Vector3(0.0, 0.03, -0.24)
## Where the left hand goes to reload.
var loading: Vector3 = Vector3(0.0, -0.06, -0.12)
## Handle the right hand pulls at the end of reloading; zero for none.
var bolt: Vector3 = Vector3.ZERO
## Height of the sights.
var sight: float = 0.1
## Middle of the rear sight and tip of the front sight. The eye looks along both, or a
## little above them where the weapon would hide what is aimed at.
var rear: Vector3 = Vector3(0.0, 0.1, 0.0)
var front: Vector3 = Vector3(0.0, 0.1, -0.5)
## Metres from the eye to the grip while looking over the sights.
var sight_away: float = 0.16
## The part of the rear sight that would cover the target when the eye is behind it.
var rear_leaf: AABB = AABB()
## Where a scope is mounted, and its size there. Size 0 has no place for one.
var rail: Vector3 = Vector3.ZERO
var rail_size: float = 0.0
var one_hand: bool = false
## Shots from close by, and one from far away.
var sounds: Array[AudioStream] = []
var far_sound: AudioStream
var reload_sound: AudioStream
## Working the action after a shot, or null.
var action_sound: AudioStream

const SCOPE_MODEL: PackedScene = preload("res://assets/arms/scope.glb")
## From the foot of the scope model to the middle of its lens.
const LENS_HEIGHT: float = 0.021
## Metres per unit of the small parts in assets/guns.
const PART_SIZE: float = 0.165

static var _all: Array[Weapon] = []

## Meshes with and without the rear sight, by each other.
var _folded: Dictionary[Mesh, Mesh] = {}


static func of(id: int) -> Weapon:
	if _all.is_empty():
		_all = [
			_make("Rifle", "arms/rifle.glb", "rifle", 4, {
				damage = 14, interval = 1.0 / 6.0, automatic = true, magazine = 30, reload = 1.6,
				reach = 120.0, near = 20.0, bot_reach = 34.0,
				far_damage = 0.6, spread = 0.8, aim_spread = 0.25, bloom = 0.15, kick = 0.008, kick_side = 0.004,
				muzzle = Vector3(0.0, 0.092, -0.61), sight = 0.152, fore = Vector3(0.0, 0.062, -0.25),
				rear = Vector3(-0.0006, 0.1526, -0.02), front = Vector3(-0.0006, 0.1576, -0.44),
				rear_leaf = AABB(Vector3(-0.0066, 0.1275, -0.08), Vector3(0.0125, 0.04, 0.13)),
				rail = Vector3(0.0, 0.132, -0.13), rail_size = 1.1,
				loading = Vector3(0.0, -0.04, -0.13)}),
			_make("Pistol", "arms/pistol.glb", "pistol", 3, {
				damage = 15, interval = 0.2, magazine = 12, reload = 1.1, reach = 60.0,
				near = 12.0, bot_reach = 21.0, far_damage = 0.5, sight_away = 0.5,
				rear = Vector3(0.0, 0.0935, 0.015), front = Vector3(0.0, 0.0955, -0.17),
				spread = 0.6, bloom = 0.3, kick = 0.014, kick_side = 0.005, one_hand = true,
				muzzle = Vector3(0.0, 0.06, -0.19), sight = 0.088, fore = Vector3(-0.022, -0.02, -0.02),
				rail = Vector3(0.0, 0.086, -0.07), rail_size = 0.7,
				loading = Vector3(0.0, -0.05, 0.0)}),
			_make("Shotgun", "arms/shotgun.glb", "shotgun", 2, {
				damage = 8, pellets = 8, interval = 0.9, magazine = 6, reload = 2.2, reach = 35.0,
				near = 6.0, bot_reach = 12.0, sight_away = 0.3, rear = Vector3(0.0, 0.101, -0.06), front = Vector3(0.0, 0.082, -0.85),
				far_damage = 0.2, head_damage = 1.3, spread = 3.5, aim_spread = 0.8,
				kick = 0.045, kick_side = 0.012, muzzle = Vector3(0.0, 0.065, -0.85), sight = 0.09,
				rail = Vector3(0.0, 0.084, -0.17), rail_size = 1.0,
				fore = Vector3(0.0, 0.0, -0.36), loading = Vector3(0.0, 0.0, -0.13),
				action_sound = load("res://assets/audio/pump.wav")}),
			_make("Sniper", "arms/sniper.glb", "sniper", 3, {
				damage = 60, interval = 1.25, magazine = 5, reload = 2.4, reach = 160.0,
				bot_reach = 68.0, far_damage = 1.0, spread = 2.5, aim_spread = 0.02, kick = 0.055, scope = 4.0, optic = true,
				muzzle = Vector3(0.0, 0.07, -0.93), sight = 0.107, fore = Vector3(0.0, 0.01, -0.32),
				loading = Vector3(0.0, -0.02, -0.14), bolt = Vector3(0.05, 0.06, -0.05),
				action_sound = load("res://assets/audio/bolt.wav")}),
			# Thrown, never held: damage at the centre, reach is the blast radius.
			_make("Grenade", "world/grenade.glb", "", 0, {damage = 110, reach = 5.5}),
			_make("Vehicle", "world/grenade.glb", "", 0, {}), # Only a name for the kill list.
		]
	return _all[id]


func damage_at(distance: float) -> float:
	return damage * lerpf(1.0, far_damage, clampf(inverse_lerp(near, reach, distance), 0.0, 1.0))


## Points to -Z with the grip at the origin, in metres.
func make_model(scope_item: int = WeaponState.EMPTY) -> Node3D:
	var node: Node3D = (model as PackedScene).instantiate()
	if scope_item != WeaponState.EMPTY and rail_size > 0.0:
		var mounted: Node3D = SCOPE_MODEL.instantiate()
		mounted.position = rail
		mounted.scale = Vector3.ONE * scope_size(scope_item)
		for part: Node in mounted.find_children("*", "MeshInstance3D", true, false):
			part.set_meta(&"is_scope", true)
		node.add_child(mounted)
	return node


## The 2x scope is the small one.
func scope_size(scope_item: int) -> float:
	return rail_size * (0.8 if scope_item == Item.SCOPE_2X else 1.0)


## Height of the middle of the lens, or of the sights without a scope.
func eye_line(scope_item: int) -> float:
	if scope_item == WeaponState.EMPTY or rail_size == 0.0:
		return sight
	return rail.y + LENS_HEIGHT * scope_size(scope_item)


## Radians the weapon turns so that both sights are at the same height.
func sight_tilt() -> float:
	return (rear.y - front.y) / (rear.z - front.z)


## Takes the rear sight off the model of make_model, or puts it back.
func fold_rear_sight(node: Node3D, folded: bool) -> void:
	if not rear_leaf.has_volume() or node.get_meta(&"folded", false) == folded:
		return
	node.set_meta(&"folded", folded)
	for part: MeshInstance3D in node.find_children("Gun", "MeshInstance3D", true, false):
		if not _folded.has(part.mesh):
			var cut: Mesh = _without(part.mesh, node.global_transform.affine_inverse() * part.global_transform, rear_leaf)
			_folded[part.mesh] = cut
			_folded[cut] = part.mesh
		part.mesh = _folded[part.mesh]


## A copy without the triangles that reach into the box.
static func _without(mesh: Mesh, place: Transform3D, box: AABB) -> ArrayMesh:
	var copy: ArrayMesh = ArrayMesh.new()
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var inside: PackedByteArray = []
		inside.resize(points.size())
		for i: int in points.size():
			inside[i] = int(box.has_point(place * points[i]))
		var kept: PackedInt32Array = []
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i: int in range(0, corners.size(), 3):
			if inside[corners[i]] + inside[corners[i + 1]] + inside[corners[i + 2]] == 0:
				kept.append(corners[i])
				kept.append(corners[i + 1])
				kept.append(corners[i + 2])
		arrays[Mesh.ARRAY_INDEX] = kept
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		copy.surface_set_material(surface, mesh.surface_get_material(surface))
	return copy


## One of the small parts, which are plain meshes that point to +X.
static func small_part(mesh: Mesh) -> Node3D:
	var root: Node3D = Node3D.new()
	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = mesh
	body.rotation.y = PI / 2.0
	body.scale = Vector3.ONE * PART_SIZE
	root.add_child(body)
	return root


static func _make(new_title: String, model_file: String, sound: String, takes: int,
		values: Dictionary) -> Weapon:
	var weapon: Weapon = Weapon.new()
	weapon.title = new_title
	weapon.model = load("res://assets/" + model_file)
	for take: int in takes:
		weapon.sounds.append(load("res://assets/audio/%s_%d.wav" % [sound, take + 1]))
	if takes > 0:
		weapon.far_sound = load("res://assets/audio/%s_far.wav" % sound)
		weapon.reload_sound = load("res://assets/audio/reload_%s.wav" % sound)
	for key: String in values:
		weapon.set(key, values[key])
	return weapon
