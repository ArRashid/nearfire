class_name Effects
extends Node3D
## Short-lived visuals and 3D sound. Nothing here changes the match.
## Everything is made once and reused; the oldest one is taken when all are busy.

const AUDIO: String = "res://assets/audio/%s.wav"
const EXPLOSION: AudioStream = preload("res://assets/audio/explosion.ogg")
const EXPLOSION_FAR: AudioStream = preload("res://assets/audio/explosion_far.ogg")
const SWAP: AudioStream = preload("res://assets/audio/swap.wav")
const PICKUP: AudioStream = preload("res://assets/audio/pickup.wav")
const DROP: AudioStream = preload("res://assets/audio/land.wav")
const DRY: AudioStream = preload("res://assets/audio/dry.wav")
const HEALING: AudioStream = preload("res://assets/audio/cloth.wav")
const JUMP: AudioStream = preload("res://assets/audio/cloth.wav")
const LAND: AudioStream = preload("res://assets/audio/land.wav")
const DOOR_OPEN: AudioStream = preload("res://assets/audio/door_open.wav")
const DOOR_CLOSE: AudioStream = preload("res://assets/audio/door_close.wav")
const PIN: AudioStream = preload("res://assets/audio/dry.wav")
const WHIZ: AudioStream = preload("res://assets/audio/whiz.wav")
const CASING: AudioStream = preload("res://assets/audio/casing.wav")
const HIT_METAL: AudioStream = preload("res://assets/audio/hit_metal.wav")
const HIT_WOOD: AudioStream = preload("res://assets/audio/hit_wood.wav")

static var SWISHES: Array[AudioStream] = load_set("swish", 2)
static var RICOCHETS: Array[AudioStream] = load_set("ricochet", 3)
static var FLESH: Array[AudioStream] = load_set("hit_flesh", 2)
static var DIRTS: Array[AudioStream] = load_set("hit_dirt", 2)
static var STONES: Array[AudioStream] = load_set("hit_stone", 2)
## Steps and voices, by name. Kept, because loading one takes longer than a frame may.
static var _sets: Dictionary[String, Array] = {}
const VARIANTS: Dictionary[String, int] = {
	"step_grass": 6, "step_wood": 6, "step_sand": 6, "step_metal": 6, "step_stone": 6,
	"hurt_male": 4, "hurt_female": 3, "death_male": 3, "death_female": 2,
}
const FLASH_TIME: float = 0.05
const SOUND_SPEED: float = 340.0
## Metres between which the recording from close by turns into the one from far away.
const FAR_FROM: float = 10.0
const FAR_ONLY: float = 32.0
const MAX_BEAMS: int = 20
const MAX_FLASHES: int = 6
const MAX_PUFFS: int = 8
const MAX_MARKS: int = 96
const MAX_CASES: int = 24
const MAX_SOUNDS: int = 28
## Limit of child nodes; the marks on walls are a single one.
const MAX_NODES: int = MAX_BEAMS + MAX_FLASHES + MAX_PUFFS + MAX_CASES + MAX_SOUNDS + 42 + 1

