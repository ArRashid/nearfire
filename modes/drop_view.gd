class_name DropView
extends Node3D
## What one sees and hears of the way down: the plane, parachutes, how high this player is, and
## the line of the plane on the small map. AirDrop decides where everybody is.

const PLANE: String = "res://assets/world/plane.glb"
const PARACHUTE: String = "res://assets/world/parachute.glb"
const ENGINES: String = "res://assets/audio/plane.ogg"
const OPENING: String = "res://assets/audio/parachute.wav"
## Seconds the plane is still seen after it has left the map, and m/s it climbs then.
const PLANE_LEAVES: float = 9.0
const PLANE_CLIMB: float = 2.0
## Turns a second.
const PROPELLER: float = 7.0
## Metres above the feet at which the lines meet the harness.
const HARNESS: float = 1.35
## Seconds a parachute takes to fill, and to sink down behind somebody who has landed.
const FILL_TIME: float = 0.7
const SINK_TIME: float = 1.5
## Metres the wind takes it away meanwhile.
const BLOWN: float = 7.0
## Metres one can see up there on maps where less is enough on the ground.
const HIGH_SIGHT: float = DropLand.FAR + 200.0
const TEXT_SIZE: int = 20

var arena: Arena
var airdrop: AirDrop

var _land: DropLand
var _plane: Node3D
## Each turns around its own middle.
var _propellers: Array[Node3D] = []
var _engines: AudioStreamPlayer3D
## Who hangs on which.
var _canopies: Dictionary[Fighter, Node3D] = {}
var _label: Label = Label.new()
var _high: bool = false


func _ready() -> void:
	_land = DropLand.new(arena.map)
	add_child(_land)
	_plane = _load(PLANE)
	add_child(_plane)
	for part: MeshInstance3D in _plane.find_children("Propeller*", "MeshInstance3D", true, false):
		_propellers.append(_make_hub(part))
	if load(ENGINES) if ResourceLoader.exists(ENGINES) else null:
		var loop: AudioStreamOggVorbis = (load(ENGINES) as AudioStreamOggVorbis).duplicate()
		loop.loop = true
		_engines = AudioStreamPlayer3D.new()
		_engines.stream = loop
		_engines.unit_size = 22.0
		_engines.max_distance = 320.0
		_engines.volume_db = -4.0
		_engines.bus = &"Effects"
		_engines.autoplay = true
		_plane.add_child(_engines)
	_label.add_theme_font_size_override("font_size", TEXT_SIZE)
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.7))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.hud().combat.add_child(_label)
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.offset_left = -230.0
	_label.offset_right = -70.0
	_label.offset_top = -14.0
	_label.offset_bottom = 14.0
	_label.hide()
	_land.hide()


func _physics_process(_delta: float) -> void:
	airdrop.explore()


func _process(delta: float) -> void:
	if arena.controller == null:
		return
	_show_plane(delta)
	for fighter: Fighter in arena.fighters.values():
		if fighter.drop == Fighter.Drop.GLIDE and not _canopies.has(fighter):
			_open_canopy(fighter)
		elif _canopies.has(fighter) and fighter.drop != Fighter.Drop.GLIDE:
			_drop_canopy(fighter)
	for fighter: Fighter in _canopies.keys():
		if not is_instance_valid(fighter): # Left the match, and the parachute with them.
			_canopies.erase(fighter)
			continue
		var tilt: Vector2 = fighter.model.air_tilt()
		_canopies[fighter].rotation = Vector3(tilt.x, 0.0, tilt.y)
	_show_place(arena.controller.viewed)


# --- The plane ------------------------------------------------------------------------------

func _show_plane(delta: float) -> void:
	if _plane == null:
		return
	var when: float = airdrop.age()
	if when > airdrop.seconds + PLANE_LEAVES:
		_plane.queue_free()
		_plane = null
		_propellers.clear()
		return
	_plane.position = airdrop.plane_at(when) + Vector3.UP * maxf(when - airdrop.seconds, 0.0) * PLANE_CLIMB
	_plane.rotation.y = atan2(airdrop.from.x - airdrop.to.x, airdrop.from.z - airdrop.to.z)
	# Air is never quite still.
	_plane.rotation.z = sin(when * 0.9) * 0.025
	_plane.position.y += sin(when * 1.3) * 0.15
	for propeller: Node3D in _propellers:
		propeller.rotate_z(delta * PROPELLER * TAU)
	# The camera must be exactly where the plane is in this picture, not in the last physics step.
	var me: Fighter = arena.controller.fighter
	if me.drop == Fighter.Drop.PLANE and airdrop.ready:
		me.position = airdrop.plane_at(clampf(when, 0.0, airdrop.seconds))


