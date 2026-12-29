class_name GameSounds
extends Node
## Plays a sound for everything that happens in the game.

@export var runner: SimulationRunner
@export var placer: BuildingPlacer
@export var build_bar: BuildBar
@export var survival_panel: SurvivalPanel

var _players: Dictionary[StringName, SoundPlayer] = {}


func _ready() -> void:
	ClickSound.add_to(get_tree())
	for definition: SoundDefinition in SoundCatalog.get_all():
		_players[definition.id] = SoundPlayer.new(definition)
		add_child(_players[definition.id])
	var simulation: Simulation = runner.simulation
	placer.placed.connect(play.bind(&"build_place"))
	placer.removed.connect(play.bind(&"build_remove"))
	build_bar.refused.connect(play.bind(&"error"))
	survival_panel.warned.connect(play.bind(&"warning"))
	simulation.item_gathered.connect(play.bind(&"gather").unbind(1))
	simulation.ruin_searched.connect(_on_ruin_searched)
	simulation.item_consumed.connect(play.bind(&"eat_drink").unbind(1))
	simulation.player_died.connect(play.bind(&"death").unbind(2))
	simulation.progress.completed.connect(play.bind(&"objective_done").unbind(1))
	simulation.research.finished.connect(play.bind(&"research_done").unbind(1))


func _on_ruin_searched(
	_ruin: RuinData.Ruin, _items: Dictionary[StringName, int], technology: TechnologyDefinition
) -> void:
	play(&"gather" if technology == null else &"research_done")


func play(id: StringName) -> void:
	_players[id].trigger()