## m/s of the streak that is shown, and the shortest and longest time it may take.
const TRACER_SPEED: float = 420.0
const TRACER_TIMES: Vector2 = Vector2(0.07, 0.16)
const TRACER_LENGTH: float = 7.0
## Seconds the thin trail hangs in the air.
const TRAIL_TIME: float = 0.32
## Cells of assets/effects/marks.png.
enum Mark { STONE, STONE_B, METAL, WOOD, EARTH, DROPS, SPLAT, SPLAT_B }
## Width in metres of the whole picture; the hole in it is a fifth of that.
const MARK_SIZE: Dictionary[StringName, float] = {
	&"stone": 0.27, &"metal": 0.16, &"wood": 0.2, &"earth": 0.3,
}
const WOUND: Texture2D = preload("res://assets/effects/wound.png")
## Metres at which effects have their real size. Farther away they are shown larger, or a
## small screen would not show them at all.
const CLEAR_UP_TO: float = 9.0
## Bones between which a shot can hit, and the thickness there. By HitZone.
const LIMBS: Dictionary[int, Array] = {
	HitZone.HEAD: [["Head", "", 0.09]],
	HitZone.CHEST: [["Spine1", "Neck", 0.14]],
	HitZone.STOMACH: [["Pelvis", "Spine1", 0.13]],
	HitZone.ARMS: [["L_UpperArm", "L_Forearm", 0.05], ["L_Forearm", "L_Hand", 0.04],
			["R_UpperArm", "R_Forearm", 0.05], ["R_Forearm", "R_Hand", 0.04]],
	HitZone.LEGS: [["L_Thigh", "L_Calf", 0.08], ["L_Calf", "L_Foot", 0.055],
			["R_Thigh", "R_Calf", 0.08], ["R_Calf", "R_Foot", 0.055]],
}
## Width in metres of a wound. By HitZone.
const WOUND_SIZE: Array[float] = [0.14, 0.23, 0.23, 0.14, 0.17]
const MAX_WOUNDS: int = 5
## Seconds until somebody who is out lies on the ground.
const FALL_TIME: float = 1.2
## How far blood flies to a wall behind the body.
const BLOOD_REACH: float = 3.5


## What is known about the body of one fighter.
class Body:
	var bones: Dictionary[String, BoneAttachment3D] = {}
	var wounds: Array[Decal] = []
	var next: int = 0

var _beams: Array[MeshInstance3D] = []
var _flights: Array[Tween] = []
var _flashes: Array[MeshInstance3D] = []
var _puffs: Array[CPUParticles3D] = []
var _cases: Array[MeshInstance3D] = []
var _falls: Array[Tween] = []
var _sounds: Array[AudioStreamPlayer3D] = []
var _next: Dictionary[StringName, int] = {}
var _marks: MultiMesh
## What every mark is on, to take it away when that moves.
var _marked: PackedInt64Array = []
var _clouds: Dictionary[StringName, Array] = {}
## By instance id of the fighter.
var _bodies: Dictionary[int, Body] = {}


func _init() -> void:
	for name: String in VARIANTS:
		if not _sets.has(name):
			_sets[name] = load_set(name, VARIANTS[name])
	var marks: MultiMeshInstance3D = EffectParts.marks(MAX_MARKS)
	_marks = marks.multimesh
	_marked.resize(MAX_MARKS)
	add_child(marks)
	for kind: StringName in EffectParts.CLOUDS:
		var nodes: Array[CPUParticles3D] = []
		for i: int in EffectParts.CLOUDS[kind][0]:
			nodes.append(EffectParts.cloud(kind))
			add_child(nodes[i])
		_clouds[kind] = nodes
	for i: int in MAX_BEAMS:
		_beams.append(EffectParts.beam())
		add_child(_beams[i])
		_flights.append(null)


static func load_set(name: String, count: int) -> Array[AudioStream]:
	var streams: Array[AudioStream] = []
	for i: int in count:
		streams.append(load(AUDIO % ("%s_%d" % [name, i + 1])))
	return streams


## Everything a shot shows and sounds like. Close is for the player's own gun in first person.
func shot(from: Vector3, ends: PackedVector3Array, weapon_id: int, shooter: Fighter = null,
		close: bool = false) -> void:
	muzzle(from, ends[0], weapon_id, shooter, close)
	bullets(from, ends, weapon_id, shooter)


## The gun itself: shown at once, before the host has answered.
func muzzle(from: Vector3, towards: Vector3, weapon_id: int, shooter: Fighter = null,
		close: bool = false) -> void:
	var weapon: Weapon = Weapon.of(weapon_id)
	var ahead: Vector3 = from.direction_to(towards)
	if not close or _zoom() < 2.0: # Enlarged by a scope, it would hide what was hit.
		_flash(from + ahead * 0.06, 0.22 if close else 0.42)
		_cloud_at(&"smoke", from + ahead * 0.1, ahead, WorldStyle.SMOKE, 0.5 if close else 1.0)
	_shot_sound(from, weapon)
	if shooter:
		_eject(shooter.model.ejector(), close)
		if weapon.action_sound:
			play_at(from, weapon.action_sound, -10.0, 0.35)


