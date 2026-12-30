extends SceneTree
## Checks tools, clothes and backpacks: how they are made, what they do, how they
## wear down and are repaired, weight, saves, and the gear screen with real clicks.
## In a window, a folder after `--` gets pictures.

const SAVE_PATH := "user://test_gear.json"
const TOOLS: Array[StringName] = [&"axe_scrap", &"axe_iron", &"axe_steel", &"pickaxe_scrap", &"pickaxe_iron", &"pickaxe_steel"]
const CLOTHES: Array[StringName] = [&"patched_coat", &"work_suit"]
const BACKPACKS: Array[StringName] = [&"backpack_small", &"backpack_medium", &"backpack_large"]

var _failures: int = 0
var _main: Node
var _simulation: Simulation


func _initialize() -> void:
	_test_recipes()
	_test_cloth()
	_test_tool_speed()
	_test_dismantling()
	_test_wearing()
	_test_tool_wear()
	_test_warmth()
	_test_harm()
	_test_weight()
	_test_repair()
	_test_saves()
	_test_invalid_saves()
	_test_old_saves()
	_test_objectives()
	_test_palettes()
	await _test_in_game()
	print("%d failures" % _failures)
	quit(_failures)


func _test_recipes() -> void:
	var costs: Dictionary[StringName, Dictionary] = {
		&"axe_scrap": {&"scrap": 5, &"wood": 2}, &"pickaxe_scrap": {&"scrap": 5, &"wood": 2},
		&"axe_iron": {&"iron_ingot": 4, &"wood": 2}, &"pickaxe_iron": {&"iron_ingot": 4, &"wood": 2},
		&"axe_steel": {&"steel": 4, &"wood": 2}, &"pickaxe_steel": {&"steel": 4, &"wood": 2},
		&"patched_coat": {&"cloth": 6}, &"work_suit": {&"cloth": 6, &"steel": 2},
		&"backpack_small": {&"cloth": 4}, &"backpack_medium": {&"cloth": 8, &"mechanical_component": 2},
		&"backpack_large": {&"cloth": 12, &"steel": 4},
	}
	for maker: StringName in [&"workbench", &"assembler"]:
		var simulation := _create()
		simulation.free_building = true
		var machine: MachineState = _place(simulation, maker)
		if maker == &"assembler":
			_place(simulation, &"generator").input.add(&"coal", 20)
		simulation.free_building = false
		var made: int = 0
		for item_id: StringName in costs:
			var recipe: RecipeDefinition = ItemCatalog.find(item_id).gear.recipe
			_expect(recipe.inputs == costs[item_id] and recipe.outputs == {item_id: 1}, "%s needs %s" % [item_id, costs[item_id]])
			simulation.set_recipe(machine, recipe)
			for input: StringName in recipe.inputs:
				simulation.player_inventory.add(input, recipe.inputs[input])
				simulation.insert_items(machine, input, recipe.inputs[input])
			_run_ticks(simulation, 105)
			made += machine.output.get_count(item_id)
			machine.output.clear()
			if machine.input.get_total() > 0:
				_expect(false, "%s: %s uses everything" % [maker, item_id])
		_expect(made == costs.size(), "the %s makes all %d, without research" % [maker, made])


func _test_cloth() -> void:
	for id: StringName in [&"supply_truck", &"stranded_truck", &"house"]:
		var ruin: RuinDefinition = load("res://data/ruins/%s.tres" % id)
		_expect(ruin.items.get(&"cloth", 0) > 0, "%s has %d cloth" % [ruin.display_name, ruin.items.get(&"cloth", 0)])
	for prop: PropDefinition in PropCatalog.get_all():
		var is_wreck: bool = String(prop.id).ends_with("wreck")
		_expect((prop.items.get(&"cloth", 0) > 0) == is_wreck, "%s: %d cloth" % [prop.id, prop.items.get(&"cloth", 0)])
	for item: ItemDefinition in ItemCatalog.get_all():
		_expect(item.weight > 0.0, "%s weighs %s kg" % [item.id, item.weight])


