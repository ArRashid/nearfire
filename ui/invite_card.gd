class_name InviteCard
extends PanelContainer
## Shown beside the host's lobby: a QR code to scan, and a button to send it anywhere.

signal message(text: String)

const PICTURE_SIZE: Vector2i = Vector2i(900, 1100)

var _code: TextureRect = _make_code_view()
var _share: Button
var _box: BoxContainer = BoxContainer.new()
var _addresses: PackedStringArray = []


func _ready() -> void:
	add_child(_box)
	_box.add_theme_constant_override("separation", 14)
	_box.add_child(_code)
	var column: MenuScreen = MenuScreen.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_child(column)
	lie_down(false)
	var hint: Label = column.add_label("Friends tap Join, then Scan QR.")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_share = column.add_button("Share QR", share, true)
	Net.roster_changed.connect(refresh)
	refresh()


## With the button beside the code, to leave more height for the lobby on an upright screen.
func lie_down(flat: bool) -> void:
	_box.vertical = not flat
	_code.custom_minimum_size = Vector2.ONE * (300.0 if flat else 340.0)


func refresh() -> void:
	visible = Net.state == Net.State.LOBBY and Net.is_host()
	var addresses: PackedStringArray = LanScanner.local_addresses()
	if not visible or addresses == _addresses and _code.texture:
		return
	_addresses = addresses
	var link: String = JoinLink.build(addresses)
	_share.disabled = link.is_empty()
	_code.texture = ImageTexture.create_from_image(QrEncoder.image(link)) if link else null


func share() -> void:
	_share.disabled = true
	var picture: Image = await draw_picture()
	_share.disabled = false
	var text: String = "Join my Nearfire match! Connect to the same Wi-Fi, open Nearfire, " \
			+ "tap Join nearby > Scan QR > From gallery. IP: %s" % " or ".join(_addresses)
	var error: String = QrDevice.share_image(picture, text) if picture else "Sharing failed."
	if error:
		message.emit(error)


## The shared picture explains itself, because some apps drop the text.
func draw_picture() -> Image:
	var stage: SubViewport = SubViewport.new()
	stage.size = PICTURE_SIZE
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var paper: ColorRect = ColorRect.new()
	paper.color = Color.WHITE
	paper.size = PICTURE_SIZE
	stage.add_child(paper)
	var column: VBoxContainer = VBoxContainer.new()
	column.theme = UiTheme.get_theme()
	column.position = Vector2(40.0, 40.0)
	column.size = Vector2(PICTURE_SIZE) - Vector2(80.0, 80.0)
	paper.add_child(column)
	_add_line(column, "NEARFIRE", 64, &"TitleLabel")
	_add_line(column, "%s's game" % Settings.player_name, 38)
	var code: TextureRect = _make_code_view()
	code.texture = _code.texture
	code.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(code)
	_add_line(column, "Same Wi-Fi, then Join nearby > Scan QR", 32)
	_add_line(column, "IP: %s" % "  or  ".join(_addresses), 30)
	add_child(stage)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture: Image = stage.get_texture().get_image()
	stage.queue_free()
	if picture:
		picture.convert(Image.FORMAT_RGB8)
	return picture


func _add_line(column: VBoxContainer, text: String, font_size: int, variation: StringName = &"") -> void:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", UiTheme.INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)


static func _make_code_view() -> TextureRect:
	var view: TextureRect = TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return view
