class_name EditorHistory
extends RefCounted
## Undo and redo for one layout slot. Every finished change is saved at once.

const LIMIT: int = 60

var _store: ControlStore
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _current: Dictionary


func _init(store: ControlStore) -> void:
	_store = store
	restart()


## Other slots have their own content, so steps do not carry over.
func restart() -> void:
	_undo.clear()
	_redo.clear()
	_current = _store.slot_data()


## Call after a change is finished. Does nothing when nothing changed.
func commit() -> void:
	var now: Dictionary = _store.slot_data()
	if now == _current:
		return
	_undo.append(_current)
	if _undo.size() > LIMIT:
		_undo.pop_front()
	_redo.clear()
	_current = now
	_store.save()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	commit()
	_step(_undo, _redo)


func redo() -> void:
	_step(_redo, _undo)


func _step(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty():
		return
	to.append(_current)
	_current = from.pop_back()
	_store.set_slot_data(_current)
	_store.save()