## Items per time, at trees and rocks and on deposits, with and without Hand Tools.
func _test_tool_speed() -> void:
	var expected: Dictionary[StringName, float] = {&"": 1.0, &"scrap": 1.25, &"iron": 1.6, &"steel": 2.0}
	for hand_speed: float in [1.0, 2.0]:
		for tier: StringName in expected:
			for target: StringName in [&"tree", &"rock", &"deposit", &"berry_bush", &"scrap_pile"]:
				var simulation := _create()
				if hand_speed > 1.0:
					simulation.research.mark_researched(TechnologyCatalog.find(&"hand_tools"))
				if not tier.is_empty():
					_give(simulation, StringName("axe_%s" % tier))
					_give(simulation, StringName("pickaxe_%s" % tier))
				_go_to(simulation, target)
				simulation.is_gathering = true
				var speed: float = 0.0
				_run_ticks(simulation, 1)
				speed = simulation.gathering.get_target_speed()
				var helps: bool = target in [&"tree", &"rock", &"deposit"]
				var wanted: float = hand_speed * (expected[tier] if helps else 1.0)
				if not is_equal_approx(speed, wanted):
					_expect(false, "%s with %s: %.2fx, not %.2fx" % [target, tier, speed, wanted])
				if target == &"deposit":
					_run_ticks(simulation, 599)
					var items: int = simulation.player_inventory.get_total()
					_expect(absi(items - roundi(40.0 * wanted)) <= 1, "deposit, %s, hands %dx: %d per minute" % [tier if not tier.is_empty() else &"no tool", hand_speed, items])
	# Only the right tool helps.
	var other := _create()
	_give(other, &"pickaxe_steel")
	_go_to(other, &"tree")
	_run_ticks(other, 1)
	_expect(other.gathering.get_target_speed() == 1.0, "a pickaxe doesn't cut trees faster")


func _test_dismantling() -> void:
	for item_id: StringName in [&"", &"pickaxe_steel"]:
		var simulation := Simulation.new(GeneratedWorld.create(5))
		simulation.gear.has_wear = true
		if not item_id.is_empty():
			_give(simulation, item_id)
		for tile: Vector2i in simulation.world_data.props:
			var wreck: PropData.Prop = simulation.props.get_at(tile)
			if wreck != null and wreck.definition.id == &"car_wreck":
				simulation.player_position = Vector2(tile) + Vector2(-0.5, 0.5)
				break
		simulation.is_gathering = true
		var ticks: int = 0
		while simulation.player_inventory.get_count(&"cloth") == 0 and ticks < 100:
			_run_ticks(simulation, 1)
			ticks += 1
		var expected: int = 60 if item_id.is_empty() else 30
		_expect(absi(ticks - expected) <= 1, "a wreck with %s: %.1f s, and gives cloth" % [item_id if not item_id.is_empty() else &"no tool", ticks / 10.0])
		if not item_id.is_empty():
			_expect(simulation.gear.get_worn(&"pickaxe").uses == 1, "which is one use")


func _test_wearing() -> void:
	var simulation := _create()
	var gear: Gear = simulation.gear
	var inventory: Inventory = simulation.player_inventory
	_expect(not gear.wear(&"axe_iron") and not gear.wear(&"wood"), "only what the player has can be worn")
	inventory.add(&"wood", 1)
	_expect(not gear.wear(&"wood") and inventory.get_count(&"wood") == 1, "and only gear")
	inventory.add(&"axe_scrap", 2)
	inventory.add(&"axe_iron", 1)
	_expect(gear.wear(&"axe_scrap") and inventory.get_count(&"axe_scrap") == 1, "it leaves the inventory")
	_expect(gear.wear(&"axe_iron") and inventory.get_count(&"axe_scrap") == 2 and inventory.get_count(&"axe_iron") == 0, "another one takes its place")
	gear.take_off(&"axe")
	_expect(gear.get_worn(&"axe") == null and inventory.get_count(&"axe_iron") == 1, "and it can be taken off")
	gear.has_wear = true
	gear.wear(&"axe_iron")
	gear.use_tool(&"axe")
	gear.wear(&"axe_scrap")
	_expect(inventory.get_count(&"axe_iron") == 0 and gear.get_kept().size() == 1 and gear.get_kept()[0].uses == 1, "used ones keep their condition")
	gear.wear_kept(gear.get_kept()[0])
	_expect(gear.get_kept().is_empty() and gear.get_worn(&"axe").item.id == &"axe_iron" and gear.get_worn(&"axe").uses == 1, "and can be put on again")
	_expect(inventory.get_count(&"axe_scrap") == 2, "nothing is lost")