## What the host says the bullets did: where each ended, in whom, and in which HitZone.
## A zone of -1 is a hit that does no harm. Returns where each fighter was hit, on the body.
func bullets(from: Vector3, ends: PackedVector3Array, weapon_id: int, shooter: Fighter = null,
		victims: Array[Fighter] = [], zones: PackedInt32Array = []) -> Dictionary[Fighter, Vector3]:
	var spots: Dictionary[Fighter, Vector3] = {}
	var wall_heard: bool = false
	var own: bool = shooter != null and shooter.role == Fighter.Role.LOCAL
	for i: int in ends.size():
		var victim: Fighter = victims[i] if i < victims.size() else null
		# So close that the muzzle is past the target: the eye still tells the direction.
		var start: Vector3 = shooter.position + shooter.eye() if shooter and from.distance_to(ends[i]) < 1.5 else from
		if victim:
			var spot: Vector3 = _hit_body(victim, start, ends[i], zones[i], not spots.has(victim))
			if not spots.has(victim) or zones[i] == HitZone.HEAD:
				spots[victim] = spot
		else:
			_hit_wall(start, ends[i], Weapon.of(weapon_id).reach, not wall_heard)
			wall_heard = true
		if i % 2 == 0:
			# In a scope the muzzle is right before the eye.
			var ahead: float = 3.0 if own and _zoom() > 2.0 else 0.0
			_tracer(from.move_toward(ends[i], ahead), ends[i])
	_whiz(from, ends[0], shooter)
	return spots


func grenade(path: PackedVector3Array, seconds: float) -> void:
	var body: Node3D = Weapon.of(Weapon.Id.GRENADE).make_model()
	add_child(body)
	body.scale = Vector3.ONE * 0.7
	body.global_position = path[0]
	var flight: Tween = body.create_tween()
	for i: int in range(1, path.size()):
		flight.tween_property(body, "global_position", path[i], seconds / (path.size() - 1))
	flight.tween_callback(body.queue_free)
	body.create_tween().tween_property(body, "rotation", Vector3(14.0, 6.0, 0.0), seconds)
	play_at(path[0], PIN, -4.0)


## Size 1 is a grenade.
func blast(at: Vector3, size: float = 1.0) -> void:
	_flash(at + Vector3.UP * 0.4, 4.5 * size, 0.12)
	_puff(at + Vector3.UP * 0.6, Vector3.UP, WorldStyle.SMOKE, roundi(26 * size), 1.7 * size, 2.8 * sqrt(size), 4.5 * sqrt(size), false, 0.75)
	_puff(at + Vector3.UP * 0.4, Vector3.UP, WorldStyle.FIRE, roundi(34 * size), 1.1 * size, 0.55 * size, 7.0 * sqrt(size), false, 0.95)
	_puff(at, Vector3.UP, WorldStyle.EARTH, roundi(14 * size), 0.5 * size, 0.9 * sqrt(size), 7.0 * sqrt(size))
	_puff(at, Vector3.UP, WorldStyle.SPARK, 14, 0.05, 0.6, 10.0, true)
	var far: float = _distance(at)
	play_at(at, EXPLOSION, 6.0 - far * 0.25, far / SOUND_SPEED)
	play_at(at, EXPLOSION_FAR, minf(-12.0 + far * 0.5, 4.0), far / SOUND_SPEED)


func eliminated(fighter: Fighter) -> void:
	var at: Vector3 = fighter.position
	_cloud_at(&"dust", at + Vector3.UP * 0.1, Vector3.UP, WorldStyle.DUST, 3.0)
	play_at(at, LAND, 0.0, 0.7)
	get_tree().create_timer(FALL_TIME).timeout.connect(_pool.bind(fighter.get_instance_id()))


