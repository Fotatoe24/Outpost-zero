extends SceneTree
## Checks that the amounts shown in the factory overview equal the sum of all
## machines, using cycles counted here rather than the game's own history.

const WINDOW_TICKS := 600

var _failures: int = 0
var _simulation: Simulation
var _overview: FactoryOverview
## Machine ID -> tick numbers at which it completed a cycle.
var _completed: Dictionary[int, Array] = {}
var _ticks: int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var main: Node = (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var runner: SimulationRunner = main.get_node("SimulationRunner")
	runner.set_physics_process(false)
	_simulation = runner.simulation
	_overview = main.get_node("Interface/FactoryOverview")

	# One smelter fed by a belt, one with only 9 ore, and one with nothing.
	_place(&"generator", Vector2i(61, 63))
	_place(&"drill", Vector2i(57, 61))
	_place(&"conveyor", Vector2i(59, 61))
	_place(&"conveyor", Vector2i(60, 61))
	_place(&"smelter", Vector2i(61, 61))
	_place(&"smelter", Vector2i(66, 60))
	var limited: int = _place(&"smelter", Vector2i(64, 65))
	var coal_drill: int = _place(&"drill", Vector2i(65, 56))
	_simulation.machines[1].input.add(&"coal", 20)
	_simulation.machines[limited].input.add(&"iron_ore", 9)

	_advance(250)
	_check("while still measuring")
	_advance(1040)
	_check("after a smelter ran out of ore")
	_simulation.remove_building(limited)
	_check("right after removing a smelter")
	_simulation.remove_building(coal_drill)
	_advance(300)
	_check("30 seconds later")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_simulation.to_dictionary()))
	_expect(_simulation.load_dictionary(saved), "save loads")
	_check("right after loading")
	_advance(1000)
	_check("after running on")

	print("%d failures" % _failures)
	quit(_failures)


func _place(id: StringName, tile: Vector2i) -> int:
	return _simulation.buildings.place(BuildingCatalog.find(id), tile, 0).id


func _advance(ticks: int) -> void:
	for index: int in ticks:
		var before: Dictionary[int, int] = {}
		for id: int in _simulation.machines:
			before[id] = _simulation.machines[id].progress
		_simulation.tick()
		_ticks += 1
		for id: int in before:
			if _simulation.machines[id].progress < before[id]:
				_completed.get_or_add(id, []).append(_ticks)


func _check(moment: String) -> void:
	_overview._refresh()
	for item: ItemDefinition in Diagnostics.get_machine_items():
		var made: int = 0
		var used: int = 0
		for id: int in _simulation.machines:
			var machine: MachineState = _simulation.machines[id]
			var cycles: int = 0
			for tick: int in _completed.get(id, []):
				cycles += int(tick > _ticks - WINDOW_TICKS)
			made += cycles * machine.produces.get(item.id, 0)
			used += cycles * machine.consumes.get(item.id, 0)
		var shown: Array = _overview._item_labels[item.id]
		var expected: String = "%d/min made, %d/min used" % [made, used]
		var actual: String = "%s made, %s used" % [shown[0].text, shown[1].text]
		_expect(actual == expected, "%s, %s: shows %s, machines sum to %s" % [moment, item.id, actual, expected])


func _expect(condition: bool, description: String) -> void:
	print("%s  %s" % ["PASS" if condition else "FAIL", description])
	if not condition:
		_failures += 1