func _test_tool_wear() -> void:
	var simulation := _create()
	var gear: Gear = simulation.gear
	gear.has_wear = true
	_give(simulation, &"pickaxe_steel")
	_give(simulation, &"axe_steel")
	_go_to(simulation, &"deposit")
	simulation.is_gathering = true
	_gather_until(simulation, 10)
	_expect(is_equal_approx(gear.get_worn(&"pickaxe").get_condition(), 99.0), "10 items cost 1%%: %.1f%%" % gear.get_worn(&"pickaxe").get_condition())
	_expect(gear.get_worn(&"axe").uses == 0, "of the tool that was used")
	_gather_until(simulation, 999)
	_expect(simulation.gathering.get_target_speed() == 2.0 and gear.is_low(gear.get_worn(&"pickaxe")), "at %.1f%% it still works fully" % gear.get_worn(&"pickaxe").get_condition())
	_gather_until(simulation, 1010)
	_expect(gear.get_worn(&"pickaxe").get_condition() == 0.0 and gear.get_worn(&"pickaxe").uses == 1000, "after 1000 it is at 0%, and stays")
	_expect(simulation.gathering.get_target_speed() == 1.5, "at half strength: %.2fx" % simulation.gathering.get_target_speed())
	gear.has_wear = false
	_expect(simulation.gathering.get_target_speed() == 2.0 and gear.get_repair_cost().is_empty(), "without wear it works fully, and needs no repair")
	var uses: int = gear.get_worn(&"axe").uses
	gear.use_tool(&"axe")
	_expect(gear.get_worn(&"axe").uses == uses, "and nothing wears down")


func _test_warmth() -> void:
	var simulation := _create()
	simulation.gear.has_wear = true
	var ticks: Dictionary[String, int] = {"bare": _count_cold_ticks(simulation)}
	_give(simulation, &"patched_coat")
	ticks["coat"] = _count_cold_ticks(simulation)
	_expect(is_equal_approx(float(ticks["coat"]) / ticks["bare"], 1.5), "warmth lasts %d instead of %d s" % [ticks["coat"] / 10, ticks["bare"] / 10])
	simulation.research.mark_researched(TechnologyCatalog.find(&"field_gear"))
	var both: float = TechnologyCatalog.find(&"field_gear").warmth_time * 1.5
	_expect(is_equal_approx(simulation.survival.warmth_time, both), "on top of Field Gear: %.2fx" % simulation.survival.warmth_time)
	var piece: Gear.Piece = simulation.gear.get_worn(&"body")
	piece.uses = 99
	_hurt(simulation, 10)
	_expect(piece.get_condition() == 0.0 and is_equal_approx(simulation.survival.warmth_time, both / 1.5 * 1.25), "worn out it helps half as much")
	simulation.gear.take_off(&"body")
	_expect(is_equal_approx(simulation.survival.warmth_time, both / 1.5), "and off not at all")


func _test_harm() -> void:
	var losses: Array[float] = []
	for item_id: StringName in [&"", &"work_suit", &"patched_coat"]:
		var simulation := _create()
		simulation.gear.has_wear = true
		if not item_id.is_empty():
			_give(simulation, item_id)
		_hurt(simulation, 100)
		losses.append(100.0 - simulation.survival.get_value(Survival.Need.HEALTH))
		if not item_id.is_empty():
			_expect(is_equal_approx(simulation.gear.get_worn(&"body").get_condition(), 90.0), "%s: 10 hits in 10 s cost 10%%" % item_id)
	_expect(is_equal_approx(losses[0], 20.0) and is_equal_approx(losses[1], 14.0) and is_equal_approx(losses[2], 20.0), "toxic barrels take %s, with a suit %s, with a coat %s" % losses)


func _test_weight() -> void:
	var simulation := _create()
	var gear: Gear = simulation.gear
	simulation.player_inventory.add(&"stone", 1000)
	_expect(simulation.get_walk_speed() == 1.0 and not gear.is_overloaded(), "without weight nothing changes")
	gear.has_weight = true
	_expect(is_equal_approx(simulation.get_walk_speed(), 0.5), "500 of 40 kg: half as fast, never less")
	var capacities: Dictionary[StringName, float] = {&"": 40.0, &"backpack_small": 70.0, &"backpack_medium": 110.0, &"backpack_large": 160.0}
	for item_id: StringName in capacities:
		if not item_id.is_empty():
			_give(simulation, item_id)
		simulation.player_inventory.clear()
		simulation.player_inventory.add(&"stone", int(capacities[item_id] * 2))
		_expect(gear.get_capacity() == capacities[item_id] and simulation.get_walk_speed() == 1.0, "%s: full speed with %d kg" % [item_id if not item_id.is_empty() else &"no backpack", gear.get_weight()])
		simulation.player_inventory.add(&"stone", int(capacities[item_id]))
		_expect(is_equal_approx(simulation.get_walk_speed(), 0.75), "half too much: %.2fx" % simulation.get_walk_speed())
	simulation.player_inventory.add(&"stone", 5000)
	_go_to(simulation, &"tree")
	simulation.is_gathering = true
	_run_ticks(simulation, 25)
	_expect(simulation.player_inventory.get_count(&"wood") == 5 and simulation.player_inventory.get_count(&"stone") == 5480, "too heavy: items still come, and none are lost")
	gear.has_weight = false
	_expect(simulation.get_walk_speed() == 1.0, "it can be switched off")


