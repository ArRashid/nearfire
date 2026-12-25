extends SceneTree
## Writes maps/map_files.gd: the pictures and models every map loads. The loading screen reads
## them ahead, so its bar moves. Run it after a map got new things.
## Usage: godot --headless --path . --script tools/list_map_files.gd

const FOLDERS: Array[String] = ["res://assets/world/", "res://assets/surfaces/"]
const MARK: String = "FILE "


func _initialize() -> void:
	await process_frame
	var maps: GDScript = load("res://maps/game_maps.gd")
	if not OS.get_cmdline_user_args().is_empty():
		_list(maps.create(OS.get_cmdline_user_args()[0]))
		quit()
		return
	var text: String = "class_name MapFiles\n## Made by tools/list_map_files.gd. Do not edit by hand.\n\n" \
			+ "const OF: Dictionary[StringName, Array] = {\n"
	for id: StringName in maps.ids():
		# A process of its own, because maps share files that then stay in memory.
		var output: Array = []
		OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
				"--script", "tools/list_map_files.gd", "--", id], output)
		text += "\t&\"%s\": [\n" % id
		for line: String in (output[0] as String).split("\n"):
			if line.begins_with(MARK):
				text += "\t\t\"%s\",\n" % line.trim_prefix(MARK).strip_edges()
		text += "\t],\n"
	FileAccess.open("res://maps/map_files.gd", FileAccess.WRITE).store_string(text + "}\n")
	quit()


func _list(map: Node3D) -> void:
	var before: Array[String] = _cached()
	root.add_child(map)
	var files: Array[String] = _cached().filter(func(file: String) -> bool: return not before.has(file))
	for node: Node in map.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh:
			mesh = node.multimesh.mesh
		var file: String = mesh.resource_path.get_slice("::", 0) if mesh else ""
		if file.ends_with(".glb") and not files.has(file) and not before.has(file):
			files.append(file)
	for file: String in files:
		print(MARK, file)


func _cached() -> Array[String]:
	var found: Array[String] = []
	for folder: String in FOLDERS:
		for file: String in ResourceLoader.list_directory(folder):
			if ResourceLoader.has_cached(folder + file):
				found.append(folder + file)
	return found
