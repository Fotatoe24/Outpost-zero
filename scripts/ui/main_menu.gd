class_name MainMenu
extends Control
## The first screen. Starts the game scene, new or from a save.

const GAME_SCENE := "res://scenes/world/main.tscn"

@onready var _continue: Button = %Continue
@onready var _load: Button = %Load
@onready var _continue_text: Label = %ContinueText
@onready var _message: Label = %Message
@onready var _slots: SaveSlotsPanel = %SaveSlotsPanel
@onready var _settings: SettingsPanel = %SettingsPanel
@onready var _confirm: ConfirmPanel = %ConfirmPanel
@onready var _new_game: NewGamePanel = %NewGamePanel


func _ready() -> void:
	GameSettings.load_and_apply()
	SaveSlots.import_old_save()
	ClickSound.add_to(get_tree())
	_continue.pressed.connect(func() -> void: start(SaveSlots.get_newest()))
	(%NewGame as Button).pressed.connect(_new_game.open)
	_load.pressed.connect(_slots.open.bind(false))
	(%Settings as Button).pressed.connect(_settings.open)
	(%Credits as Button).pressed.connect((%CreditsPanel as CreditsPanel).open)
	(%Version as Label).text = "Version %s" % ProjectSettings.get_setting("application/config/version")
	(%Quit as Button).pressed.connect(func() -> void: get_tree().quit())
	_slots.slot_chosen.connect(start)
	_new_game.chosen.connect(_ask_for_new_game)
	var newest: int = SaveSlots.get_newest()
	_continue.disabled = newest < 0
	_load.disabled = newest < 0
	if newest >= 0:
		_continue_text.text = "%s: %s" % [SaveSlots.get_slot_name(newest), SaveSlots.get_summary(newest).get_text()]


## Replaces this menu with a saved game. If it can't be loaded, says so and stays.
func start(slot: int) -> void:
	var game: Node = (load(GAME_SCENE) as PackedScene).instantiate()
	var simulation: Simulation = (game.get_node("SimulationRunner") as SimulationRunner).simulation
	var error: Error = SaveManager.load_game(simulation, SaveSlots.get_file_path(slot))
	if error != OK:
		game.free()
		_message.text = "Load failed: %s" % error_string(error)
		_slots.hide()
		return
	_open(game)


func start_new(
	world_seed: int, has_weather: bool, has_workers: bool, difficulty: StringName, has_weight: bool, has_wear: bool
) -> void:
	var world: GeneratedWorld = GeneratedWorld.create(world_seed)
	var game: Node = create_game(world, has_weather, has_workers, difficulty, has_weight, has_wear)
	(game.get_node("OpeningScreen") as OpeningScreen).is_wanted = true
	_open(game)


## The game scene with a new game in a world.
static func create_game(
	world: WorldData, has_weather: bool = false, has_workers: bool = false, difficulty: StringName = &"peaceful",
	has_weight: bool = false, has_wear: bool = false
) -> Node:
	var game: Node = (load(GAME_SCENE) as PackedScene).instantiate()
	var simulation := Simulation.new(world)
	if has_weather:
		simulation.turn_on_weather()
	if has_workers:
		simulation.workers.turn_on()
	if world is GeneratedWorld:
		simulation.vehicles.add_wrecks(world as GeneratedWorld)
	simulation.combat.set_difficulty(difficulty)
	simulation.gear.has_weight = has_weight
	simulation.gear.has_wear = has_wear
	(game.get_node("SimulationRunner") as SimulationRunner).simulation = simulation
	_move_player(game)
	return game


## Shows a scene instead of another one.
static func switch_scene(from: Node, to: Node) -> void:
	var tree: SceneTree = from.get_tree()
	tree.root.add_child(to)
	tree.current_scene = to
	from.queue_free()


## Before the scene is ready, so that it doesn't show other chunks first.
static func _move_player(game: Node) -> void:
	var simulation: Simulation = (game.get_node("SimulationRunner") as SimulationRunner).simulation
	(game.get_node("Entities/Player") as Player).position = Grid.grid_to_screen(simulation.player_position)


func _open(game: Node) -> void:
	_move_player(game)
	(game.get_node("Autosaver") as Autosaver).is_enabled = true
	switch_scene(self, game)
	(game.get_node("BuildingManager") as BuildingManager).place_player()


func _ask_for_new_game(
	world_seed: int, has_weather: bool, has_workers: bool, difficulty: StringName, has_weight: bool, has_wear: bool
) -> void:
	var autosave: SaveSlots.Summary = SaveSlots.get_summary(SaveSlots.AUTOSAVE)
	if autosave == null:
		start_new(world_seed, has_weather, has_workers, difficulty, has_weight, has_wear)
		return
	_confirm.ask(
		"The new game will replace the autosave (%s).\nSaves in slots are kept." % autosave.get_text(),
		"Start new game", start_new.bind(world_seed, has_weather, has_workers, difficulty, has_weight, has_wear)
	)