## Under the body where it came to rest, not where it stood. Returns the place.
func _pool(id: int) -> Vector3:
	var fighter: Fighter = instance_from_id(id) as Fighter
	if fighter == null or fighter.alive or not _bodies.has(id):
		return Vector3.INF
	var middle: BoneAttachment3D = _bodies[id].bones.get("Spine1")
	var at: Vector3 = middle.global_position if middle else fighter.position
	return _stain(at + Vector3.UP * 0.5, Vector3.DOWN, 2.5, 1.3)


func footstep(at: Vector3, surface: StringName, loudness: float) -> void:
	var name: String = {&"grass": "grass", &"dirt": "grass", &"wood": "wood", &"sand": "sand",
			&"metal": "metal"}.get(surface, "stone")
	play_at(at, (_sets["step_" + name] as Array).pick_random(), -17.0 + 10.0 * loudness)
	if loudness > 1.1 and (name == "grass" or name == "sand"):
		_cloud_at(&"dust", at, Vector3.UP, WorldStyle.EARTH, 0.8)


func voice(at: Vector3, female: bool, dying: bool) -> void:
	var name: String = ("death_" if dying else "hurt_") + ("female" if female else "male")
	play_at(at, (_sets[name] as Array).pick_random(), -5.0)


## Seconds is how much later it is heard.
func play_at(at: Vector3, sound: AudioStream, volume: float, seconds: float = 0.0) -> void:
	if seconds > 0.02:
		get_tree().create_timer(seconds).timeout.connect(func() -> void:
			if is_inside_tree():
				play_at(at, sound, volume))
		return
	var player: AudioStreamPlayer3D
	if _sounds.size() < MAX_SOUNDS:
		player = AudioStreamPlayer3D.new()
		player.unit_size = 9.0
		player.max_distance = 75.0
		player.attenuation_filter_cutoff_hz = 7000.0
		player.bus = &"Effects"
		add_child(player)
		_sounds.append(player)
	else:
		player = _sounds[_take(&"sound", MAX_SOUNDS)]
	player.stream = sound
	player.volume_db = volume
	player.pitch_scale = randf_range(0.95, 1.05)
	player.position = at
	player.play()


# --- Sound of shots ----------------------------------------------------------------

func _distance(at: Vector3) -> float:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return camera.global_position.distance_to(at) if camera else 0.0


func _shot_sound(at: Vector3, weapon: Weapon) -> void:
	var far: float = _distance(at)
	var share: float = clampf(inverse_lerp(FAR_FROM, FAR_ONLY, far), 0.0, 1.0)
	var delay: float = far / SOUND_SPEED
	if share < 0.95:
		play_at(at, weapon.sounds.pick_random(), 2.0 - share * 14.0, delay)
	if share > 0.05:
		play_at(at, weapon.far_sound, -8.0 + share * 14.0, delay)


## A bullet that passes close to the head of whoever is watching.
func _whiz(from: Vector3, to: Vector3, shooter: Fighter) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or shooter == null or shooter.role == Fighter.Role.LOCAL:
		return
	var ear: Vector3 = camera.global_position
	var near: Vector3 = Geometry3D.get_closest_point_to_segment(ear, from, to)
	if near.distance_to(ear) < 1.8 and near.distance_to(from) > 4.0:
		play_at(near, WHIZ, 0.0)


# --- What bullets do ---------------------------------------------------------------

## How much larger than real something is shown, to be seen at that distance and zoom.
func _clarity(at: Vector3) -> float:
	return clampf(_distance(at) / _zoom() / CLEAR_UP_TO, 0.7, 3.0)


func _zoom() -> float:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return tan(deg_to_rad(PlayerCamera.FIELD / 2.0)) / tan(deg_to_rad(camera.fov / 2.0)) if camera else 1.0


