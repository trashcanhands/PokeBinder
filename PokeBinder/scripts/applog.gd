extends RefCounted


static func log_path() -> String:
	if OS.has_feature("editor"):
		return "res://logs/app.log"
	return "user://app.log"


static func write(msg: String) -> void:
	print(msg)
	var p := log_path()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
	var f: FileAccess = null
	if FileAccess.file_exists(p):
		f = FileAccess.open(p, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return
	f.store_line("[%s] %s" % [Time.get_datetime_string_from_system(), msg])
	f.close()
