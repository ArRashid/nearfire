extends SceneTree
## Makes the white control icons and the gun pictures in assets/touch.
## Usage: godot --path . --script tools/make_icons.gd -- <folder with the downloaded pictures>
## The folder holds the buttons (PNG) and icons (SVG) named like the results; assets/CREDITS.md has
## their sources. Without it only the pictures of the game's own models are made.

const OUT: String = "res://assets/touch/%s.png"
const SIZE: Vector2i = Vector2i(192, 192)
const STAGE: int = 1024
const FROM_BUTTONS: Array[String] = ["fire", "reload", "sprint", "prone", "jump", "crouch"]
const FROM_DRAWINGS: Array[String] = ["grenade", "hand", "bag", "breath", "medkit"]
## The glyph of a downloaded button ends here, its ring starts. Part of the picture's width.
const RING: float = 0.29


func _initialize() -> void:
	await process_frame
	var folder: String = "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	if folder:
		for icon: String in FROM_BUTTONS:
			_save(_fit(_glyph(Image.load_from_file("%s/%s.png" % [folder, icon]), RING), SIZE), "icon_" + icon)
		for icon: String in FROM_DRAWINGS:
			var drawing: Image = Image.new()
			drawing.load_svg_from_string(FileAccess.get_file_as_string("%s/%s.svg" % [folder, icon]), 1.0)
			_save(_fit(_glyph(drawing, 1.0), SIZE), "icon_" + icon)
		_stick(folder + "/stick_pad.png", "stick_pad", 384)
		_stick(folder + "/stick_nub.png", "stick_nub", 192)
	# By path, because names of classes are not known this early in a script.
	var weapons: GDScript = load("res://match/weapon.gd")
	for gun: int in 4:
		_save(_fit(await _render(weapons.of(gun).make_model()), Vector2i(384, 144)), "gun_%d" % gun)
	var both: Image = _empty(SIZE)
	_put(both, _fit(await _render(weapons.of(0).make_model()), Vector2i(192, 92)), Vector2i(0, 4))
	_put(both, _fit(await _render(weapons.of(1).make_model()), Vector2i(116, 84)), Vector2i(38, 104))
	_save(both, "icon_weapons")
	var scope: Image = await _render(weapons.SCOPE_MODEL.instantiate())
	scope.resize(scope.get_width(), int(scope.get_height() * 1.5)) # Bolder, to be clear on a small button.
	_save(_fit(scope, SIZE), "icon_scope")
	await _shoulder()
	_view()
	quit()


## The view past the shoulder: a back on the left, a crosshair on the right.
func _shoulder() -> void:
	var model: Node3D = load("res://player/soldier_model.gd").new()
	root.add_child(model)
	for i: int in 40:
		model.animate(Vector3.ZERO, true, 0)
		await process_frame
	root.remove_child(model)
	model.rotation.y = PI / 2.0 # The camera of the stage looks along -X.
	var back: Image = await _render(model)
	back = back.get_region(Rect2i(0, 0, back.get_width(), int(back.get_height() * 0.42)))
	var result: Image = _empty(SIZE)
	back.resize(int(back.get_width() * 156.0 / back.get_height()), 156, Image.INTERPOLATE_LANCZOS)
	_put(result, back, Vector2i(0, SIZE.y - 156))
	for bar: Rect2i in [Rect2i(148, 8, 11, 28), Rect2i(148, 56, 11, 28), Rect2i(115, 41, 28, 11), Rect2i(164, 41, 28, 11)]:
		result.fill_rect(bar, Color.WHITE)
	_save(result, "icon_shoulder")


