extends SceneTree
## Runs tests/test_*.gd. Exits 1 on a failed check or any engine error.
## All:  godot --headless --path . --script tests/run_tests.gd
## One:  godot --headless --path . --script tests/run_tests.gd -- test_net
## Files use different ports, so they can run in parallel processes.

class ErrorCatcher extends Logger:
	var errors: PackedStringArray = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors.append("%s (%s:%d)" % [rationale if rationale else code, file, line])


func _initialize() -> void:
	var catcher: ErrorCatcher = ErrorCatcher.new()
	OS.add_logger(catcher)
	await process_frame
	root.get_node("Settings").file = "user://test_%d.cfg" % OS.get_process_id()
	var only: PackedStringArray = OS.get_cmdline_user_args()
	var passed: int = 0
	var failed: int = 0
	for file: String in DirAccess.get_files_at("res://tests"):
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd":
			continue
		if not only.is_empty() and not only.has(file.get_basename()):
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			failed += 1
			print("FAIL %s does not load: %s" % [file, catcher.errors])
			continue
		for method: Dictionary in script.get_script_method_list():
			if not (method["name"] as String).begins_with("test_"):
				continue
			catcher.errors.clear()
			var test: TestCase = script.new()
			test.tree = self
			await test.call(method["name"])
			await test.after_each()
			var problems: PackedStringArray = test.failures + catcher.errors
			if problems.is_empty():
				passed += 1
			else:
				failed += 1
			print("%s %s.%s %s" % ["ok  " if problems.is_empty() else "FAIL", file.get_basename(),
					method["name"], "\n     ".join(problems)])
	print("Results: %d passed, %d failed" % [passed, failed])
	var saved: String = root.get_node("Settings").file
	for file: String in [saved, saved.get_basename() + "_controls.json"]:
		DirAccess.remove_absolute(file)
	OS.remove_logger(catcher)
	await create_timer(0.5).timeout
	quit(1 if failed > 0 or passed == 0 else 0)
