extends TestCase

const LINK: String = "nearfire://join/2/24570/192.168.10.244"


func test_round_trip_at_every_size() -> void:
	for length: int in [1, 14, 15, 26, 40, 60, 80, 100, 106]:
		var text: String = "aZ9:/".repeat(30).left(length)
		equal(QrDecoder.read_still(QrEncoder.image(text)), text, "%d characters" % length)
	check(QrEncoder.image("x".repeat(107)) == null, "too long is refused")
	await tree.process_frame


func test_damage_is_repaired() -> void:
	var image: Image = QrEncoder.image(LINK, 10)
	image.fill_rect(Rect2i(190, 150, 45, 45), Color.BLACK) # a stain on the data
	equal(QrDecoder.read_still(image), LINK, "stained code")


func test_every_direction_and_live_frames() -> void:
	var image: Image = QrEncoder.image(LINK, 8)
	for turn: int in 4:
		equal(QrDecoder.read_still(image), LINK, "turned %d" % (turn * 90))
		image.rotate_90(CLOCKWISE)
	var frame: Image = Image.create_empty(1280, 720, false, Image.FORMAT_L8)
	frame.fill(Color(0.45, 0.45, 0.45))
	frame.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(500, 200))
	var start: int = Time.get_ticks_msec()
	for attempt: int in 4:
		equal(QrDecoder.read_frame(frame, attempt), LINK, "frame attempt %d" % attempt)
	print("     one camera frame takes %d ms" % ((Time.get_ticks_msec() - start) / 4))


func test_pictures_without_a_code() -> void:
	var noise: Image = Image.create_empty(500, 400, false, Image.FORMAT_L8)
	seed(5)
	for y: int in 400:
		for x: int in 500:
			noise.set_pixel(x, y, Color.from_hsv(0.0, 0.0, randf()))
	equal(QrDecoder.read_still(noise), "", "noise")
	noise.fill(Color.BLACK)
	equal(QrDecoder.read_still(noise), "", "black")
	equal(QrDecoder.read_still(Image.create_empty(1, 1, false, Image.FORMAT_L8)), "", "one pixel")
	await tree.process_frame


func test_links() -> void:
	var link: JoinLink = JoinLink.parse(JoinLink.build(["10.0.0.5", "192.168.43.1"]))
	equal(link.port, NetConfig.GAME_PORT, "port")
	equal(link.protocol, NetConfig.PROTOCOL, "protocol")
	equal(link.ordered_for(["192.168.43.77"]), PackedStringArray(["192.168.43.1", "10.0.0.5"]),
			"own network first")
	equal(JoinLink.build([]), "", "no network, no link")
	for bad: String in ["", "https://example.com", "nearfire://join/", "nearfire://join/2/24570/8.8.8.8",
			"nearfire://join/2/80/10.0.0.1", "nearfire://join/2/24570/",
			"nearfire://join/x/24570/10.0.0.1", "nearfire://join/2/24570/10.0.0.1/more",
			"nearfire://join/2/24570/10.0.0.1,10.0.0.2,10.0.0.3,10.0.0.4"]:
		check(JoinLink.parse(bad) == null, "refuses '%s'" % bad)
	await tree.process_frame