## An eye: it changes what the player sees, not where they shoot.
func _view() -> void:
	var big: Image = _empty(SIZE * 4)
	var middle: Vector2 = Vector2(SIZE) * 2.0
	for y: int in big.get_height():
		for x: int in big.get_width():
			var at: Vector2 = (Vector2(x, y) - middle).abs()
			var from_middle: float = at.length()
			# Two circles overlap in the shape of an eye.
			var lid: float = Vector2(at.x, at.y + 200.0).length()
			var white: bool = lid < 415.0 and (lid > 367.0 or from_middle < 112.0)
			if white and Vector2(x - middle.x - 38.0, y - middle.y + 38.0).length() > 34.0:
				big.set_pixel(x, y, Color.WHITE)
	_save(_fit(big, SIZE), "icon_view")


## White on dark becomes white on nothing. Leaves out all beyond the radius.
func _glyph(picture: Image, radius: float) -> Image:
	picture.convert(Image.FORMAT_RGBA8)
	var result: Image = _empty(picture.get_size())
	var dark: float = 0.12 if radius < 1.0 else 0.0 # The plate behind the glyph of a button.
	for y: int in picture.get_height():
		for x: int in picture.get_width():
			var from_middle: Vector2 = Vector2(x + 0.5, y + 0.5) / Vector2(picture.get_size()) - Vector2.ONE / 2.0
			var color: Color = picture.get_pixel(x, y)
			var light: float = clampf(inverse_lerp(dark, 0.95, color.get_luminance() * color.a), 0.0, 1.0)
			if from_middle.length() < radius and light > 0.0:
				result.set_pixel(x, y, Color(1.0, 1.0, 1.0, light))
	return result


func _stick(path: String, file: String, width: int) -> void:
	var picture: Image = Image.load_from_file(path)
	picture.convert(Image.FORMAT_RGBA8)
	picture = picture.get_region(picture.get_used_rect())
	picture.resize(width, width, Image.INTERPOLATE_LANCZOS)
	picture.save_png(OUT % file)


## The biggest size that fits, in the middle.
func _fit(picture: Image, area: Vector2i) -> Image:
	picture = picture.get_region(picture.get_used_rect())
	var share: float = minf(area.x * 0.96 / picture.get_width(), area.y * 0.96 / picture.get_height())
	picture.resize(int(picture.get_width() * share), int(picture.get_height() * share), Image.INTERPOLATE_LANCZOS)
	var result: Image = _empty(area)
	_put(result, picture, (area - picture.get_size()) / 2)
	return result


func _empty(area: Vector2i) -> Image:
	return Image.create_empty(area.x, area.y, false, Image.FORMAT_RGBA8)


func _put(onto: Image, picture: Image, at: Vector2i) -> void:
	onto.blend_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), at)


## Pure white everywhere: making it smaller leaves grey edges, which show as a dark rim.
func _save(picture: Image, file: String) -> void:
	for y: int in picture.get_height():
		for x: int in picture.get_width():
			picture.set_pixel(x, y, Color(1.0, 1.0, 1.0, picture.get_pixel(x, y).a))
	picture.save_png(OUT % file)


## The white shape of a model from its side, cut to its edges.
func _render(model: Node3D) -> Image:
	var stage: SubViewport = SubViewport.new()
	stage.size = Vector2i.ONE * STAGE
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	stage.add_child(model)
	var white: StandardMaterial3D = StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = white
		mesh.lod_bias = 100.0
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.0
	camera.position = Vector3(5.0, 0.6, 0.0)
	camera.rotation.y = PI / 2.0
	stage.add_child(camera)
	# Twice: first to find the model, then to fill the picture with it.
	var area: Rect2i = (await _photo(stage)).get_used_rect()
	var meters: float = camera.size / STAGE
	var middle: Vector2 = (Vector2(area.get_center()) - Vector2.ONE * STAGE / 2.0) * meters
	camera.position += Vector3(0.0, -middle.y, -middle.x)
	camera.size = maxi(area.size.x, area.size.y) * meters * 1.15
	var picture: Image = await _photo(stage)
	picture.convert(Image.FORMAT_RGBA8)
	stage.free()
	return picture.get_region(picture.get_used_rect())


func _photo(stage: SubViewport) -> Image:
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	return stage.get_texture().get_image()