func _hit_wall(from: Vector3, end: Vector3, reach: float, heard: bool) -> void:
	var way: Vector3 = from.direction_to(end)
	var hit: Dictionary = _ray(end - way * 0.4, end + way * 0.4)
	if hit.is_empty():
		if from.distance_to(end) < reach - 2.5: # Something that is a little elsewhere here.
			_cloud_at(&"dust", end, -way, WorldStyle.DUST, _clarity(end))
		return
	var at: Vector3 = hit.position
	var out: Vector3 = hit.normal
	var thing: Node = hit.collider
	var surface: StringName = thing.get_meta(&"surface", &"stone")
	var size: float = _clarity(at)
	# Dust jumps back out of the hole, more along the wall when the shot was flat.
	var back: Vector3 = (out * 1.6 + way.bounce(out)).normalized()
	var sound: AudioStream
	match surface:
		&"metal":
			_cloud_at(&"sparks", at, back, WorldStyle.SPARK, size)
			_cloud_at(&"dust", at, out, WorldStyle.SMOKE, size * 0.5)
			_mark(at, out, Mark.METAL, MARK_SIZE[&"metal"], thing)
			sound = HIT_METAL
		&"wood":
			_cloud_at(&"chips", at, back, WorldStyle.SPLINTER, size)
			_cloud_at(&"dust", at, out, WorldStyle.SPLINTER, size * 0.8)
			_mark(at, out, Mark.WOOD, MARK_SIZE[&"wood"], thing, Vector3.UP)
			sound = HIT_WOOD
		&"grass", &"dirt", &"sand":
			_cloud_at(&"chips", at, back, WorldStyle.EARTH, size * 1.2)
			_cloud_at(&"dust", at, out, WorldStyle.DUST if surface == &"sand" else WorldStyle.EARTH, size * 1.4)
			_mark(at, out, Mark.EARTH, MARK_SIZE[&"earth"], thing)
			sound = DIRTS.pick_random()
		_:
			_cloud_at(&"chips", at, back, WorldStyle.EARTH, size * 1.3)
			_cloud_at(&"dust", at, out, WorldStyle.STONE_DUST, size * 1.5)
			_mark(at, out, Mark.STONE + randi() % 2, MARK_SIZE[&"stone"], thing)
			sound = STONES.pick_random()
	if heard:
		play_at(at, sound, -5.0)
		# A flat angle on something hard sends the bullet singing away.
		if (surface == &"metal" or surface == &"stone") and absf(way.dot(out)) < 0.6 and randf() < 0.4:
			play_at(at, RICOCHETS.pick_random(), -9.0, 0.03)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


## Puts a mark on a wall. Up is where the top of the picture points, zero for anywhere.
func _mark(at: Vector3, out: Vector3, cell: int, size: float, on: Node, up: Vector3 = Vector3.ZERO) -> void:
	up -= out * up.dot(out)
	if up.length_squared() < 0.01:
		up = (Vector3.RIGHT if absf(out.x) < 0.7 else Vector3.UP).cross(out).rotated(out, randf() * TAU)
	var index: int = _take(&"mark", MAX_MARKS)
	size *= randf_range(0.85, 1.2) * minf(_clarity(at), 1.6)
	var lift: float = 0.005 + _distance(at) * 0.0003 # Far away, depth is less exact.
	_marks.set_instance_transform(index, Transform3D(
			Basis.looking_at(-out, up.normalized()).scaled_local(Vector3.ONE * size), at + out * lift))
	_marks.set_instance_custom_data(index, Color(cell, 0.0, 0.0, 0.0))
	_marked[index] = on.get_instance_id()


## Takes the marks off something that moves away, such as a door.
func clean(thing: Node) -> void:
	for i: int in MAX_MARKS:
		if _marked[i] == thing.get_instance_id():
			_marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.DOWN * 500.0))
			_marked[i] = 0


# --- What bullets do to people -------------------------------------------------------

