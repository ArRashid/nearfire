class_name QrDevice
extends RefCounted
## The phone's own picture picker and share sheet, called without a plugin.
## Desktop gets a file dialog and the file manager instead, which also helps testing.

const SHARE_FILE: String = "user://share/nearfire-join.png"
const MAX_BYTES: int = 60 * 1024 * 1024
const FILTER: String = "*.png,*.jpg,*.jpeg,*.webp;Images;image/png,image/jpeg,image/webp"
## Fixed Android value: the receiving app may read the shared file.
const GRANT_READ: int = 1


## Calls done(image, error). Both are empty when the person cancels.
static func pick_image(done: Callable) -> void:
	pick_file("Choose a QR code picture", FILTER, OS.SYSTEM_DIR_PICTURES,
		func(path: String, error: String) -> void:
			if error:
				done.call(null, "The gallery could not be opened.")
			else:
				_finish_pick(path, done))


## Calls done(path, error). Both are empty when the person cancels.
static func pick_file(title: String, filter: String, start_in: OS.SystemDir, done: Callable) -> void:
	var folder: String = "" if OS.has_feature("android") else OS.get_system_dir(start_in)
	var on_closed: Callable = func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
		var path: String = paths[0] if ok and not paths.is_empty() else ""
		# Deferred, because the system may answer from another thread.
		done.call_deferred(path, "")
	var error: Error = DisplayServer.file_dialog_show(title, folder, "",
			false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, [filter], on_closed)
	if error != OK:
		done.call("", "The file picker could not be opened.")


static func _finish_pick(path: String, done: Callable) -> void:
	if path.is_empty():
		done.call(null, "")
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		done.call(null, "That picture could not be opened.")
		return
	var image: Image = decode_image(file.get_buffer(file.get_length()))
	done.call(image, "" if image else "That picture type is not supported. Use PNG, JPG or WebP.")


## Goes by content, because Android's addresses have no file extension.
static func decode_image(bytes: PackedByteArray) -> Image:
	var image: Image = Image.new()
	var error: Error = ERR_FILE_UNRECOGNIZED
	if bytes.size() > 12:
		if bytes.slice(0, 4) == PackedByteArray([0x89, 0x50, 0x4E, 0x47]):
			error = image.load_png_from_buffer(bytes)
		elif bytes[0] == 0xFF and bytes[1] == 0xD8:
			error = image.load_jpg_from_buffer(bytes)
		elif bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
			error = image.load_webp_from_buffer(bytes)
	return image if error == OK and not image.is_empty() else null


## Opens the share sheet. Returns an error text, or nothing when it worked.
static func share_image(image: Image, message: String) -> String:
	DirAccess.make_dir_recursive_absolute(SHARE_FILE.get_base_dir())
	if image.save_png(SHARE_FILE) != OK:
		return "The QR code could not be saved."
	var error: String = share_file(SHARE_FILE, "image/png", message, "Share join code")
	return error + " Take a screenshot of the QR code instead." if error else ""


static func share_file(file: String, mime: String, message: String, title: String) -> String:
	var path: String = ProjectSettings.globalize_path(file)
	if not OS.has_feature("android"):
		OS.shell_show_in_file_manager(path)
		return ""
	return _share_on_android(path, mime, message, title)


## Opens a file with the app that Android has for it. Returns an error text, or nothing.
static func open_file(file: String, mime: String) -> String:
	var path: String = ProjectSettings.globalize_path(file)
	if not OS.has_feature("android"):
		OS.shell_show_in_file_manager(path)
		return ""
	const FAILED: String = "The file could not be opened."
	var uri: Variant = _android_address(path)
	if uri == null:
		return FAILED
	var intent: Variant = JavaClassWrapper.wrap("android.content.Intent").Intent("android.intent.action.VIEW")
	intent.setDataAndType(uri, mime)
	intent.addFlags(GRANT_READ)
	Engine.get_singleton("AndroidRuntime").getActivity().startActivity(intent)
	return FAILED if JavaClassWrapper.get_exception() else ""


## An address other apps may read, or null.
static func _android_address(path: String) -> Variant:
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	var file_class: Variant = JavaClassWrapper.wrap("java.io.File")
	var provider: Variant = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	if runtime == null or runtime.getActivity() == null or file_class == null or provider == null:
		return null
	var activity: Variant = runtime.getActivity()
	# Godot's export template declares this provider for the app's own files.
	var authority: String = str(activity.getPackageName()) + ".fileprovider"
	var uri: Variant = provider.getUriForFile(activity, authority, file_class.File(path))
	return null if JavaClassWrapper.get_exception() else uri


static func _share_on_android(path: String, mime: String, message: String,
		title: String) -> String:
	const FAILED: String = "Sharing did not open."
	var uri: Variant = _android_address(path)
	if uri == null:
		return FAILED
	var intent_class: Variant = JavaClassWrapper.wrap("android.content.Intent")
	var intent: Variant = intent_class.Intent("android.intent.action.SEND")
	intent.setType(mime)
	intent.putExtra("android.intent.extra.STREAM", uri)
	intent.putExtra("android.intent.extra.TEXT", message)
	intent.addFlags(GRANT_READ)
	Engine.get_singleton("AndroidRuntime").getActivity().startActivity(intent_class.createChooser(intent, title))
	return FAILED if JavaClassWrapper.get_exception() else ""
