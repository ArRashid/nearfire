class_name ReleaseInfo
extends RefCounted
## One release on GitHub. The answer comes from the internet, so parse() accepts only what
## tools/build_release.ps1 publishes.

## Where the game lives. A fork changes this line, and its players get the updates of the fork.
const REPOSITORY: String = "ArRashid/nearfire"
const MAX_SIZE: int = 600 * 1024 * 1024
const MAX_NOTES: int = 1500

var version: String = ""
var notes: String = ""
var url: String = ""
var size: int = 0
var sha256: String = ""


static func api_address() -> String:
	return "https://api.github.com/repos/%s/releases/latest" % REPOSITORY


## Returns null when this is not a release with one complete app file.
static func parse(text: String) -> ReleaseInfo:
	var json: JSON = JSON.new() # Unlike parse_string, it does not report bad text as an error.
	if json.parse(text) != OK or not json.data is Dictionary:
		return null
	var data: Dictionary = json.data
	var info: ReleaseInfo = ReleaseInfo.new()
	info.version = str(data.get("tag_name", "")).trim_prefix("v")
	if numbers_of(info.version).is_empty() or data.get("draft") != false or data.get("prerelease") != false:
		return null
	info.notes = str(data.get("body", "")).left(MAX_NOTES)
	var files: Variant = data.get("assets")
	if not files is Array:
		return null
	var wanted: String = "Nearfire-%s.apk" % info.version
	for file: Variant in files:
		if file is Dictionary and file.get("name") == wanted:
			info.url = str(file.get("browser_download_url", ""))
			info.size = int(str(file.get("size", 0)))
			info.sha256 = str(file.get("digest", "")).trim_prefix("sha256:").to_lower()
	var home: String = "https://github.com/%s/releases/download/" % REPOSITORY
	if not info.url.to_lower().begins_with(home.to_lower()) or info.size <= 0 or info.size > MAX_SIZE \
			or info.sha256.length() != 64 or not info.sha256.is_valid_hex_number():
		return null
	return info


## 0.12.1 becomes [0, 12, 1]. Anything else gives nothing.
static func numbers_of(text: String) -> PackedInt32Array:
	var parts: PackedStringArray = text.split(".")
	var numbers: PackedInt32Array = []
	for part: String in parts:
		if part.is_empty() or part.length() > 6 or not part.is_valid_int() or part[0] in ["-", "+"]:
			return []
		numbers.append(int(part))
	return numbers if numbers.size() == 3 else PackedInt32Array()


func is_newer_than(other: String) -> bool:
	var mine: PackedInt32Array = numbers_of(version)
	var theirs: PackedInt32Array = numbers_of(other)
	if mine.is_empty() or theirs.is_empty():
		return false
	for i: int in 3:
		if mine[i] != theirs[i]:
			return mine[i] > theirs[i]
	return false