func _test_repair() -> void:
	var simulation := _create()
	var gear: Gear = simulation.gear
	var inventory: Inventory = simulation.player_inventory
	gear.has_wear = true
	simulation.free_building = true
	var bench: MachineState = _place(simulation, &"workbench")
	simulation.free_building = false
	for item_id: StringName in [&"axe_iron", &"pickaxe_steel", &"work_suit", &"backpack_large"]:
		_give(simulation, item_id)
	simulation.player_position = Vector2(bench.building.tile) + Vector2(1.5, 0.5)
	_expect(gear.get_repair_cost().is_empty() and not simulation.repair_gear(), "new gear needs no repair")
	gear.get_worn(&"axe").uses = 1
	_expect(gear.get_repair_cost() == {&"iron_ingot": 1, &"wood": 1}, "parts of items are rounded up: %s" % gear.get_repair_cost())
	gear.get_worn(&"axe").uses = 1000
	_expect(gear.get_repair_cost() == {&"iron_ingot": 2, &"wood": 1}, "from 0%%, half of it: %s" % gear.get_repair_cost())
	gear.get_worn(&"axe").uses = 500
	gear.get_worn(&"pickaxe").uses = 500
	gear.get_worn(&"body").uses = 100
	_expect(gear.get_repair_cost() == {&"iron_ingot": 1, &"wood": 1, &"steel": 2, &"cloth": 3}, "everything together: %s" % gear.get_repair_cost())
	inventory.add(&"iron_ingot", 5)
	inventory.add(&"wood", 5)
	inventory.add(&"steel", 5)
	inventory.add(&"cloth", 2)
	_expect(not simulation.repair_gear() and inventory.get_total() == 17, "without enough cloth it takes nothing")
	inventory.add(&"cloth", 1)
	simulation.player_position += Vector2(4.0, 0.0)
	_expect(not simulation.repair_gear(), "only near a Workbench")
	simulation.player_position -= Vector2(4.0, 0.0)
	simulation.combat.damage_building(bench.building, 1000)
	_expect(not simulation.repair_gear(), "that isn't broken")
	simulation.combat.repair_building(bench.building, 1000)
	_expect(simulation.repair_gear() and inventory.to_dictionary() == {"iron_ingot": 4, "wood": 4, "steel": 3}, "then all at once: %s left" % inventory.to_dictionary())
	_expect(Gear.SLOTS.all(func(slot: StringName) -> bool: return gear.get_worn(slot).get_condition() == 100.0), "everything is as good as new")


func _test_saves() -> void:
	var simulation := _create()
	var gear: Gear = simulation.gear
	gear.has_weight = true
	gear.has_wear = true
	for item_id: StringName in [&"axe_iron", &"patched_coat", &"backpack_medium"]:
		_give(simulation, item_id)
	gear.get_worn(&"axe").uses = 321
	gear.get_worn(&"body").uses = 50
	_give(simulation, &"axe_steel")
	_hurt(simulation, 7)
	simulation.player_inventory.add(&"stone", 300)
	simulation.player_inventory.add(&"pickaxe_scrap", 2)
	SaveManager.save_game(simulation, SAVE_PATH)
	var loaded := _create()
	_give(loaded, &"pickaxe_steel")
	_expect(SaveManager.load_game(loaded, SAVE_PATH) == OK and _to_text(loaded) == _to_text(simulation), "saves hold all of it")
	_expect(loaded.gear.get_worn(&"pickaxe") == null and loaded.gear.get_kept().size() == 1 and loaded.gear.get_kept()[0].uses == 321, "and only what was worn then")
	_expect(loaded.survival.warmth_time == 1.5 and loaded.get_walk_speed() == simulation.get_walk_speed() and loaded.get_walk_speed() < 1.0, "with its effects: %.2fx as fast" % loaded.get_walk_speed())
	for one: Simulation in [simulation, loaded]:
		_hurt(one, 25)
	_expect(_to_text(loaded) == _to_text(simulation), "both go on the same")
	DirAccess.remove_absolute(SAVE_PATH)


