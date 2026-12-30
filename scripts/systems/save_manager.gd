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
## 12: adds the playtime and where the player is.
## 13: adds ruins and what is explored.
## 14: adds which gatherables a game doesn't have.
## 15: adds how long splitters wait between items, which gets its default where it
## is read, and Beacons.
## 16: adds what was made in the last ten minutes.
## 17: adds the size and seed of the world, and only holds explored chunks and
## gatherables that new games have or lack.
## 18: adds which script made the world. Generated ones only hold searched ruins.
## 19: adds the markers on the map.
## 20: adds the weather. 21: adds the story.
## 22: adds the workers.
## 23: adds enemies and damage.
## 24: adds the props the player dismantled. The worlds of older games have none.
## 25: adds what the player wears, and whether there are weight and wear.
## 26: adds radiation and injuries, and worlds with dangerous places.
## 27: adds vehicles. Older saves get wrecks at the edge of the explored land.
## 28: adds cargo trucks, garages, loading docks and automatic trucks.
## 29: adds how long the player is still well fed, and what workers have left of
## a meal. Missing ones are 0 where they are read. Also adds filter splitters and
## sensors.
const VERSION := 29
## The world of every game before version 17. Never changes, unlike that of new
## games.
const VERSION_16_WORLD: Dictionary[String, float] = {"width": 128.0, "height": 128.0, "seed": 68.0}
## What made every world before version 18: WorldData.HANDMADE.
const VERSION_17_GENERATOR := 1.0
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
	var contents: Dictionary = {}
	var error: Error = _read(path, contents)
	if error != OK:
		return error
	return OK if simulation.load_dictionary(contents) else ERR_FILE_CORRUPT


## What the menus show about a save, without loading all of it.
static func read_summary(path: String) -> SaveSlots.Summary:
	var summary := SaveSlots.Summary.new()
	var contents: Dictionary = {}
	if _read(path, contents) != OK:
		return summary
	if not JsonValues.is_whole_number(contents.get("clock")) or not JsonValues.is_whole_number(contents.get("playtime")):
		return summary
	var clock := DayClock.new(load("res://data/survival.tres"))
	clock.ticks = int(contents["clock"])
	summary.day = clock.get_day()
	summary.playtime = contents["playtime"]
	summary.is_readable = true
	return summary


## Fills `contents` with what is in a file, converted to the current version.
static func _read(path: String, contents: Dictionary) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return ERR_FILE_CORRUPT
	contents.merge(json.data)
	var version: Variant = contents.get("version")
	if not JsonValues.is_whole_number(version):
		return ERR_FILE_CORRUPT
	if version < 1 or version > VERSION:
		return ERR_FILE_UNRECOGNIZED
	_upgrade(contents, int(version))
	return OK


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
	if version < 12:
		# Not exact, because time can pass faster than normal.
		var ticks: Variant = contents.get("clock")
		contents["playtime"] = floorf(ticks / Simulation.TICKS_PER_SECOND) if ticks is float else 0.0
		contents["player_position"] = null
	if version < 13:
		# Simulation finds places for the ruins, and works out what was explored.
		contents["ruins"] = []
		contents["explored"] = null
	if version < 14:
		# Simulation leaves out new ones where something is in the way.
		contents["missing_gatherables"] = null
	if version < 16:
		contents["production"] = null
	if version < 17:
		# Simulation still reads the list of missing gatherables.
		contents["world"] = VERSION_16_WORLD.duplicate()
		if contents.get("explored") is String:
			contents["explored"] = _split_explored(contents["explored"])
	if version < 18 and contents.get("world") is Dictionary:
		contents["world"]["generator"] = VERSION_17_GENERATOR
	if version < 19:
		contents["markers"] = []
	if version < 20:
		# Games that started without weather stay without it.
		contents["weather"] = null
	if version < 21:
		# Simulation works it out from what the player has done.
		contents["story"] = null
	if version < 22:
		# Simulation lets them come from the next morning on.
		contents["workers"] = null
	if version < 23:
		# Games that started without enemies stay peaceful.
		contents["combat"] = null
	if version < 24:
		contents["removed_props"] = []
	if version < 25:
		# Games that started without weight and wear stay without them.
		contents["gear"] = null
	if version < 26:
		contents["ailments"] = null
	if version < 27:
		# Simulation puts wrecks where the player is about to go.
		contents["vehicles"] = null
	elif version < 28 and contents.get("vehicles") is Dictionary:
		# Simulation adds their wrecks. Worlds without vehicles stay without.
		contents["added_vehicles"] = ["truck"] if contents["vehicles"].get("all") not in [null, []] else []


## Version 16 had one text for the whole map, with one bit per tile. Returns false
## for invalid ones, which Exploration then rejects. Null would be a missing one.
static func _split_explored(saved: Variant) -> Variant:
	var width := int(VERSION_16_WORLD["width"])
	var bits: PackedByteArray = JsonValues.read_base64(saved)
	if bits.size() != width * int(VERSION_16_WORLD["height"]) / 8:
		return false
	var chunks: Dictionary[Vector2i, PackedByteArray] = {}
	for index: int in bits.size() * 8:
		if (bits[index / 8] >> (index % 8)) & 1 == 1:
			var tile := Vector2i(index % width, index / width)
			var chunk: Vector2i = Grid.tile_to_chunk(tile)
			if not chunks.has(chunk):
				chunks[chunk] = PackedByteArray()
				chunks[chunk].resize(Exploration.TILES_PER_CHUNK / 8)
			var place: int = Grid.get_index_in_chunk(tile)
			chunks[chunk][place / 8] |= 1 << (place % 8)
	var entries: Array[Dictionary] = []
	for chunk: Vector2i in chunks:
		entries.append({"x": float(chunk.x), "y": float(chunk.y), "tiles": Marshalls.raw_to_base64(chunks[chunk])})
	return entries


static func _get_full_needs() -> Dictionary:
	var needs: Dictionary = {}
	for need: String in Survival.NAMES.values():
		needs[need] = float(Survival.FULL)
	return needs
