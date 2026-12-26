@tool
extends EditorPlugin

## Some game scripts read sound, font and model files with FileAccess / DirAccess. Godot exports only the
## imported copy of those files, so without this the exported game loses them.

class RawFiles extends EditorExportPlugin:
	## Folders whose audio and font files are copied as they are.
	var raw_folders: PackedStringArray = ["res://Music", "res://songs", "res://sounds", "res://fonts", "res://assets"]
	var raw_extensions: PackedStringArray = ["mp3", "ogg", "wav", "ttf", "otf"]
	## Single files that are also read directly.
	var raw_files: PackedStringArray = ["res://assets/ui/infinity_track_3d.glb"]
	## Model files found by file name (reactor boss).
	var model_folder := "res://assets/enemies/"
	var model_prefixes: PackedStringArray = ["surge", "redspaceman"]

	func _get_name() -> String:
		return "ExportRawFiles"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		for folder in raw_folders:
			_add_folder(folder)
		for file in raw_files:
			_add(file)
		for file in DirAccess.get_files_at(model_folder):
			var lower := file.to_lower()
			for prefix in model_prefixes:
				if lower.begins_with(prefix) and lower.get_extension() in ["glb", "gltf"]:
					_add(model_folder + file)

	func _add_folder(folder: String) -> void:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension().to_lower() in raw_extensions:
				_add(folder.path_join(file))
		for sub in DirAccess.get_directories_at(folder):
			_add_folder(folder.path_join(sub))

	func _add(path: String) -> void:
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			add_file(path, bytes, false)

var _raw: RawFiles

func _enter_tree() -> void:
	_raw = RawFiles.new()
	add_export_plugin(_raw)

func _exit_tree() -> void:
	remove_export_plugin(_raw)
	_raw = null