func _test_invalid_saves() -> void:
	var simulation := _create()
	_give(simulation, &"axe_iron")
	var saved: Dictionary = JSON.parse_string(_to_text(simulation))
	var before: String = _to_text(simulation)
	var damages: Dictionary[String, Callable] = {
		"no gear": func(contents: Dictionary) -> void: contents.erase("gear"),
		"text": func(contents: Dictionary) -> void: contents["gear"] = "axe",
		"no setting": func(contents: Dictionary) -> void: contents["gear"].erase("has_wear"),
		"wood as gear": func(contents: Dictionary) -> void: contents["gear"]["worn"][0]["item"] = "wood",
		"an unknown item": func(contents: Dictionary) -> void: contents["gear"]["worn"][0]["item"] = "axe_gold",
		"two axes at once": func(contents: Dictionary) -> void: contents["gear"]["worn"].append({"item": "axe_steel", "uses": 0.0}),
		"half a use": func(contents: Dictionary) -> void: contents["gear"]["worn"][0]["uses"] = 0.5,
		"less than no uses": func(contents: Dictionary) -> void: contents["gear"]["kept"] = [{"item": "axe_iron", "uses": -1.0}],
	}
	for damage: String in damages:
		var contents: Dictionary = saved.duplicate(true)
		damages[damage].call(contents)
		_expect(not simulation.load_dictionary(contents) and _to_text(simulation) == before, "rejects %s and changes nothing" % damage)
	var many: Dictionary = saved.duplicate(true)
	many["gear"]["worn"][0]["uses"] = 99999.0
	_expect(simulation.load_dictionary(many) and simulation.gear.get_worn(&"axe").uses == 1000, "more uses than possible are 0%")


func _test_old_saves() -> void:
	for save: String in ["save_v4", "save_v12", "save_v18_generated", "save_v23_generated", "save_v24", "save_v24_generated"]:
		var simulation := _create()
		_give(simulation, &"axe_iron")
		simulation.gear.has_weight = true
		simulation.gear.has_wear = true
		_expect(SaveManager.load_game(simulation, "res://tests/data/%s.json" % save) == OK, "%s loads" % save)
		var gear: Gear = simulation.gear
		_expect(not gear.has_weight and not gear.has_wear, "without weight and wear")
		_expect(Gear.SLOTS.all(func(slot: StringName) -> bool: return gear.get_worn(slot) == null) and gear.get_kept().is_empty(), "and with nothing worn")
	var dressed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/save_v24_generated.json"))
	var with_roads := _create()
	SaveManager.load_game(with_roads, "res://tests/data/save_v24_generated.json")
	_expect(with_roads.world_data.generator == WorldData.DRESSED and with_roads.props.to_array().size() == dressed["removed_props"].size(), "version 24 keeps its roads and the props that are gone")


func _test_objectives() -> void:
	var simulation := _create()
	var ids := func() -> Array: return simulation.progress.get_objectives().map(func(one: ObjectiveDefinition) -> StringName: return one.id)
	_expect(ids.call().has(&"make_tool") and not ids.call().has(&"repair_tool"), "without wear there is nothing to repair")
	simulation.gear.has_wear = true
	_expect(ids.call().has(&"repair_tool"), "with wear there is")
	simulation.free_building = true
	var bench: MachineState = _place(simulation, &"workbench")
	simulation.free_building = false
	simulation.player_position = Vector2(bench.building.tile) + Vector2(1.5, 0.5)
	var done: Array[StringName] = []
	simulation.progress.completed.connect(func(one: ObjectiveDefinition) -> void: done.append(one.id))
	for item_id: StringName in [&"patched_coat", &"pickaxe_scrap"]:
		_expect(not done.has(&"make_tool"), "a tool is still to be made")
		var recipe: RecipeDefinition = ItemCatalog.find(item_id).gear.recipe
		simulation.set_recipe(bench, recipe)
		for input: StringName in recipe.inputs:
			bench.input.add(input, recipe.inputs[input])
		_run_ticks(simulation, 105)
	_expect(done.has(&"make_tool"), "a pickaxe counts, a coat doesn't")
	for item_id: StringName in [&"cloth", &"scrap", &"wood"]:
		simulation.player_inventory.add(item_id, 5)
	_give(simulation, &"patched_coat")
	simulation.gear.get_worn(&"body").uses = 10
	_expect(simulation.repair_gear() and not done.has(&"repair_tool"), "repairing only a coat doesn't count")
	_give(simulation, &"pickaxe_scrap")
	simulation.gear.use_tool(&"pickaxe")
	_expect(simulation.repair_gear() and done.has(&"repair_tool"), "repairing a pickaxe does")


