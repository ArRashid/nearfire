extends TestCase
## The updater: which releases it accepts, which it offers, and that it notices damaged files.

const HASH: String = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" # Of "abc".


func _answer(version: String = "9.1.0", change: Dictionary = {}, file_change: Dictionary = {}) -> String:
	var file: Dictionary = {"name": "Nearfire-%s.apk" % version, "size": 3, "digest": "sha256:" + HASH,
			"browser_download_url": "https://github.com/%s/releases/download/v%s/Nearfire-%s.apk"
			% [ReleaseInfo.REPOSITORY, version, version]}
	file.merge(file_change, true)
	var data: Dictionary = {"tag_name": "v" + version, "draft": false, "prerelease": false, "body": "News",
			"assets": [{"name": "notes.txt"}, file]}
	data.merge(change, true)
	return JSON.stringify(data)


func test_reads_a_release() -> void:
	var info: ReleaseInfo = ReleaseInfo.parse(_answer())
	equal(info.version, "9.1.0", "version")
	equal(info.size, 3, "size")
	equal(info.sha256, HASH, "fingerprint")


func test_refuses_anything_else() -> void:
	for text: String in ["", "[]", "{}", "null", "<html>", _answer("9.1"), _answer("x.y.z"), _answer("9.1.0", {"prerelease": true}),
			_answer("9.1.0", {"draft": true}), _answer("9.1.0", {"assets": []}), _answer("9.1.0", {"assets": 5}),
			_answer("9.1.0", {}, {"browser_download_url": "https://example.com/Nearfire-9.1.0.apk"}),
			_answer("9.1.0", {}, {"browser_download_url": "http://github.com/x"}), _answer("9.1.0", {}, {"digest": null}),
			_answer("9.1.0", {}, {"digest": "sha256:12"}), _answer("9.1.0", {}, {"size": 0}),
			_answer("9.1.0", {}, {"size": 99999999999}), _answer("9.1.0", {}, {"name": "other.apk"})]:
		check(ReleaseInfo.parse(text) == null, "refuses " + text.left(200))


func test_compares_versions_as_numbers() -> void:
	var info: ReleaseInfo = ReleaseInfo.new()
	for row: Array in [["0.12.1", "0.12.0", true], ["0.12.0", "0.12.0", false], ["0.9.9", "0.12.0", false],
			["1.0.0", "0.99.99", true], ["0.12.10", "0.12.9", true], ["1.0.0", "", false]]:
		info.version = row[0]
		equal(info.is_newer_than(row[1]), row[2], "%s after %s" % [row[0], row[1]])


func test_offers_only_newer_versions() -> void:
	var updater: Updater = Flow.updater
	updater.take_answer(200, _answer(Updater.own_version()))
	equal(updater.state, Updater.State.CURRENT, "same version")
	updater.take_answer(404, "")
	equal(updater.state, Updater.State.CURRENT, "no release yet")
	updater.take_answer(200, _answer())
	equal(updater.state, Updater.State.AVAILABLE, "newer version")
	tree.change_scene_to_file(Flow.MENU)
	await until(func() -> bool: return tree.current_scene is Menu, "menu opens")
	var home: ScreenHome = (tree.current_scene as Menu).screens[&"home"]
	check(home._update.visible and home._update.text.contains("9.1.0"), "home shows it")
	updater.install()
	equal(updater.state, Updater.State.AVAILABLE, "nothing to install yet")


func test_notices_a_damaged_file() -> void:
	var updater: Updater = Flow.updater
	updater.take_answer(200, _answer())
	DirAccess.make_dir_recursive_absolute(Updater.FOLDER)
	for text: String in ["abc", "abd", "abcd"]:
		FileAccess.open(updater.file_path(), FileAccess.WRITE).store_string(text)
		await updater.test_file()
		equal(updater.state, Updater.State.READY if text == "abc" else Updater.State.FAILED, text)
		equal(FileAccess.file_exists(updater.file_path()), text == "abc", "keeps only a good file")


## Android may close the game while it installs, and the game may start again before that is done.
func test_a_restart_keeps_the_downloaded_update() -> void:
	DirAccess.make_dir_recursive_absolute(Updater.FOLDER)
	for file: String in ["Nearfire-9.1.0.apk", "Nearfire-0.1.0.apk", "Nearfire-%s.apk" % Updater.own_version(), "nearfire.apk"]:
		FileAccess.open(Updater.FOLDER + "/" + file, FileAccess.WRITE).store_string("abc")
	var restarted: Updater = Updater.new()
	tree.root.add_child(restarted)
	equal(DirAccess.get_files_at(Updater.FOLDER), PackedStringArray(["Nearfire-9.1.0.apk"]), "only the newer one stays")
	restarted.take_answer(200, _answer())
	Flow.updater.take_answer(200, _answer())
	tree.change_scene_to_file(Flow.MENU)
	await until(func() -> bool: return tree.current_scene is Menu, "menu opens")
	await until(func() -> bool: return Flow.updater.state == Updater.State.READY, "the game itself too")
	var screen: ScreenUpdate = (tree.current_scene as Menu).screens[&"update"]
	screen._refresh()
	check(screen._browser.visible and not screen._main.disabled, "both ways are offered")
	await until(func() -> bool: return restarted.state == Updater.State.READY, "ready without another download")
	FileAccess.open(restarted.file_path(), FileAccess.WRITE).store_string("a")
	restarted.take_answer(200, _answer())
	equal(restarted.state, Updater.State.AVAILABLE, "half a download is offered again")
	DirAccess.remove_absolute(restarted.file_path())
	restarted.queue_free()


## F-Droid demands a version without its own updates, and finds new versions in the presets.
func test_export_presets_fit_their_stores() -> void:
	var presets: ConfigFile = ConfigFile.new()
	equal(presets.load("res://export_presets.cfg"), OK, "presets")
	for row: Array in [["preset.0", "GitHub", true], ["preset.1", "F-Droid", false]]:
		equal(presets.get_value(row[0], "name"), row[1], "order")
		equal(str(presets.get_value(row[0], "custom_features")).contains("updater"), row[2], row[1] + " updater")
		var options: String = row[0] + ".options"
		equal(str(presets.get_value(options, "permissions/custom_permissions", "")).contains("REQUEST_INSTALL_PACKAGES"),
				row[2], row[1] + " permission")
		equal(presets.get_value(options, "permissions/wake_lock"), true, row[1] + " may keep the Wi-Fi awake")
		equal(presets.get_value(options, "version/name"), Updater.own_version(), row[1] + " version")
		equal(presets.get_value(options, "version/code"), presets.get_value("preset.0.options", "version/code"), "same code")
	check(not Updater.is_offered(), "off without the feature")
