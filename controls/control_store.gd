class_name ControlStore
extends RefCounted
## The player's saved touch layouts. Each slot holds one layout per screen orientation.
## Saved next to the settings file, in the same format that is shared with friends.

signal changed

const SLOTS: int = 3
const FORMAT: String = "nearfire-controls"
## 2: the sights have the main button, aiming over the shoulder is an extra.
const VERSION: int = 2
const MAX_TEXT: int = 64 * 1024

var active: int = 0
var allow_overlap: bool = false
var snap: bool = true
var vibration: bool = true

## Per slot: null until first used, else [landscape, portrait].
var _slots: Array = []

static var _shared: ControlStore


static func shared() -> ControlStore:
	if _shared == null:
		_shared = ControlStore.new()
		_shared.load_file()
	return _shared


static func path() -> String:
	return Settings.file.get_basename() + "_controls.json"


func layout(portrait: bool) -> ControlLayout:
	return _slots[active][int(portrait)]


## An unused slot starts as a copy of the current one. Returns true in that case.
func use_slot(index: int) -> bool:
	var is_new: bool = _slots[index] == null
	if is_new:
		_slots[index] = _read_slot(slot_data())
	active = index
	save()
	changed.emit()
	return is_new


func use_preset(index: int) -> void:
	_slots[active] = [ControlCatalog.preset(index, false), ControlCatalog.preset(index, true)]
	changed.emit()


func is_left_handed() -> bool:
	return layout(false).is_left_handed()


func set_left_handed(yes: bool) -> void:
	for one: ControlLayout in _slots[active]:
		if one.is_left_handed() != yes:
			one.mirror()
	changed.emit()


func slot_data() -> Dictionary:
	return {"landscape": layout(false).to_dict(), "portrait": layout(true).to_dict()}


func set_slot_data(data: Dictionary) -> void:
	_slots[active] = _read_slot(data)
	changed.emit()


func export_text() -> String:
	var data: Dictionary = {"format": FORMAT, "version": VERSION}
	data.merge(slot_data())
	return JSON.stringify(data)


## Replaces the current layout. Returns an error text, or nothing when it worked.
func import_text(text: String) -> String:
	var data: Variant = _parse(text)
	if data == null:
		return "That is not a Nearfire control layout."
	if ControlItem._number(data.get("version"), 0.0) > VERSION:
		return "This layout is from a newer version of the game."
	if not data.get("landscape") is Dictionary and not data.get("portrait") is Dictionary:
		return "The layout is empty."
	_slots[active] = _read_slot(data, _version_of(data))
	changed.emit()
	return ""


func load_file() -> void:
	_slots.resize(SLOTS)
	_slots.fill(null)
	var text: String = FileAccess.get_file_as_string(path()) if FileAccess.file_exists(path()) else ""
	var data: Variant = _parse(text)
	if data == null:
		if text: # Keep the unreadable file; it may be all somebody has of their layout.
			DirAccess.rename_absolute(path(), path() + ".bad")
		data = {}
	active = clampi(int(ControlItem._number(data.get("active"), 0.0)), 0, SLOTS - 1)
	allow_overlap = data.get("overlap") == true
	snap = data.get("snap") != false
	vibration = data.get("vibration") != false
	var saved: Variant = data.get("slots")
	for i: int in SLOTS:
		if saved is Array and i < saved.size() and saved[i] is Dictionary:
			_slots[i] = _read_slot(saved[i], _version_of(data))
	if _slots[active] == null:
		_slots[active] = _read_slot({})


func save() -> void:
	var saved: Array = _slots.map(func(slot: Variant) -> Variant:
		return {"landscape": slot[0].to_dict(), "portrait": slot[1].to_dict()} if slot else null)
	var text: String = JSON.stringify({"format": FORMAT, "version": VERSION, "active": active,
			"overlap": allow_overlap, "snap": snap, "vibration": vibration, "slots": saved})
	# Write a copy first: a phone that dies while saving must not lose the old layout.
	var file: FileAccess = FileAccess.open(path() + ".tmp", FileAccess.WRITE)
	if file == null or not file.store_string(text):
		push_warning("The control layout was not saved.")
		return
	file.close()
	DirAccess.rename_absolute(path() + ".tmp", path())


static func _parse(text: String) -> Variant:
	if text.is_empty() or text.length() > MAX_TEXT:
		return null
	var json: JSON = JSON.new() # JSON.parse_string would report an engine error on bad text.
	if json.parse(text) != OK or not json.data is Dictionary or json.data.get("format") != FORMAT:
		return null
	return json.data


static func _version_of(data: Dictionary) -> int:
	return int(ControlItem._number(data.get("version"), 1.0))


static func _read_slot(data: Dictionary, version: int = VERSION) -> Array:
	return [ControlLayout.from_data(data.get("landscape"), false, version),
			ControlLayout.from_data(data.get("portrait"), true, version)]