## Every row that gear uses is there, and all colors to be swapped are in the
## sheets, but only in the right ones.
func _test_palettes() -> void:
	var rows: Dictionary[StringName, StringName] = {&"axe": &"tool", &"pickaxe": &"tool", &"body": &"outfit", &"back": &"backpack"}
	for item: ItemDefinition in ItemCatalog.get_all():
		if item.gear != null:
			var height: int = GearColors.PALETTES[rows[item.gear.slot]].get_height()
			if item.gear.palette_row < 1 or item.gear.palette_row >= height:
				_expect(false, "%s has its colors" % item.id)
	for animation: SheetAnimation in AnimationCatalog.get_all():
		if not animation.sheet.resource_path.get_file().begins_with("player_"):
			continue
		var shades: Dictionary[StringName, int] = {}
		var used: Dictionary[Color, bool] = {}
		var picture: Image = animation.sheet.get_image()
		for y: int in picture.get_height():
			for x: int in picture.get_width():
				used[picture.get_pixel(x, y)] = true
		for palette: StringName in GearColors.PALETTES:
			var colors: Image = GearColors.PALETTES[palette].get_image()
			shades[palette] = range(colors.get_width()).filter(func(column: int) -> bool: return used.has(colors.get_pixel(column, 0))).size()
		var has_tool: bool = shades[&"tool"] >= 3
		_expect(shades[&"outfit"] >= 4 and shades[&"backpack"] >= 3 and has_tool == not animation.tool.is_empty(), "%s: %s" % [animation.id, shades])


