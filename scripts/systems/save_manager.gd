class_name SaveManager
extends RefCounted
## Reads and writes versioned JSON save files.

## Increase when the format changes, and convert older versions in _upgrade.
## 1: buildings only. 2: adds machine contents and the player's inventory.
## 3: adds items on belts.
## 4: adds the last minute of production history.
## 5: adds gatherables that aren't full, and which buildings were free.
## 6: adds objective progress and which inputs came by conveyor.
## 7: adds the time and the player's needs.
## 8: adds shelter supplies and the time without eating or drinking by hand.
## 9: adds upgrades, machine settings and chosen recipes. Missing ones get their
## defaults where they are read.
## 10: adds research. 11: adds splitters and the charge of batteries.
const VERSION := 11
## What new games started with in version 1, which didn't save it.
const VERSION_1_ITEMS: Dictionary[String, float] = {"coal": 20.0}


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
	_upgrade(contents, int(version))
	return OK if simulation.load_dictionary(contents) else ERR_FILE_CORRUPT


static func _upgrade(contents: Dictionary, version: int) -> void:
	if version < 2:
		contents["machines"] = []
		contents["player_inventory"] = VERSION_1_ITEMS
	if version < 3:
		contents["belts"] = []
	if version < 4:
		contents["second_ticks"] = 0.0
	if version < 5:
		contents["gatherables"] = []
	if version < 6:
		# Simulation works it out from the buildings and items.
		contents["progress"] = null
	if version < 7:
		contents["clock"] = 0.0
		contents["surviving_night"] = false
		contents["survival"] = _get_full_needs()
	if version < 8:
		contents["hands_free_ticks"] = 0.0
		contents["supplied_needs"] = []
	if version < 10:
		# Simulation works it out from what is in use.
		contents["research"] = null
	if version < 11:
		contents["splitters"] = []


static func _get_full_needs() -> Dictionary:
	var needs: Dictionary = {}
	for need: String in Survival.NAMES.values():
		needs[need] = float(Survival.FULL)
	return needs