## Prepares a fighter for wounds.
func add_body(fighter: Fighter) -> void:
	var body: Body = Body.new()
	var skeleton: Skeleton3D = fighter.model.find_child("Skeleton3D", true, false)
	for zone: int in LIMBS:
		for limb: Array in LIMBS[zone]:
			for bone: String in [limb[0], limb[1]]:
				if bone.is_empty() or body.bones.has(bone) or skeleton.find_bone(bone) < 0:
					continue
				var follower: BoneAttachment3D = BoneAttachment3D.new()
				skeleton.add_child(follower)
				follower.bone_name = bone
				body.bones[bone] = follower
	var id: int = fighter.get_instance_id()
	_bodies[id] = body
	fighter.tree_exited.connect(func() -> void: _bodies.erase(id))


## A new life starts without wounds.
func heal_body(fighter: Fighter) -> void:
	if _bodies.has(fighter.get_instance_id()):
		for wound: Decal in _bodies[fighter.get_instance_id()].wounds:
			wound.hide()


## Blood leaves on the far side, in the direction of the bullet. Returns the place on the skin.
func _hit_body(fighter: Fighter, from: Vector3, end: Vector3, zone: int, heard: bool) -> Vector3:
	var way: Vector3 = from.direction_to(end)
	var middle: Vector3 = end
	var bone: BoneAttachment3D = null
	var thick: float = 0.12
	var nearest: float = INF
	var body: Body = _bodies.get(fighter.get_instance_id())
	for limb: Array in LIMBS[HitZone.CHEST if zone < 0 else zone] if body else []:
		var one: BoneAttachment3D = body.bones.get(limb[0])
		if one == null:
			continue
		var a: Vector3 = one.global_position
		var b: Vector3 = body.bones[limb[1]].global_position if body.bones.has(limb[1]) \
				else a + (a - body.bones["Neck"].global_position).normalized() * 0.15
		var close: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
				from, end + way * 2.0, a, b)
		var away: float = close[0].distance_to(close[1])
		if away < nearest:
			nearest = away
			bone = one
			thick = limb[2]
			# The rules are generous at the edge of a body; blood is not shown in thin air.
			middle = close[1] + (close[0] - close[1]).limit_length(thick * 0.6)
	var skin: Vector3 = middle - way * thick
	var size: float = _clarity(skin)
	if zone < 0: # Protected.
		_cloud_at(&"dust", skin, -way, WorldStyle.DUST, size)
		return skin
	var strength: float = 1.35 if zone == HitZone.HEAD else (0.75 if zone >= HitZone.ARMS else 1.0)
	if heard:
		play_at(skin, FLESH.pick_random(), 0.0)
	if bone:
		_wound(fighter, body, bone, middle, way, WOUND_SIZE[zone])
	_stain(middle, way, BLOOD_REACH, 0.65 * strength)
	if _distance(skin) < 0.7: # The own body: red clouds would only blind.
		return skin
	_cloud_at(&"mist", skin - way * 0.04, (Vector3.UP * 0.8 - way).normalized(), WorldStyle.BLOOD_MIST, size * 1.1 * strength)
	_cloud_at(&"mist", middle + way * thick, way, WorldStyle.BLOOD_MIST, size * 1.7 * strength)
	_cloud_at(&"drops", middle + way * thick, (way + Vector3.UP * 0.35).normalized(), WorldStyle.BLOOD, size * strength)
	return skin


func _wound(fighter: Fighter, body: Body, bone: BoneAttachment3D, at: Vector3, way: Vector3, size: float) -> void:
	var wound: Decal
	if body.wounds.size() < MAX_WOUNDS:
		wound = Decal.new()
		wound.texture_albedo = WOUND
		wound.normal_fade = 0.35
		wound.upper_fade = 0.02
		wound.lower_fade = 0.02
		# Only the soldier; the own arms in first person are something else.
		wound.cull_mask = PlayerCamera.OWN_BODY_LAYER if fighter.role == Fighter.Role.LOCAL else 1
		body.wounds.append(wound)
		bone.add_child(wound)
	else:
		wound = body.wounds[body.next]
		body.next = (body.next + 1) % MAX_WOUNDS
		if wound.get_parent() != bone:
			wound.reparent(bone, false)
	size *= randf_range(0.9, 1.15) * minf(maxf(_clarity(at), 1.0), 1.5)
	wound.size = Vector3(size, 0.34, size)
	# A decal looks along its own -y.
	var side: Vector3 = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	wound.global_transform = Transform3D(Basis(side, -way, side.cross(-way)), at)
	wound.show()