func _test_in_game() -> void:
	_main = MainMenu.create_game(WorldData.new(), false, false, &"peaceful", true, true)
	root.add_child(_main)
	_simulation = (_main.get_node("SimulationRunner") as SimulationRunner).simulation
	var gear: Gear = _simulation.gear
	var screen: GearScreen = _main.get_node("Interface/GearScreen")
	var hud: Hud = _main.get_node("Interface/Hud")
	var panel: MachinePanel = _main.get_node("Interface/MachinePanel")
	var player: Player = _main.get_node("Entities/Player")
	await _wait(3)
	await _press(KEY_I)
	_expect(screen.visible and screen._nothing.visible and screen._repair.disabled, "I opens the gear screen")
	await _save_picture("nothing")
	await _press(KEY_P)
	_expect(not screen.visible and (_main.get_node("Interface/WorkersScreen") as Control).visible, "P goes to the workers")
	await _press(KEY_I)
	_expect(screen.visible and not (_main.get_node("Interface/WorkersScreen") as Control).visible, "and I back")
	for item_id: StringName in TOOLS + CLOTHES + BACKPACKS:
		_simulation.player_inventory.add(item_id, 1)
	_simulation.player_inventory.add(&"stone", 100)
	await _wait(3)
	await _save_picture("bag")
	_expect(screen._bag.get_child_count() == 11 and hud._weight.visible and hud._weight_text.modulate == UiColors.RED, "all 11 are in the bag, and the weight is red: %s" % hud._weight_text.text)
	for item_id: StringName in [&"axe_iron", &"pickaxe_steel", &"work_suit", &"backpack_large"]:
		var index: int = _find_in_bag(screen, item_id)
		await _click(_get_center(screen._bag.get_child(index)))
		_expect(gear.get_worn(ItemCatalog.find(item_id).gear.slot).item.id == item_id, "a click puts on the %s" % item_id)
	gear.get_worn(&"axe").uses = 870
	gear.get_worn(&"pickaxe").uses = 1000
	gear.get_worn(&"body").uses = 40
	await _wait(3)
	_expect(screen._rows[&"axe"].warning.visible and not screen._rows[&"body"].warning.visible and hud._worn.visible and hud._worn_text.text == "Iron axe 13%, Steel pickaxe 0%", "and the icon is there below 20%%: %s" % hud._worn_text.text)
	_expect(screen._rows[&"axe"].percent.text == "13%" and screen._rows[&"pickaxe"].effect.text.ends_with("half as well"), "the rows show conditions")
	_expect(screen._repair.disabled and screen._repair_note.text.contains("at a Workbench"), "far from a Workbench: %s" % screen._repair_note.text)
	await _save_picture("worn")
	await _click(_get_center(screen._rows[&"axe"].button))
	_expect(gear.get_worn(&"axe") == null and gear.get_kept().size() == 1, "a click takes it off")
	await _wait(2)
	await _click(_get_center(screen._bag.get_child(screen._bag.get_child_count() - 1)))
	_expect(gear.get_worn(&"axe") != null and gear.get_worn(&"axe").uses == 870, "and on again")
	await _press(KEY_ESCAPE)
	_expect(not screen.visible and not paused, "Esc closes it")

	# From the window of a Workbench.
	_simulation.free_building = true
	for gatherable: GatherableData.Gatherable in _simulation.gatherables.get_all():
		if Rect2i(56, 56, 16, 16).has_point(gatherable.tile):
			_simulation.gatherables.set_exists(gatherable.tile, false)
	var bench: MachineState = _place(_simulation, &"workbench")
	var assembler: MachineState = _place(_simulation, &"assembler")
	var storage: MachineState = _place(_simulation, &"storage")
	_simulation.free_building = false
	player.move_to(Vector2(bench.building.tile) + Vector2(1.5, 0.5))
	await _wait(3)
	panel._open(bench)
	await _wait(3)
	_expect(panel._gear_button.visible, "a Workbench has a button for repairs")
	await _save_picture("workbench")
	panel._settings_button.button_pressed = true
	await _wait(3)
	await _save_picture("workbench_settings")
	var recipe: RecipeDefinition = ItemCatalog.find(&"axe_scrap").gear.recipe
	var button: Button = panel._settings_tab._recipe_buttons.find_key(recipe)
	_expect(button.icon == ItemCatalog.find(&"axe_scrap").icon and button.tooltip_text.contains("Scrap axe") and button.tooltip_text.contains("5 scrap, 2 wood"), "gear is chosen by its picture: %s" % button.tooltip_text.replace("\n", " / "))
	await _click(_get_center(button))
	_expect(bench.recipe == recipe, "and a click chooses it")
	panel._open(assembler)
	panel._settings_button.button_pressed = true
	await _wait(3)
	await _save_picture("assembler_settings")
	for item: ItemDefinition in ItemCatalog.get_all():
		_simulation.player_inventory.add(item.id, 3)
	panel._open(storage)
	await _wait(3)
	_expect(panel._player_slots.has(&"axe_iron") and not panel._input_slots.has(&"axe_iron") and panel._input_slots.has(&"cloth"), "storage only has a slot for gear while there is some")
	_simulation.insert_items(storage, &"axe_iron", 1)
	await _wait(3)
	_expect(panel._input_slots.has(&"axe_iron"), "and it can be stored")
	await _save_picture("storage")
	panel._open(bench)
	await _wait(3)
	await _click(_get_center(panel._gear_button))
	_expect(screen.visible and not panel.visible and not screen._repair.disabled, "it opens the gear screen: %s" % screen._repair_note.text)
	await _save_picture("repair")
	await _click(_get_center(screen._repair))
	_expect(gear.get_repair_cost().is_empty() and screen._repair.disabled, "Repair all repairs everything")
	await _press(KEY_I)
	_expect(not screen.visible, "I closes it")

	_expect(not hud._worn.visible, "and nothing is worn out any more")
	await _show_all_looks(player)

	# Walking with too much.
	gear.take_off(&"back")
	_simulation.player_inventory.add(&"stone", 1000)
	var far: Array[float] = []
	for has_weight: bool in [true, false]:
		gear.has_weight = has_weight
		player.move_to(Vector2(64.5, 70.5))
		await _wait(3)
		var from: Vector2 = player.global_position
		_set_key(KEY_D, true)
		await _wait(30)
		_set_key(KEY_D, false)
		await _wait(2)
		far.append(player.global_position.distance_to(from))
	_expect(absf(far[0] / far[1] - 0.5) < 0.03, "too heavy: %d px instead of %d" % far)
	await _wait(2)
	_expect(not hud._weight.visible, "without weight nothing about it is shown")
	_main.queue_free()
	await _wait(2)


