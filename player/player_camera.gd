class_name PlayerCamera
extends Node3D
## One camera for first person, third person, aiming, scopes and driving.
## Turning is never smoothed, because that would feel like delay; everything else is.

enum Zoom { NONE, AIM, SCOPE }

const OWN_BODY_LAYER: int = 2
## Exactly where shots start, so nothing is hit that the sights are clear of.
const EYE: Vector3 = Vector3(0.0, 1.55, 0.0)
const SHOULDER: Vector3 = Vector3(0.55, 1.65, 0.0)
const THIRD_PERSON_DISTANCE: float = 2.8
const AIM_DISTANCE: float = 1.5
const DRIVE_DISTANCE: float = 5.5
const AIM_ZOOM: float = 1.35
## Vertical field of view in landscape; portrait fixes the horizontal one instead.
const FIELD: float = 70.0
const FIELD_PORTRAIT: float = 58.0
const SPEED: float = 14.0
## Behind the wheel.
const DRIVE_PLACE: Vector3 = Vector3(0.0, 2.1, 0.0)
## On the way down: metres to the camera, and what it turns around, seen from the feet.
const AIR_DISTANCE: Dictionary[Fighter.Drop, float] = {
	Fighter.Drop.PLANE: 30.0, Fighter.Drop.FALL: 5.0, Fighter.Drop.GLIDE: 9.5,
}
const AIR_PLACE: Dictionary[Fighter.Drop, Vector3] = {
	Fighter.Drop.PLANE: Vector3.ZERO, Fighter.Drop.FALL: Vector3(0.0, 1.9, 0.0), Fighter.Drop.GLIDE: Vector3(0.0, 3.4, 0.0),
}
const AIR_EASE: float = 5.0
## Free space the camera wants beside the shoulder.
const SIDE_ROOM: float = 0.25
## The right hand, seen from the eyes.
const HAND: Vector3 = Vector3(0.13, -0.19, -0.27)
const HAND_ONE: Vector3 = Vector3(0.11, -0.15, -0.42)
const HAND_SPRINT: Vector3 = Vector3(0.1, -0.24, -0.26)
const TURN_SPRINT: Vector3 = Vector3(-0.35, 0.75, 0.15)
const LOWERED: float = 0.3
## Seconds until the eye is behind the lens.
const SCOPE_TIME: float = 0.16
## Metres from the lens to the eye.
const LENS_AWAY: float = -0.2
## Radians the view wanders through a scope, standing still.
const WANDER: float = 0.0024
## Nearest enemy, and nearest other thing, the aim is kept on when the eye moves. Turning a
## lot for a wall in front of the nose would only confuse.
const NEAREST_ENEMY: float = 1.5
const NEAREST_THING: float = 8.0
## The black around the lens is really in front of the camera, so nothing behind it is drawn.
const MASK_AWAY: float = 0.06
## The own body shows again once the camera is this far behind it.
const BODY_SEEN_FROM: float = 0.6
## A rear sight this close to the eye is only a soft ring.
const RING_SHADER: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled;
uniform float shown = 0.0;
void fragment() {
	vec2 at = (UV - 0.5) * 2.0;
	float away = length(at);
	float ring = smoothstep(0.42, 0.54, away) * (1.0 - smoothstep(0.60, 0.78, away));
	float stem = (1.0 - smoothstep(0.10, 0.24, abs(at.x))) * smoothstep(0.52, 0.68, at.y) * (1.0 - smoothstep(0.8, 1.0, at.y));
	ALBEDO = vec3(0.012 + 0.02 * max(0.0, -at.y));
	ALPHA = max(ring, stem) * 0.72 * shown;
}
"""
## From the eyes to the feet of the body that the arms belong to.
const BODY: Vector3 = Vector3(0.0, -1.79, 0.0)
## Change of BODY while a pistol is raised: the arms come up from below, close together.
const BODY_PISTOL: Vector3 = Vector3(0.0, -0.16, -0.06)
## The left shoulder is in front, as with any long gun.
const BODY_TURN: float = -0.6

## Whose arms are seen in first person. Set before adding to the tree.
var look: PlayerLook = PlayerLook.new()
var zoom: Zoom = Zoom.NONE
## How much closer things look right now. Turning slows down by this much.
var magnification: float = 1.0

## How restless the hands are: 0 is a rock, 1 is standing still.
var restless: float = 1.0
## What the crosshair points at, and whether that is an enemy. The view turns to stay on it
## when the eye moves between the shoulder and the sights.
var focus: Vector3 = Vector3.INF
var focus_is_enemy: bool = false

var _optic: bool = false
var _scope_item: int = WeaponState.EMPTY
## 1 when the eye is behind the lens.
var _raised: float = 0.0
var _third_person: bool = true
var _scope: float = 1.7
var _driving: bool = false
var _drop: float = 0.0
## The same, followed softly.
var _sunk: float = 0.0
## 0 is behind the shoulder, 1 is in the eyes.
var _inside: float = 0.0
## Metres to the point the aim is kept on, chosen when the eye starts to move. On the way
## the crosshair may cross the edge of a cover, which must not count.
var _focus_away: float = 0.0
var _keeping: bool = false
var _riding: float = 0.0
var _way_down: Fighter.Drop = Fighter.Drop.NONE
## 1 on the way down, and where the camera is then.
var _flying: float = 0.0
var _air_place: Vector3 = Vector3.ZERO
## Part of the way to the shoulder that is free of walls.
var _side: float = 1.0
var _was_through: bool = false
var _mask: MeshInstance3D = MeshInstance3D.new()
var _ring: MeshInstance3D = MeshInstance3D.new()
var _arm: SpringArm3D = SpringArm3D.new()
var _camera: Camera3D = Camera3D.new()
var _arms: Node3D
var _skeleton: Skeleton3D
var _rig: SoldierRig = SoldierRig.new()
var _gun: Node3D
var _kick: float = 0.0
var _shake: float = 0.0
var _lowered: float = 0.0
var _hand: Vector3 = HAND
## 1 while both arms are stretched out to a raised pistol.
var _tucked: float = 0.0
var _hand_turn: Vector3 = Vector3.ZERO
## Half steps walked, in radians, and how strongly the walk shows.
var _phase: float = 0.0
var _walking: float = 0.0
var _bob: Vector2 = Vector2.ZERO
var _landed: float = 0.0
var _lean: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _last_view: Vector3 = Vector3.ZERO
var _clock: float = 0.0


func _ready() -> void:
	_arm.collision_mask = 1
	_arm.margin = 0.1
	var probe: SphereShape3D = SphereShape3D.new()
	probe.radius = 0.2
	_arm.shape = probe
	add_child(_arm)
	_camera.near = 0.03
	_arm.add_child(_camera)
	_arms = look.make_body("Arms")
	_arms.position = BODY
	_arms.rotation.y = PI + BODY_TURN # The model file faces +Z.
	_camera.add_child(_arms)
	_skeleton = _arms.find_child("Skeleton3D", true, false)
	_rig.place_weapon = _place_weapon
	_rig.right_elbow = Vector3(0.5, -1.3, 0.0) # Below the stock, out of view.
	set_weapon(Weapon.Id.RIFLE)
	_skeleton.add_child(_rig)
	_camera.make_current()
	_make_mask()
	_make_ring()
	set_third_person(Settings.third_person)
	_update(1.0)


func set_third_person(enabled: bool) -> void:
	if enabled != _third_person:
		_choose_focus()
	_third_person = enabled
	_update_parts()


## How far one can see on this map.
func set_view_distance(metres: float) -> void:
	_camera.far = metres


## Optic is false for iron sights, which show the weapon instead of a lens.
func set_zoom(new_zoom: Zoom, scope: float, optic: bool = false) -> void:
	if new_zoom != zoom:
		_choose_focus()
	if optic and scope != _scope and zoom == Zoom.SCOPE:
		_raised = 0.0 # Another scope: raise it first.
	zoom = new_zoom
	_scope = scope
	_optic = optic
	_update_parts()


func set_driving(yes: bool) -> void:
	_driving = yes
	forget_focus()
	_update_parts()


## Follows the eyes when crouching or lying down.
func set_eye_height(height: float) -> void:
	_drop = Fighter.EYES[0] - height


func set_weapon(id: int, scope: int = WeaponState.EMPTY) -> void:
	if _gun and _rig.weapon == Weapon.of(id) and _scope_item == scope:
		return # The host confirms what is already in hand.
	if _gun:
		_gun.free()
	_scope_item = scope
	_gun = Weapon.of(id).make_model(scope)
	look.paint_weapon(_gun)
	for mesh: MeshInstance3D in _gun.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skeleton.add_child(_gun)
	_rig.hold(Weapon.of(id), _gun)
	_lowered = LOWERED # Comes up from below.


func reload() -> void:
	_rig.reload()


func throw_arm() -> void:
	_rig.throw_arm()


func reach_out() -> void:
	_rig.reach_out()


func land() -> void:
	_landed = 1.0


func kick(strength: float) -> void:
	_kick = minf(_kick + clampf(strength * 14.0, 0.1, 0.8), 1.0)


func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


## A foot touches the ground now, so the head is at its lowest.
func step() -> void:
	_phase = lerpf(_phase, roundf(_phase / PI) * PI, 0.4)


## Where the crosshair points, ignoring anything between the camera and the player.
func aim_ray() -> PackedVector3Array:
	var forward: Vector3 = -_camera.global_basis.z
	# The middle of the picture, which the offsets of the walk move as well.
	var middle: Vector3 = _camera.global_transform * Vector3(_camera.h_offset, _camera.v_offset, 0.0)
	var from: Vector3 = middle + forward * _arm.get_hit_length()
	return PackedVector3Array([from, from + forward * _camera.far])


## Start of the visible tracer in first person.
func muzzle() -> Vector3:
	return _gun.to_global(_rig.weapon.muzzle)


## True once the lens fills the view.
func is_through_scope() -> bool:
	return zoom == Zoom.SCOPE and _optic and _raised >= 1.0


func is_third_person() -> bool:
	return _third_person


## Half the angle that the picture covers along the short side of the screen, in radians.
func half_field() -> float:
	return deg_to_rad(_camera.fov) / 2.0


## How far the eye is from the middle of the lens, from -1 to 1. Shown as a moving shadow.
func lens_shift() -> Vector2:
	return Vector2(-_sway.y, _sway.x - _kick * 0.05) * 5.0 + _bob * 6.0


## True in first person and while looking through a scope.
func is_inside_head() -> bool:
	return not _driving and not _way_down and (not _third_person or zoom == Zoom.SCOPE)


func set_pitch(pitch: float) -> void:
	_arm.rotation.x = pitch


func _update_parts() -> void:
	var inside: bool = is_inside_head()
	var through: bool = is_through_scope()
	_arms.visible = inside and not through
	# Not while the camera is still inside the body.
	_camera.set_cull_mask_value(OWN_BODY_LAYER, not inside and _arm.get_hit_length() > BODY_SEEN_FROM)
	_mask.visible = through
	if through != _was_through:
		_was_through = through
		# The lens comes in front of the eye, and leaves it, at once.
		magnification = _scope if through else minf(magnification, AIM_ZOOM)


func _process(delta: float) -> void:
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-13.0 * delta))
	_shake = move_toward(_shake, 0.0, delta * 1.6)
	_lowered = move_toward(_lowered, 0.0, delta * 1.1)
	_landed = move_toward(_landed, 0.0, delta * 3.0)
	_raised = move_toward(_raised, 1.0 if zoom == Zoom.SCOPE else 0.0, delta / SCOPE_TIME)
	_update_parts()
	_move_body(delta)
	_update(1.0 - exp(-SPEED * delta))
	_show_ring()


func _update(weight: float) -> void:
	_follow_drop(weight)
	var inside: bool = is_inside_head()
	var distance: float = 0.0
	if _driving:
		distance = DRIVE_DISTANCE
	elif not inside:
		distance = AIM_DISTANCE if zoom == Zoom.AIM else THIRD_PERSON_DISTANCE
	if _way_down:
		distance = AIR_DISTANCE[_way_down]
		weight = minf(weight, 1.0 - exp(-AIR_EASE * get_process_delta_time()))
	_arm.spring_length = lerpf(_arm.spring_length, distance, weight)
	if inside and _arm.spring_length < 0.05:
		_arm.spring_length = 0.0
	var before: Vector3 = _place()
	_side = lerpf(_side, 1.0 if inside else _free_side(), weight)
	_inside = lerpf(_inside, 1.0 if inside else 0.0, weight)
	if absf(_inside - float(inside)) < 0.004:
		_inside = float(inside)
	if _keeping:
		_keep_focus(before, _place())
		_keeping = not is_equal_approx(_inside, float(inside))
	_sunk = lerpf(_sunk, _drop, weight)
	_riding = lerpf(_riding, 1.0 if _driving else 0.0, weight)
	position = _place().lerp(DRIVE_PLACE, _riding).lerp(_air_place, _flying)
	if get_parent() is Fighter:
		position.y += (get_parent() as Fighter).step_lag()
	var wanted: float = 1.0
	if zoom == Zoom.AIM:
		wanted = AIM_ZOOM
	elif zoom == Zoom.SCOPE:
		wanted = _scope if not _optic or _raised >= 1.0 else AIM_ZOOM
	magnification = lerpf(magnification, wanted, weight)
	var view: Vector2 = get_viewport().get_visible_rect().size
	var portrait: bool = view.y > view.x
	_camera.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
	var field: float = FIELD_PORTRAIT if portrait else FIELD
	_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(field / 2.0)) / magnification))
	# Magnified, the same shake would throw the target out of the lens.
	var shake_now: float = _shake * 0.05 / magnification
	_camera.h_offset = _bob.x + randf_range(-1.0, 1.0) * shake_now
	_camera.v_offset = _bob.y + randf_range(-1.0, 1.0) * shake_now
	_mask.position = Vector3(_camera.h_offset, _camera.v_offset, -MASK_AWAY)
	_mask.scale = Vector3.ONE * tan(half_field()) * MASK_AWAY


## The view belongs to whoever carries the camera, also when that is somebody else.
func _follow_drop(weight: float) -> void:
	var body: Fighter = get_parent() as Fighter
	var drop: Fighter.Drop = body.drop if body else Fighter.Drop.NONE
	if drop != _way_down:
		if _way_down == Fighter.Drop.NONE:
			_flying = 1.0 # The match begins in the plane.
			_arm.spring_length = AIR_DISTANCE[drop]
			_air_place = AIR_PLACE[drop]
		_way_down = drop
		forget_focus()
		_update_parts()
	if _way_down:
		_air_place = _air_place.lerp(AIR_PLACE[_way_down], 1.0 - exp(-AIR_EASE * get_process_delta_time()))
	_flying = lerpf(_flying, 1.0 if _way_down else 0.0, weight)


## From the feet to the point the camera turns around.
func _place() -> Vector3:
	var shoulder: Vector3 = Vector3(SHOULDER.x * _side, SHOULDER.y - _sunk * 0.7, 0.0)
	return shoulder.lerp(EYE + Vector3.DOWN * _sunk, _inside)


## Beside a wall the camera comes closer to the head, or it would look through the wall.
func _free_side() -> float:
	var body: Fighter = get_parent() as Fighter
	if body == null or _driving:
		return 1.0
	var from: Vector3 = body.global_position + Vector3.UP * (SHOULDER.y - _sunk * 0.7)
	var way: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, body.yaw) * (SHOULDER.x + SIDE_ROOM)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + way, 1))
	if hit.is_empty():
		return 1.0
	return clampf((from.distance_to(hit["position"]) - SIDE_ROOM) / SHOULDER.x, 0.0, 1.0)


## Turns the player so that the crosshair stays on the same point while the eye moves.
func _keep_focus(before: Vector3, after: Vector3) -> void:
	var body: Fighter = get_parent() as Fighter
	if body == null or body.role != Fighter.Role.LOCAL or not body.alive or before.is_equal_approx(after):
		return
	var from: Vector3 = body.position + before.rotated(Vector3.UP, body.yaw)
	var way: Vector3 = Vector3.FORWARD.rotated(Vector3.RIGHT, body.pitch).rotated(Vector3.UP, body.yaw)
	var point: Vector3 = from + way * _focus_away
	var yaw: float = body.yaw
	var pitch: float = body.pitch
	for i: int in 3: # Turning moves the shoulder as well, so this takes a few steps.
		var to: Vector3 = point - body.position - after.rotated(Vector3.UP, yaw)
		yaw = atan2(-to.x, -to.z)
		pitch = atan2(to.y, Vector2(to.x, to.z).length())
	_focus_away = point.distance_to(body.position + after.rotated(Vector3.UP, yaw))
	body.look(angle_difference(body.yaw, yaw), pitch - body.pitch)


## After a jump to another place, nothing that was seen before matters.
func forget_focus() -> void:
	focus = Vector3.INF
	_focus_away = 0.0
	_keeping = false


## Called just before the eye starts to move.
func _choose_focus() -> void:
	if _driving:
		return
	if _keeping: # Changed again on the way: still the same target.
		return
	_keeping = true
	var body: Fighter = get_parent() as Fighter
	if body == null or not focus.is_finite():
		_focus_away = _camera.far
		return
	var away: float = focus.distance_to(body.position + _place().rotated(Vector3.UP, body.yaw))
	if focus_is_enemy:
		_focus_away = maxf(away, NEAREST_ENEMY)
	else:
		# From the eyes, the cover beside a target can be in the way that the shoulder sees past.
		_focus_away = maxf(maxf(away, NEAREST_THING), _focus_away)


## A black plate with a round hole, a little larger than the lens that ScopeView draws.
func _make_mask() -> void:
	const CORNERS: int = 64
	var points: PackedVector3Array = []
	for i: int in CORNERS + 1:
		var way: Vector2 = Vector2.from_angle(TAU * i / CORNERS)
		for far: float in [ScopeView.LENS * 2.0 + 0.02, 4.0]:
			points.append(Vector3(way.x * far, way.y * far, 0.0))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var plate: ArrayMesh = ArrayMesh.new()
	plate.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	var black: StandardMaterial3D = StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	black.albedo_color = Color.BLACK
	black.disable_fog = true
	black.render_priority = Material.RENDER_PRIORITY_MIN # First, to hide the rest.
	_mask.mesh = plate
	_mask.material_override = black
	_mask.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mask.extra_cull_margin = 1.0
	_mask.hide()
	_camera.add_child(_mask)


func _make_ring() -> void:
	var plate: QuadMesh = QuadMesh.new()
	plate.size = Vector2.ONE * 0.05
	var soft: ShaderMaterial = ShaderMaterial.new()
	soft.shader = Shader.new()
	soft.shader.code = RING_SHADER
	_ring.mesh = plate
	_ring.material_override = soft
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.hide()
	_camera.add_child(_ring)


## Close to the eye, the rear sight of the rifle makes way for a soft ring around the front one.
func _show_ring() -> void:
	var share: float = _raised if zoom == Zoom.SCOPE and not _optic else 0.0
	var soft: bool = _arms.visible and share > 0.6 and _rig.weapon.rear_leaf.has_volume()
	_ring.visible = soft
	_rig.weapon.fold_rear_sight(_gun, soft)
	if soft:
		_ring.global_transform = _gun.global_transform.translated_local(_rig.weapon.rear)
		(_ring.material_override as ShaderMaterial).set_shader_parameter("shown", inverse_lerp(0.6, 1.0, share))


## How the walk, the weight and the breath of the body move the head.
func _move_body(delta: float) -> void:
	_clock += delta
	var body: Fighter = get_parent() as Fighter
	var moving: Vector3 = Vector3.ZERO
	if body and body.is_on_floor() and not _driving:
		moving = body.velocity.rotated(Vector3.UP, -body.rotation.y)
	var speed: float = Vector2(moving.x, moving.z).length()
	_phase = wrapf(_phase + speed * delta / Fighter.STEP_LENGTH * PI, 0.0, TAU * 8.0)
	var calm: float = 0.35 if zoom != Zoom.NONE else 1.0
	if zoom == Zoom.SCOPE:
		calm = 0.12 # The sights stay on the target.
	_walking = lerpf(_walking, clampf(speed / 5.0, 0.0, 1.4) * calm, 1.0 - exp(-8.0 * delta))
	_lean = lerpf(_lean, clampf(moving.x / 5.0, -1.0, 1.0), 1.0 - exp(-7.0 * delta))
	var dip: float = sin(_landed * PI) * _landed
	var strength: float = _walking if is_inside_head() else _walking * 0.45
	# An offset, because the arm sets the position of the camera itself.
	_bob = Vector2(sin(_phase) * 0.014, absf(sin(_phase)) * 0.03 - 0.015) * strength + Vector2.UP * dip * 0.12
	_camera.rotation = Vector3(-dip * 0.03, 0.0, -_lean * 0.012 + sin(_phase) * 0.0035 * strength)
	if zoom == Zoom.SCOPE and _optic:
		# Breath and pulse. The shot goes where the reticle is, so this matters.
		var wander: Vector2 = Vector2(sin(_clock * 0.9) + 0.35 * sin(_clock * 2.3),
				sin(_clock * 1.4 + 1.0) + 0.25 * sin(_clock * 3.1)) * WANDER * restless * _raised
		_camera.rotation += Vector3(wander.y, wander.x, 0.0)
	# The gun is heavy: it follows the view a moment later.
	var view: Vector3 = global_rotation + Vector3(_arm.rotation.x, 0.0, 0.0)
	var turned: Vector2 = Vector2(angle_difference(_last_view.x, view.x), angle_difference(_last_view.y, view.y))
	_last_view = view
	_sway = (_sway - turned * 0.35 * calm).clampf(-0.09, 0.09)
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	var running: bool = body != null and body.is_sprinting() and speed > 4.5 and not _rig.is_busy()
	var one_hand: bool = _rig.weapon.one_hand
	var wanted: Vector3 = HAND_ONE if one_hand else HAND
	var turn: Vector3 = Vector3.ZERO
	if zoom == Zoom.SCOPE and _optic:
		wanted = Vector3(0.0, -_rig.weapon.eye_line(_scope_item), LENS_AWAY)
	elif zoom == Zoom.SCOPE:
		# Turned a little, so that the eye, the rear and the front sight are in one line.
		turn.x = _rig.weapon.sight_tilt()
		wanted = Vector3(0.0, 0.0, -_rig.weapon.sight_away)
		wanted.y = -(Basis(Vector3.RIGHT, turn.x) * _rig.weapon.rear).y
	elif running:
		wanted = HAND_SPRINT
		turn = TURN_SPRINT * (0.5 if one_hand else 1.0)
	var ease: float = 1.0 - exp(-(9.0 if zoom == Zoom.NONE else 17.0) * delta)
	_hand = _hand.lerp(wanted, ease)
	var tuck: float = 1.0 if one_hand and zoom == Zoom.SCOPE else 0.0
	_tucked = lerpf(_tucked, tuck, ease)
	_arms.position = BODY + BODY_PISTOL * _tucked
	_arms.rotation.y = PI + BODY_TURN * (1.0 - _tucked)
	_hand_turn = _hand_turn.lerp(turn, ease)


## Called by the rig: the weapon in the space of the skeleton.
func _place_weapon(skeleton: Skeleton3D, _delta: float) -> Transform3D:
	var calm: float = 1.0 if zoom == Zoom.NONE else 0.25
	var lean: float = _lean * (1.0 - _raised)
	var breath: float = sin(_clock * 1.6)
	var walk: Vector3 = Vector3(sin(_phase) * 0.016, -absf(sin(_phase)) * 0.018, 0.0) * _walking
	var down: float = _lowered + _rig.reloading() * 0.05 + sin(_landed * PI) * 0.03
	var at: Vector3 = _hand + walk + Vector3(-_sway.y * 0.12, _sway.x * 0.12 + breath * 0.0022 * calm - down,
			_kick * 0.055)
	var turn: Vector3 = _hand_turn + Vector3(
			_sway.x + _kick * 0.05 - _lowered * 1.6 + _rig.reloading() * 0.22 + breath * 0.002 * calm,
			_sway.y + walk.x * 0.6, -_sway.y * 0.6 * (1.0 - _raised) - lean * 0.03 - _rig.reloading() * 0.4)
	var in_view: Transform3D = Transform3D(Basis.from_euler(turn), at)
	return (_camera.global_transform.affine_inverse() * skeleton.global_transform).affine_inverse() * in_view
