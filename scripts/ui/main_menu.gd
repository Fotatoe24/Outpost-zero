class_name MainMenu
extends Control
## The first screen. Starts the game scene, new or from a save.

const GAME_SCENE := "res://scenes/world/main.tscn"
## None: start a new game.
const NEW_GAME := -1

@onready var _continue: Button = %Continue
@onready var _load: Button = %Load
@onready var _continue_text: Label = %ContinueText
@onready var _message: Label = %Message
@onready var _slots: SaveSlotsPanel = %SaveSlotsPanel
@onready var _settings: SettingsPanel = %SettingsPanel
@onready var _confirm: ConfirmPanel = %ConfirmPanel


func _ready() -> void:
	GameSettings.load_and_apply()
	SaveSlots.import_old_save()
	ClickSound.add_to(get_tree())
	_continue.pressed.connect(func() -> void: start(SaveSlots.get_newest()))
	(%NewGame as Button).pressed.connect(_ask_for_new_game)
	_load.pressed.connect(_slots.open.bind(false))
	(%Settings as Button).pressed.connect(_settings.open)
	(%Quit as Button).pressed.connect(func() -> void: get_tree().quit())
	_slots.slot_chosen.connect(start)
	var newest: int = SaveSlots.get_newest()
	_continue.disabled = newest < 0
	_load.disabled = newest < 0
	if newest >= 0:
		_continue_text.text = "%s: %s" % [SaveSlots.get_slot_name(newest), SaveSlots.get_summary(newest).get_text()]


## Replaces this menu with the game. If the save can't be loaded, says so and
## stays.
func start(slot: int) -> void:
	var game: Node = (load(GAME_SCENE) as PackedScene).instantiate()
	if slot != NEW_GAME:
		var simulation: Simulation = (game.get_node("SimulationRunner") as SimulationRunner).simulation
		var error: Error = SaveManager.load_game(simulation, SaveSlots.get_file_path(slot))
		if error != OK:
			game.free()
			_message.text = "Load failed: %s" % error_string(error)
			_slots.hide()
			return
	(game.get_node("Autosaver") as Autosaver).is_enabled = true
	switch_scene(self, game)
	(game.get_node("BuildingManager") as BuildingManager).place_player()


## Shows a scene instead of another one.
static func switch_scene(from: Node, to: Node) -> void:
	var tree: SceneTree = from.get_tree()
	tree.root.add_child(to)
	tree.current_scene = to
	from.queue_free()


func _ask_for_new_game() -> void:
	var autosave: SaveSlots.Summary = SaveSlots.get_summary(SaveSlots.AUTOSAVE)
	if autosave == null:
		start(NEW_GAME)
		return
	_confirm.ask(
		"The new game will replace the autosave (%s).\nSaves in slots are kept." % autosave.get_text(),
		"Start new game", start.bind(NEW_GAME)
	)
