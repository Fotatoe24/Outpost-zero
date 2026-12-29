class_name SaveSlots
extends RefCounted
## The save files: numbered slots, which the player fills, and the autosave.


## What the menus show about a save.
class Summary:
	var is_readable: bool = false
	var day: int = 1
	var playtime: float = 0.0

	func get_text() -> String:
		if not is_readable:
			return "Can't be read"
		var minutes: int = int(playtime) / 60
		if minutes < 60:
			return "Day %d, %d min" % [day, minutes]
		return "Day %d, %d h %d min" % [day, minutes / 60, minutes % 60]


## The slot number of the autosave.
const AUTOSAVE := 0
## Slot that gets the save from when there was only one.
const IMPORT_SLOT := 1
const OLD_FILE := "buildings.json"
const OLD_FILE_BACKUP := "buildings_imported.json"

## Tests use another one, so that they never touch the player's saves.
static var folder: String = "user://"


static func get_settings() -> SaveSettings:
	return load("res://data/saves.tres")


## All slots, the autosave first.
static func get_all() -> Array[int]:
	var slots: Array[int] = [AUTOSAVE]
	for slot: int in get_settings().slot_count:
		slots.append(slot + 1)
	return slots


static func get_file_path(slot: int) -> String:
	return folder.path_join("autosave.json" if slot == AUTOSAVE else "slot_%d.json" % slot)


static func get_slot_name(slot: int) -> String:
	return "Autosave" if slot == AUTOSAVE else "Slot %d" % slot


static func is_used(slot: int) -> bool:
	return FileAccess.file_exists(get_file_path(slot))


## Null if the slot is empty.
static func get_summary(slot: int) -> Summary:
	return SaveManager.read_summary(get_file_path(slot)) if is_used(slot) else null


## The readable save written last, or -1 if there is none.
static func get_newest() -> int:
	var newest: int = -1
	var newest_time: int = -1
	for slot: int in get_all():
		var time: int = FileAccess.get_modified_time(get_file_path(slot)) if is_used(slot) else 0
		if is_used(slot) and time > newest_time and get_summary(slot).is_readable:
			newest = slot
			newest_time = time
	return newest


## Moves the only save of earlier versions into the first slot, unless that is
## in use or the save can't be read. A copy of it stays.
static func import_old_save() -> void:
	var old_path: String = folder.path_join(OLD_FILE)
	if is_used(IMPORT_SLOT) or not FileAccess.file_exists(old_path):
		return
	if not SaveManager.read_summary(old_path).is_readable:
		return
	if DirAccess.copy_absolute(old_path, get_file_path(IMPORT_SLOT)) == OK:
		DirAccess.rename_absolute(old_path, folder.path_join(OLD_FILE_BACKUP))
