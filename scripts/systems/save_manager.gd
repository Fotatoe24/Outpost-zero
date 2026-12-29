class_name SaveManager
extends RefCounted
## Reads and writes versioned JSON save files.

## Increase when the format changes, and convert older versions in load_buildings.
const VERSION := 1


static func save_buildings(data: BuildingData, path: String) -> Error:
	var contents: Dictionary = data.to_dictionary()
	contents["version"] = VERSION
	# Writing to a second file first keeps the old save intact if this fails.
	var temporary_path: String = path + ".tmp"
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(contents, "\t", false))
	var error: Error = file.get_error()
	file.close()
	if error != OK:
		return error
	return DirAccess.rename_absolute(temporary_path, path)


## On any error, `data` is left unchanged.
static func load_buildings(data: BuildingData, path: String) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return ERR_FILE_CORRUPT
	var contents: Dictionary = json.data
	var version: Variant = contents.get("version")
	if not version is float:
		return ERR_FILE_CORRUPT
	if version != VERSION:
		return ERR_FILE_UNRECOGNIZED
	return OK if data.load_dictionary(contents) else ERR_FILE_CORRUPT
