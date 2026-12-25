extends SceneTree
## Prints animation names, bones and model sizes. Usage:
## godot --headless --path . --script tools/inspect_assets.gd

func _initialize() -> void:
	for dir: String in ["res://assets/soldiers", "res://assets/arms", "res://assets/world"]:
		for file: String in DirAccess.get_files_at(dir):
			if not file.ends_with(".glb"):
				continue
			var root: Node3D = (load(dir.path_join(file)) as PackedScene).instantiate()
			var box: AABB = AABB()
			for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				box = box.merge(mesh.transform * mesh.get_aabb())
			print("%s pos=%.2v size=%.2v" % [file, box.position, box.size])
			for player: AnimationPlayer in root.find_children("*", "AnimationPlayer", true, false):
				print("  anims: ", ", ".join(player.get_animation_list()))
			for skeleton: Skeleton3D in root.find_children("*", "Skeleton3D", true, false):
				var bones: PackedStringArray = []
				for i: int in skeleton.get_bone_count():
					bones.append(skeleton.get_bone_name(i))
				print("  bones: ", ", ".join(bones))
			root.free()
	quit()
