class_name Autosaver
extends Node
## Saves the game every few minutes and when the window is closed.

@export var runner: SimulationRunner
@export var build_bar: BuildBar

## Turned on by the main menu. Tests and scenes started on their own must not
## replace the player's autosave.
var is_enabled: bool = false

var _timer := Timer.new()


## The timer stops while the game is paused.
func _ready() -> void:
	_timer.timeout.connect(_on_timeout)
	add_child(_timer)
	restart()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


## Call after another game was loaded.
func restart() -> void:
	_timer.start(SaveSlots.get_settings().autosave_seconds)


func save() -> Error:
	if not is_enabled:
		return OK
	return SaveManager.save_game(runner.simulation, SaveSlots.get_file_path(SaveSlots.AUTOSAVE))


func _on_timeout() -> void:
	if is_enabled:
		var error: Error = save()
		build_bar.show_status("Autosaved" if error == OK else "Autosave failed: %s" % error_string(error))
