class_name Updater
extends Node
## Finds the newest release on GitHub, downloads it when the player asks, checks it and hands it
## to Android. Android asks the player once more, and only takes an app signed with the same key.
## Only in builds with the feature "updater": F-Droid updates its apps by itself.

signal changed

enum State { IDLE, CHECKING, CURRENT, AVAILABLE, DOWNLOADING, TESTING, READY, FAILED }

const FOLDER: String = "user://update"
const DAY: int = 24 * 60 * 60
const CHUNK: int = 4 * 1024 * 1024
const NAME: String = "User-Agent: Nearfire"

var state: State = State.IDLE
var release: ReleaseInfo
## What went wrong, in words for the player.
var problem: String = ""

var _by_hand: bool = false
var _question: HTTPRequest = HTTPRequest.new()
var _download: HTTPRequest


static func is_offered() -> bool:
	return OS.has_feature("updater")


static func own_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version"))


func _ready() -> void:
	_question.timeout = 15.0
	_question.body_size_limit = 1024 * 1024
	_question.request_completed.connect(_on_answer)
	add_child(_question)
	remove_old_files()


## Once a day, if the player wants it.
func check_if_due() -> void:
	var now: int = int(Time.get_unix_time_from_system())
	if is_offered() and Settings.look_for_updates and state == State.IDLE \
			and absi(now - Settings.last_update_check) > DAY:
		check(false)


## By hand also tells about problems. Without internet the game stays quiet otherwise.
func check(by_hand: bool) -> void:
	if state in [State.CHECKING, State.DOWNLOADING, State.TESTING]:
		return
	_by_hand = by_hand
	_set_state(State.CHECKING)
	if _question.request(ReleaseInfo.api_address(), [NAME, "Accept: application/vnd.github+json"]) != OK:
		_fail("GitHub cannot be reached.")


func _on_answer(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("GitHub cannot be reached. Is this phone online?")
		return
	take_answer(code, body.get_string_from_utf8())


func take_answer(code: int, text: String) -> void:
	if code == 403 or code == 429:
		_fail("GitHub is busy. Try again in an hour.")
		return
	if code != 200 and code != 404: # 404: nothing was released yet.
		_fail("GitHub gave no useful answer (%d)." % code)
		return
	Settings.last_update_check = int(Time.get_unix_time_from_system())
	Settings.save()
	release = ReleaseInfo.parse(text) if code == 200 else null
	if release == null or not release.is_newer_than(own_version()):
		_set_state(State.CURRENT)
	elif FileAccess.file_exists(file_path()) and FileAccess.get_size(file_path()) == release.size:
		test_file() # Downloaded before; perhaps Android closed the game during the installation.
	else:
		_set_state(State.AVAILABLE)


## Only for a release that was accepted: its version holds nothing but numbers and dots.
func file_path() -> String:
	return "%s/Nearfire-%s.apk" % [FOLDER, release.version]


## Android reads the file after the player said yes, and may close this game before that. So a
## start of the game must never delete an update that is not installed yet.
static func remove_old_files() -> void:
	for file: String in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		var found: ReleaseInfo = ReleaseInfo.new()
		found.version = file.trim_prefix("Nearfire-").trim_suffix(".apk")
		if not found.is_newer_than(own_version()):
			DirAccess.remove_absolute(FOLDER + "/" + file)


func download() -> void:
	if state != State.AVAILABLE and (state != State.FAILED or release == null):
		return
	_remove_file()
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_download = HTTPRequest.new()
	_download.use_threads = true
	_download.download_file = file_path()
	_download.body_size_limit = release.size
	_download.request_completed.connect(_on_downloaded)
	add_child(_download)
	_set_state(State.DOWNLOADING)
	if _download.request(release.url, [NAME]) != OK:
		_end_download()
		_fail("The download did not start.")


## From 0 to 1.
func progress() -> float:
	return clampf(float(_download.get_downloaded_bytes()) / release.size, 0.0, 1.0) if _download else 0.0


func cancel() -> void:
	if state == State.DOWNLOADING:
		_download.cancel_request()
		_end_download()
		_remove_file()
		_set_state(State.AVAILABLE)


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_end_download()
	if result == HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN or result == HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
		_fail("There is not enough free space on this phone.")
	elif result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("The download stopped. Try again.")
	else:
		test_file()


## Compares the file with the fingerprint on GitHub, a piece per frame so the menu keeps moving.
func test_file() -> void:
	_set_state(State.TESTING)
	var file: FileAccess = FileAccess.open(file_path(), FileAccess.READ)
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	while file and file.get_position() < file.get_length():
		hashing.update(file.get_buffer(CHUNK))
		await get_tree().process_frame
	var good: bool = file != null and file.get_length() == release.size and hashing.finish().hex_encode() == release.sha256
	file = null # Closed, so that it can be deleted.
	if not good:
		_remove_file()
		_fail("The file arrived damaged. Try again.")
		return
	_set_state(State.READY)


## Android takes over from here.
func install() -> void:
	if state != State.READY:
		return
	if not FileAccess.file_exists(file_path()):
		_fail("The file is gone. Download it again.")
		return
	problem = QrDevice.open_file(file_path(), "application/vnd.android.package-archive")
	changed.emit()


func _fail(text: String) -> void:
	problem = text
	_set_state(State.FAILED if _by_hand or release else State.IDLE)


func _set_state(new_state: State) -> void:
	state = new_state
	if state != State.FAILED:
		problem = ""
	changed.emit()


func _end_download() -> void:
	if _download:
		_download.queue_free()
		_download = null


func _remove_file() -> void:
	if FileAccess.file_exists(file_path()):
		DirAccess.remove_absolute(file_path())
