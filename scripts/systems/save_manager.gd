class_name SaveManager
extends RefCounted
## Reads and writes versioned JSON save files.

## Increase when the format changes, and convert older versions in _upgrade.
## 1: buildings only. 2: adds machine contents and the player's inventory.
## 3: adds items on belts.
## 4: adds the last minute of production history.
const VERSION := 4


static func save_game(simulation: Simulation, path: String) -> Error:
	var contents: Dictionary = {"version": VERSION}
	contents.merge(simulation.to_dictionary())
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


## On any error, `simulation` is left unchanged.
static func load_game(simulation: Simulation, path: String) -> Error:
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
	if not JsonValues.is_whole_number(version):
		return ERR_FILE_CORRUPT
	if version < 1 or version > VERSION:
		return ERR_FILE_UNRECOGNIZED
	_upgrade(contents, int(version), simulation.player_settings)
	return OK if simulation.load_dictionary(contents) else ERR_FILE_CORRUPT


static func _upgrade(contents: Dictionary, version: int, settings: PlayerSettings) -> void:
	if version < 2:
		var items: Dictionary = {}
		for item_id: StringName in settings.starting_items:
			items[String(item_id)] = float(settings.starting_items[item_id])
		contents["machines"] = []
		contents["player_inventory"] = items
	if version < 3:
		contents["belts"] = []
	if version < 4:
		contents["item_history"] = {"seconds": 0.0, "series": {}, "current": {}}
		contents["second_ticks"] = 0.0