## Blood on what is behind, or else on the ground. Returns the place, or Vector3.INF.
func _stain(from: Vector3, way: Vector3, reach: float, size: float) -> Vector3:
	var hit: Dictionary = _ray(from, from + way * reach)
	if hit.is_empty():
		way = (way + Vector3.DOWN * 1.3).normalized()
		hit = _ray(from, from + way * reach)
	if hit and hit.collider is StaticBody3D:
		var cell: int = Mark.SPLAT + randi() % 2 if absf(way.dot(hit.normal)) < 0.8 else Mark.DROPS
		_mark(hit.position, hit.normal, cell, size, hit.collider, way)
		return hit.position
	return Vector3.INF


func _eject(from: Transform3D, close: bool) -> void:
	if close or _distance(from.origin) > 14.0:
		return
	var node: MeshInstance3D
	var index: int = _cases.size()
	if _cases.size() < MAX_CASES:
		node = MeshInstance3D.new()
		var mesh: CylinderMesh = CylinderMesh.new()
		mesh.top_radius = 0.006
		mesh.bottom_radius = 0.007
		mesh.height = 0.045
		mesh.radial_segments = 6
		var brass: StandardMaterial3D = StandardMaterial3D.new()
		brass.albedo_color = Color("b98d3e")
		brass.metallic = 0.8
		brass.roughness = 0.35
		mesh.material = brass
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_cases.append(node)
		_falls.append(null)
	else:
		index = _take(&"case", MAX_CASES)
		node = _cases[index]
		_falls[index].kill() # Its end would hide the new one.
	node.show()
	var start: Vector3 = from.origin
	var push: Vector3 = from.basis.orthonormalized() * Vector3(randf_range(1.2, 1.9), randf_range(1.2, 1.8), 0.3)
	var spin: Vector3 = Vector3(randf(), randf(), randf()) * 18.0
	var below: Dictionary = _ray(start, start + Vector3.DOWN * 4.0)
	var ground: float = (below.position.y if below else start.y - 4.0) + 0.02
	var fall: float = (push.y + sqrt(push.y * push.y + 19.6 * maxf(start.y - ground, 0.0))) / 9.8
	var tween: Tween = node.create_tween()
	_falls[index] = tween
	tween.tween_method(func(t: float) -> void:
		node.position = start + push * t + Vector3.DOWN * 4.9 * t * t
		node.rotation = spin * t, 0.0, fall, fall)
	tween.tween_callback(play_at.bind(start + push * fall + Vector3.DOWN * (start.y - ground), CASING, -20.0))
	tween.tween_interval(1.5)
	tween.tween_callback(node.hide)


# --- Reused parts ------------------------------------------------------------------

func _take(kind: StringName, count: int) -> int:
	_next[kind] = (_next.get(kind, -1) + 1) % count
	return _next[kind]


func _tracer(from: Vector3, to: Vector3) -> void:
	var length: float = from.distance_to(to)
	if length < 1.5:
		return
	var index: int = _take(&"beam", MAX_BEAMS)
	var beam: MeshInstance3D = _beams[index]
	var paint: ShaderMaterial = beam.material_override
	var streak: float = minf(TRACER_LENGTH / length, 0.6)
	paint.set_shader_parameter(&"start", from)
	paint.set_shader_parameter(&"end", to)
	paint.set_shader_parameter(&"streak", streak)
	paint.set_shader_parameter(&"head", streak * 0.5)
	paint.set_shader_parameter(&"trail", 0.2)
	beam.show()
	if _flights[index]:
		_flights[index].kill()
	_flights[index] = beam.create_tween().set_parallel()
	_flights[index].tween_property(paint, "shader_parameter/head", 1.0 + streak,
			clampf(length / TRACER_SPEED, TRACER_TIMES.x, TRACER_TIMES.y))
	_flights[index].tween_property(paint, "shader_parameter/trail", 0.0, TRAIL_TIME)
	_flights[index].chain().tween_callback(beam.hide)


