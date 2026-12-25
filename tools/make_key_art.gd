extends SceneTree
## Takes the picture behind the loading screen: Iron Valley at dusk. Saves assets/brand/key_art.jpg.
## Usage: godot --path . --script tools/make_key_art.gd

const SIZE: Vector2i = Vector2i(1920, 864)
const FROM: Vector3 = Vector3(39.5, 0.0, 13.2)
const TO: Vector3 = Vector3(22.0, 6.2, 12.4)


func _initialize() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	settings.file = "user://key_art.cfg"
	settings.quality = 2
	root.mode = Window.MODE_WINDOWED
	root.size = SIZE
	root.msaa_3d = Viewport.MSAA_4X
	var map: Node3D = load("res://maps/game_maps.gd").create(&"valley")
	map.mood = &"dusk"
	root.add_child(map)
	root.scaling_3d_scale = 2.0
	var sun: DirectionalLight3D = map.find_children("*", "DirectionalLight3D", true, false)[0]
	sun.rotation_degrees = Vector3(-13.0, -60.0, 0.0)
	sun.directional_shadow_max_distance = 80.0
	map.environment.sky_rotation.y = deg_to_rad(315.0)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 40.0
	root.add_child(camera)
	camera.look_at_from_position(map.on_ground(FROM) + Vector3.UP * 1.25, TO)
	camera.make_current()
	var soldier: Node3D = load("res://player/soldier_model.gd").new(load("res://player/player_look.gd").for_slot(0))
	map.add_child(soldier)
	soldier.set_weapon(0)
	var ahead: Vector3 = (camera.basis * Vector3.FORWARD * Vector3(1.0, 0.0, 1.0)).normalized()
	soldier.position = map.on_ground(camera.position + ahead * 4.3 + ahead.cross(Vector3.UP) * 1.75)
	soldier.rotation.y = atan2(-ahead.x, -ahead.z) + 0.55
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://assets/brand/key_art.jpg", 0.93)
	quit()
