extends SceneTree
## Takes the pictures of the maps for the menus and the loading screen: assets/maps/<id>.jpg.
## Run it after a map changed, then import. A new map works without a line in VIEWS.
## Usage: godot --path . --script tools/make_map_previews.gd
## One map: add -- fort. To try another place: add -- fort 20,18,20 0,0,0 45, that is from, to and
## angle; the picture then goes to build/shots.

const SIZE: Vector2i = Vector2i(1024, 576)
const QUALITY: float = 0.76
const FOLDER: String = "res://assets/maps/"
## From where, to where, angle of the lens. Without a line: from a corner of the map.
const VIEWS: Dictionary[StringName, Array] = {
	&"dock": [Vector3(19.5, 7.0, 8.0), Vector3(-4.0, 0.0, -1.0), 50.0],
	&"fort": [Vector3(20.0, 15.0, 22.0), Vector3(-1.0, 0.0, -1.0), 50.0],
	&"street": [Vector3(0.5, 14.0, 22.0), Vector3(-1.0, 0.0, -2.0), 56.0],
	&"village": [Vector3(-25.0, 16.0, 14.0), Vector3(0.0, 0.0, -1.0), 48.0],
	&"valley": [Vector3(68.0, 42.0, 62.0), Vector3(4.0, 0.0, -8.0), 52.0],
}


func _initialize() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	settings.file = "user://map_previews.cfg"
	settings.quality = 2
	root.mode = Window.MODE_WINDOWED
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = SIZE
	root.msaa_3d = Viewport.MSAA_4X
	root.positional_shadow_atlas_size = 4096
	RenderingServer.directional_shadow_atlas_set_size(8192, false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/shots"))
	var words: PackedStringArray = OS.get_cmdline_user_args()
	var maps: GDScript = load("res://maps/game_maps.gd")
	for id: StringName in maps.ids():
		if not words.is_empty() and words[0] != id:
			continue
		var map: Node3D = maps.create(id)
		var view: Array = VIEWS.get(id, [Vector3(1.05, 0.8, 1.05) * map.half, Vector3.ZERO, 48.0])
		var file: String = FOLDER + "%s.jpg" % id
		if words.size() == 4:
			view = [_point(words[1]), _point(words[2]), float(words[3])]
			file = "res://build/shots/map_%s.jpg" % id
		await _take(map, view, file)
	quit()


func _take(map: Node3D, view: Array, file: String) -> void:
	root.add_child(map)
	root.scaling_3d_scale = 2.0
	# Clear air over the map, and haze over the plain behind it.
	map.environment.fog_mode = Environment.FOG_MODE_DEPTH
	map.environment.fog_depth_curve = 1.0
	map.environment.fog_depth_begin = map.half * 2.4
	map.environment.fog_depth_end = map.half * 7.0
	map.environment.fog_density = 0.95
	for sun: DirectionalLight3D in map.find_children("*", "DirectionalLight3D", true, false):
		sun.directional_shadow_max_distance = map.half * 3.5
	var camera: Camera3D = Camera3D.new()
	camera.fov = view[2]
	camera.far = 600.0
	root.add_child(camera)
	camera.look_at_from_position(view[0], view[1])
	camera.make_current()
	await create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	picture.save_jpg(file, QUALITY)
	print(file, " ", picture.get_size(), " ", FileAccess.get_file_as_bytes(file).size() / 1024, " KB")
	camera.free()
	map.free()


static func _point(text: String) -> Vector3:
	var parts: PackedFloat64Array = text.split_floats(",")
	return Vector3(parts[0], parts[1], parts[2])