## Every animation with every kind of gear, for pictures.
func _show_all_looks(player: Player) -> void:
	var looks: Array[Array] = [
		[], [&"patched_coat", &"backpack_small", &"axe_scrap", &"pickaxe_scrap"],
		[&"work_suit", &"backpack_medium", &"axe_iron", &"pickaxe_iron"],
		[&"work_suit", &"backpack_large", &"axe_steel", &"pickaxe_steel"],
	]
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var shade := ColorRect.new()
	shade.color = Color("54584f")
	shade.size = Vector2(2000.0, 2000.0)
	layer.add_child(shade)
	var gear: Gear = _simulation.gear
	for index: int in looks.size():
		for slot: StringName in Gear.SLOTS:
			gear.take_off(slot)
		for item_id: StringName in looks[index]:
			_give(_simulation, item_id)
		var column: int = 0
		for id: StringName in [&"idle", &"walk", &"chop", &"mine", &"hammer", &"pick", &"eat", &"drink", &"collapse"]:
			var animation: SheetAnimation = AnimationCatalog.find(id)
			player.animator._row = 1
			player.animator._show_frame(animation, 1)
			var copy := Sprite2D.new()
			animation.show_on(copy)
			copy.frame_coords = player.animator.frame_coords
			copy.material = player.animator.material.duplicate()
			copy.scale = Vector2.ONE * 2.0
			copy.position = Vector2(70 + column * 122, 150 + index * 155)
			layer.add_child(copy)
			column += 1
		var tool_row: int = player.animator.material.get_shader_parameter(&"tool_row")
		_expect(tool_row == 0 and player.animator.material.get_shader_parameter(&"outfit_row") == [0, 1, 2, 2][index], "look %d" % index)
		player.animator._show_frame(AnimationCatalog.find(&"chop"), 1)
		_expect(player.animator.material.get_shader_parameter(&"tool_row") == index, "with its tool")
	await _wait(2)
	await _save_picture("looks")
	layer.queue_free()
	await _wait(2)


func _find_in_bag(screen: GearScreen, item_id: StringName) -> int:
	for index: int in screen._bag.get_child_count():
		if (screen._bag.get_child(index) as ItemSlot).item.id == item_id:
			return index
	return -1


func _get_center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _create() -> Simulation:
	var simulation := Simulation.new(WorldData.new())
	simulation.exploration.reveal(Vector2i(64, 64), 60)
	return simulation


## However long it takes, the player stays healthy.
func _gather_until(simulation: Simulation, count: int) -> void:
	for tick: int in 20000:
		if simulation.player_inventory.get_total() >= count:
			return
		simulation.survival.set_all(100)
		simulation.tick()
	_expect(false, "gathers %d items" % count)


## Puts it on at once.
func _give(simulation: Simulation, item_id: StringName) -> void:
	simulation.player_inventory.add(item_id, 1)
	simulation.gear.wear(item_id)


func _go_to(simulation: Simulation, target: StringName) -> void:
	if target == &"deposit":
		simulation.player_position = Vector2(WorldData.PATCHES.keys()[0].get_center()) + Vector2(0.5, 0.5)
		return
	for gatherable: GatherableData.Gatherable in simulation.gatherables.get_all():
		if gatherable.definition.id == target:
			simulation.player_position = Vector2(gatherable.tile) + Vector2(-0.5, 0.5)
			return


## Beside toxic barrels, but in the older world, which has none.
func _hurt(simulation: Simulation, ticks: int) -> void:
	var barrels: PropDefinition = load("res://data/props/toxic_barrels.tres")
	for tick: int in ticks:
		simulation.survival.change(Survival.Need.HEALTH, -barrels.harm * simulation.gear.get_harm_share() / 10.0)
		simulation.gear.take_harm()


## Until warmth is gone, at night in the open.
func _count_cold_ticks(simulation: Simulation) -> int:
	simulation.clock.ticks = 4300
	simulation.survival.set_all(100)
	var ticks: int = 0
	while simulation.survival.get_value(Survival.Need.WARMTH) > 50.0 and ticks < 5000:
		_run_ticks(simulation, 1)
		ticks += 1
	return ticks


func _place(simulation: Simulation, id: StringName) -> MachineState:
	for tile: Vector2i in Grid.get_footprint_tiles(Rect2i(58, 58, 12, 12)):
		var building: PlacedBuilding = simulation.place_building(BuildingCatalog.find(id), tile, 0)
		if building != null:
			return simulation.machines[building.id]
	return null


func _run_ticks(simulation: Simulation, count: int) -> void:
	for index: int in count:
		simulation.tick()


func _to_text(simulation: Simulation) -> String:
	return JSON.stringify(simulation.to_dictionary())


func _click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * point
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(2)
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = is_pressed
		event.position = motion.position
		event.global_position = event.position
		Input.parse_input_event(event)
		await _wait(2)


func _press(keycode: Key) -> void:
	_set_key(keycode, true)
	await _wait(2)
	_set_key(keycode, false)
	await _wait(2)


func _set_key(keycode: Key, is_pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = is_pressed
	Input.parse_input_event(event)


func _save_picture(picture: String) -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if not arguments.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [arguments[0], picture])


func _wait(frames: int) -> void:
	for index: int in frames:
		await physics_frame
		await process_frame


func _expect(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
	print("%s  %s" % ["ok  " if condition else "FAIL", description])
