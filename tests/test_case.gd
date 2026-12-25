class_name TestCase
extends RefCounted

var tree: SceneTree
var failures: PackedStringArray = []


func check(condition: bool, what: String) -> void:
	if not condition:
		failures.append(what)


func equal(actual: Variant, expected: Variant, what: String) -> void:
	check(actual == expected, "%s: got %s, expected %s" % [what, actual, expected])


## Wait until the condition holds. Records a failure on timeout.
func until(condition: Callable, what: String, seconds: float = 5.0) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await tree.process_frame
	failures.append("timed out: " + what)
	return false


func after_each() -> void:
	pass