## A new parent in the middle of a part, so that it turns around that.
func _make_hub(part: MeshInstance3D) -> Node3D:
	var hub: Node3D = Node3D.new()
	var middle: Vector3 = part.get_aabb().get_center()
	part.get_parent().add_child(hub)
	hub.position = part.transform * middle
	part.reparent(hub, false)
	part.position = -(part.basis * middle)
	return hub


# --- Parachutes --------------------------------------------------------------------------------

func _open_canopy(fighter: Fighter) -> void:
	var canopy: Node3D = _load(PARACHUTE)
	fighter.add_child(canopy)
	canopy.position.y = HARNESS
	canopy.scale = Vector3(0.12, 0.5, 0.12)
	canopy.create_tween().tween_property(canopy, "scale", Vector3.ONE, FILL_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_canopies[fighter] = canopy
	if ResourceLoader.exists(OPENING):
		arena.effects.play_at(fighter.position + Vector3.UP * 4.0, load(OPENING), -2.0)
	if fighter == arena.controller.viewed:
		arena.controller.camera.shake(0.45)


## The cloth falls together and sinks to the ground.
func _drop_canopy(fighter: Fighter) -> void:
	var canopy: Node3D = _canopies[fighter]
	_canopies.erase(fighter)
	canopy.reparent(self)
	for lines: Node in canopy.find_children("Lines*", "MeshInstance3D", true, false):
		lines.hide() # Slack ropes are too thin to miss.
	var away: Vector3 = canopy.position + canopy.global_basis.z * BLOWN
	away.y = arena.map.height_at(away.x, away.z) - 0.2
	var fall: Tween = canopy.create_tween().set_parallel()
	fall.tween_property(canopy, "scale", Vector3(0.8, 0.06, 0.8), SINK_TIME).set_ease(Tween.EASE_IN)
	fall.tween_property(canopy, "position", away, SINK_TIME)
	fall.chain().tween_property(canopy, "scale", Vector3.ONE * 0.01, 0.5).set_delay(1.0)
	fall.chain().tween_callback(canopy.queue_free)


# --- Display ---------------------------------------------------------------------------------------

func _show_place(viewed: Fighter) -> void:
	var map: ZoneMap = arena.hud().combat.small_map
	var up: bool = viewed.is_dropping()
	map.whole = up
	map.way = PackedVector2Array([_flat(airdrop.from), _flat(airdrop.to)]) if viewed.drop == Fighter.Drop.PLANE and airdrop.ready \
			else PackedVector2Array()
	map.way_at = _flat(viewed.position)
	_label.visible = up
	if up:
		_label.text = "Height %d m" % maxi(roundi(viewed.position.y - arena.map.height_at(viewed.position.x, viewed.position.z)), 0)
	if up != _high:
		_high = up
		_land.visible = up
		arena.controller.camera.set_view_distance(maxf(HIGH_SIGHT, arena.map.view_distance) if up else arena.map.view_distance)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


static func _load(file: String) -> Node3D:
	if ResourceLoader.exists(file):
		return (load(file) as PackedScene).instantiate()
	return _stand_in(file == PLANE)


## Plain shapes for as long as the model is not there.
static func _stand_in(is_plane: bool) -> Node3D:
	var whole: Node3D = Node3D.new()
	for size: Vector3 in ([Vector3(2.8, 3.0, 22.0), Vector3(29.0, 0.4, 3.0)] as Array[Vector3]) if is_plane else ([Vector3(5.0, 1.6, 5.0)] as Array[Vector3]):
		var part: MeshInstance3D = MeshInstance3D.new()
		var box: Mesh = BoxMesh.new() if is_plane else SphereMesh.new()
		part.mesh = box
		part.scale = size
		part.position.y = 0.0 if is_plane else 7.0
		whole.add_child(part)
	return whole