## Size also makes it faster and wider.
func _cloud_at(kind: StringName, at: Vector3, way: Vector3, color: Color, size: float) -> void:
	var cloud: CPUParticles3D = _clouds[kind][_take(kind, EffectParts.CLOUDS[kind][0])]
	cloud.position = at
	cloud.scale = Vector3.ONE * size
	cloud.direction = way
	cloud.color = color
	cloud.restart()


func _flash(at: Vector3, size: float, seconds: float = FLASH_TIME) -> void:
	var node: MeshInstance3D
	if _flashes.size() < MAX_FLASHES:
		node = MeshInstance3D.new()
		var quad: QuadMesh = QuadMesh.new()
		var paint: StandardMaterial3D = EffectParts.paint(WorldStyle.FLASH, true)
		paint.albedo_texture = EffectParts.star()
		paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		paint.billboard_keep_scale = true
		quad.material = paint
		node.mesh = quad
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var light: OmniLight3D = OmniLight3D.new()
		light.light_color = WorldStyle.FLASH
		light.omni_range = 5.0
		node.add_child(light)
		add_child(node)
		_flashes.append(node)
	else:
		node = _flashes[_take(&"flash", MAX_FLASHES)]
	node.position = at
	node.scale = Vector3.ONE * size * randf_range(0.8, 1.2)
	(node.get_child(0) as OmniLight3D).light_energy = 1.2 if size < 1.0 else 6.0
	(node.get_child(0) as OmniLight3D).omni_range = 5.0 if size < 1.0 else 14.0
	node.show()
	var tween: Tween = node.create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(node.hide)


func _puff(at: Vector3, way: Vector3, color: Color, amount: int, size: float, seconds: float,
		speed: float, glowing: bool = false, thick: float = 0.55) -> void:
	var cloud: CPUParticles3D
	if _puffs.size() < MAX_PUFFS:
		cloud = CPUParticles3D.new()
		var quad: QuadMesh = QuadMesh.new()
		quad.material = EffectParts.paint(Color.WHITE, false)
		cloud.mesh = quad
		cloud.one_shot = true
		cloud.explosiveness = 0.95
		cloud.spread = 38.0
		cloud.damping_min = 2.0
		cloud.damping_max = 4.0
		cloud.angle_max = 360.0
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var grow: Curve = Curve.new()
		grow.max_value = 2.0
		grow.add_point(Vector2(0.0, 0.5))
		grow.add_point(Vector2(1.0, 1.8))
		cloud.scale_amount_curve = grow
		cloud.color_ramp = Gradient.new()
		add_child(cloud)
		_puffs.append(cloud)
	else:
		cloud = _puffs[_take(&"puff", MAX_PUFFS)]
	var paint: StandardMaterial3D = (cloud.mesh as QuadMesh).material
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.albedo_texture = EffectParts.soft() if glowing or size < 0.06 else EffectParts.PUFF
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if glowing else BaseMaterial3D.BLEND_MODE_MIX
	cloud.color_ramp.set_color(0, Color(color, 1.0 if glowing else thick))
	cloud.color_ramp.set_color(1, Color(color, 0.0))
	cloud.position = at
	cloud.direction = way
	cloud.amount = amount
	cloud.lifetime = seconds
	cloud.scale_amount_min = size * 0.7
	cloud.scale_amount_max = size * 1.3
	cloud.initial_velocity_min = speed * 0.4
	cloud.initial_velocity_max = speed
	cloud.gravity = Vector3.UP * 0.5 if color == WorldStyle.SMOKE else Vector3.DOWN * 5.0
	cloud.restart()
