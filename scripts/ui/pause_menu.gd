class_name PauseMenu
extends Control
## Esc pauses the game and opens this, unless there is something else to close.
## F6 and F9 open the lists of saves directly.

@export var runner: SimulationRunner
@export var building_manager: BuildingManager
@export var placer: BuildingPlacer
@export var build_bar: BuildBar
@export var autosaver: Autosaver
## What Esc closes first.
@export var panels: Array[Control] = []

## Whether closing the list of saves goes back to the game.
var _is_list_only: bool = false

@onready var _menu: Control = %Menu
@onready var _slots: SaveSlotsPanel = %SaveSlotsPanel
@onready var _settings: SettingsPanel = %SettingsPanel
@onready var _confirm: ConfirmPanel = %ConfirmPanel


func _ready() -> void:
	(%Resume as Button).pressed.connect(resume)
	(%Save as Button).pressed.connect(_slots.open.bind(true))
	(%Load as Button).pressed.connect(_slots.open.bind(false))
	_settings.simulation = runner.simulation
	(%Settings as Button).pressed.connect(_settings.open)
	(%MainMenu as Button).pressed.connect(leave)
	_slots.slot_chosen.connect(_on_slot_chosen)
	_slots.closed.connect(_on_slots_closed)
	hide()


## This is the last node of the interface, so it gets every key first, while
## what the key will close is still open.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu"):
		if visible:
			resume()
		elif placer.is_active() or panels.any(func(panel: Control) -> bool: return panel.visible):
			return
		else:
			pause()
		get_viewport().set_input_as_handled()
	elif not visible and (event.is_action_pressed("save_game") or event.is_action_pressed("load_game")):
		pause()
		_is_list_only = true
		_menu.hide()
		_slots.open(event.is_action_pressed("save_game"))
		get_viewport().set_input_as_handled()


func pause() -> void:
	_is_list_only = false
	_menu.show()
	show()
	get_tree().paused = true


func resume() -> void:
	hide()
	get_tree().paused = false


func _on_slot_chosen(slot: int) -> void:
	if not _slots.is_saving:
		_confirm.ask("Load this game?\nWhat you did since the last save is lost.", "Load", _load_from.bind(slot))
	elif SaveSlots.is_used(slot):
		_confirm.ask(
			"Overwrite %s?\n%s" % [SaveSlots.get_slot_name(slot), SaveSlots.get_summary(slot).get_text()],
			"Overwrite", _save_to.bind(slot)
		)
	else:
		_save_to(slot)


func _save_to(slot: int) -> void:
	var error: Error = SaveManager.save_game(runner.simulation, SaveSlots.get_file_path(slot))
	if error != OK:
		_slots.refresh("Save failed: %s" % error_string(error))
		return
	_slots.refresh("Saved to %s" % SaveSlots.get_slot_name(slot).to_lower())


func _load_from(slot: int) -> void:
	var error: Error = building_manager.load_game(SaveSlots.get_file_path(slot))
	if error != OK:
		_slots.refresh("Load failed: %s" % error_string(error))
		return
	placer.cancel()
	autosaver.restart()
	_slots.hide()
	resume()
	build_bar.show_status("Loaded %s" % SaveSlots.get_slot_name(slot).to_lower())


func _on_slots_closed() -> void:
	if _is_list_only:
		resume()


## Saves and opens the main menu.
func leave() -> void:
	var error: Error = autosaver.save()
	if error == OK:
		_open_main_menu()
	else:
		pause()
		_confirm.ask("The autosave failed: %s.\nLeave anyway?" % error_string(error), "Leave", _open_main_menu)


func _open_main_menu() -> void:
	get_tree().paused = false
	var menu: Node = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	MainMenu.switch_scene(runner.get_parent(), menu)
