extends FactoryBot
## Plays from a new game to the finished Beacon like a player who expands: three
## smelters, upgraded drills, Assemblers fed by conveyor, and sleep every night.
## Nothing is given for free. Reports when each objective and technology was
## finished, and what the player did in every gap of more than ten minutes. Takes
## several minutes. Run with --fixed-fps 60.

const THIRD_GENERATOR := Vector2i(62, 64)
## Loaded by hand while there is no better power.
const WEST_GENERATOR := Vector2i(57, 59)
const HAND_FED: Array[Vector2i] = [SECOND_GENERATOR, THIRD_GENERATOR, WEST_GENERATOR]
const WEST_SMELTER := Vector2i(58, 58)
const WEST_DRILLS: Array[Vector2i] = [Vector2i(54, 61), Vector2i(54, 63), Vector2i(56, 60)]
const COMPONENT_ASSEMBLER := Vector2i(61, 57)
const COMPONENT_STORAGE := Vector2i(64, 58)
const FUEL_STORAGE := Vector2i(58, 74)
const SECOND_PURIFIER := Vector2i(66, 71)
const WATER_STORAGE := Vector2i(64, 71)
const COPPER_SMELTER := Vector2i(59, 45)
const WIRE_ASSEMBLER := Vector2i(59, 48)
const CIRCUIT_ASSEMBLER := Vector2i(59, 51)
const CIRCUIT_STORAGE := Vector2i(62, 51)
const COPPER_DRILLS: Array[Vector2i] = [Vector2i(60, 11), Vector2i(60, 9)]
const ADVANCED_GENERATOR := Vector2i(72, 58)
const BEACON := Vector2i(73, 62)
## Longest gap without anything new that is fine, in game seconds.
const LONG_GAP := 600
## Tiles of a line of conveyors that are surely on the screen.
const DRAG_LENGTH := 7

const STAGES: Array[StringName] = [
	&"_open", &"_automate", &"_expand_iron", &"_grow_food", &"_make_components", &"_make_fuel_line",
	&"_upgrade_everything", &"_explore", &"_make_copper_line", &"_research_the_rest", &"_call_for_help",
]

var _is_busy_surviving: bool = false
var _slept_ticks: int = 0
## What the time since the last event went to, in ticks.
var _spent: Dictionary[String, int] = {}
var _doing: Array[String] = []
var _charged_until: int = 0
var _last_event: int = 0
## Lines of the report.
var _gaps: Array[String] = []
var _nights: Dictionary[int, bool] = {}


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 40000
	await _start_game()
	_start_reporting()
	for stage: StringName in STAGES:
		_report("--- %s" % String(stage).trim_prefix("_").replace("_", " "))
		await call(stage)
	_finish()


func _start_reporting() -> void:
	_start_counting()
	_charged_until = _simulation.clock.ticks
	_last_event = _charged_until
	_simulation.progress.completed.connect(func(objective: ObjectiveDefinition) -> void: _count_event(objective.title))
	_simulation.research.finished.connect(func(technology: TechnologyDefinition) -> void: _count_event(technology.display_name))
	physics_frame.connect(_count_sleep)


func _finish() -> void:
	var left: Array[StringName] = []
	for objective: ObjectiveDefinition in ObjectiveCatalog.get_all():
		if not _simulation.progress.is_done(objective):
			left.append(objective.id)
	_expect(left.is_empty(), "every objective done %s" % [left])
	_expect(TechnologyCatalog.get_all().all(_simulation.research.is_done), "every technology researched")
	_expect(_deaths == 0, "without dying")
	var nights: int = _simulation.clock.get_day() - 1
	_expect(_nights.size() >= nights, "slept in %d of %d nights" % [_nights.size(), nights])
	print("\nGaps of more than %d minutes: %d" % [LONG_GAP / 60, _gaps.size()])
	for gap: String in _gaps:
		print(gap)
	var game_seconds: int = _simulation.clock.ticks / Simulation.TICKS_PER_SECOND
	print("Game time %s, real time %s (sleep passes %d times as fast), %d drills, %d buildings" % [
		_format(game_seconds), _format(_get_real_seconds()), _simulation.survival_settings.sleep_speed,
		_simulation.count_buildings(BuildingCatalog.find(&"drill")), _simulation.buildings.get_all().size(),
	])
	print("%d failures" % _failures)
	quit(_failures)


# --- Stages ---


## Like the usual opening, but with the shelter before the first night.
func _open() -> void:
	await _press(KEY_O)
	await _gather(&"wood", 45)
	await _build(&"workbench", WORKBENCH)
	await _gather(&"stone", 5)
	await _build(&"campfire", CAMPFIRE)
	await _gather(&"scrap", 5)
	await _build(&"water_collector", COLLECTOR)
	await _gather(&"stone", 50)
	await _gather(&"scrap", 40)
	await _gather(&"wood", 60)
	await _gather(&"food", 6)
	await _build(&"generator", GENERATOR)
	await _build(&"smelter", SMELTER)
	await _build(&"shelter", SHELTER)
	await _mine(&"coal", 24)
	await _insert(GENERATOR, &"coal")
	await _get_items({&"mechanical_component": 3, &"stone": 5})
	await _build(&"drill", IRON_DRILLS[0])
	await _lay([Vector2i(60, 61), Vector2i(61, 61), Vector2i(61, 60)])
	await _build_paid(&"storage", STORAGE)
	await _lay([Vector2i(63, 60), STORAGE])


func _automate() -> void:
	await _build_paid(&"generator", SECOND_GENERATOR)
	await _refuel(SECOND_GENERATOR)
	await _build_paid(&"research_station", STATION)
	await _research(&"hand_tools")
	await _build_paid(&"drill", COAL_DRILL)
	await _lay([Vector2i(66, 59), Vector2i(66, 62), Vector2i(64, 62), GENERATOR])
	await _build_paid(&"drill", IRON_DRILLS[1])
	await _lay([Vector2i(57, 66), Vector2i(57, 67), Vector2i(61, 67), Vector2i(61, 61)])
	await _lay([Vector2i(60, 63), Vector2i(61, 63)])
	await _build_paid(&"drill", IRON_DRILLS[2])
	await _build_paid(&"generator", THIRD_GENERATOR)
	await _refuel(THIRD_GENERATOR)
	await _research(&"agriculture")


## A second line of drills with its own smelter.
func _expand_iron() -> void:
	await _build_paid(&"generator", WEST_GENERATOR)
	await _refuel(WEST_GENERATOR)
	await _build_paid(&"smelter", WEST_SMELTER)
	await _build_paid(&"storage", COMPONENT_STORAGE)
	await _lay([Vector2i(60, 58), Vector2i(63, 58), COMPONENT_STORAGE])
	await _research(&"water_treatment")
	await _build_paid(&"drill", WEST_DRILLS[2])
	await _lay([Vector2i(56, 59), Vector2i(56, 58), Vector2i(57, 58), WEST_SMELTER])
	await _build_paid(&"drill", WEST_DRILLS[0])
	await _lay([Vector2i(53, 61), Vector2i(52, 61), Vector2i(52, 58), Vector2i(56, 58)])
	await _research(&"workshop_automation")
	await _build_paid(&"drill", WEST_DRILLS[1])
	await _lay([Vector2i(53, 63), Vector2i(52, 63), Vector2i(52, 61)])
	await _build_power(Vector2i(65, 54), [Vector2i(65, 53), Vector2i(66, 53)], Vector2i.UP)


func _grow_food() -> void:
	await _build_paid(&"farm", FARM)
	await _build_paid(&"water_purifier", PURIFIER)
	await _build_paid(&"water_collector", SUPPLY_COLLECTOR)
	await _lay([SUPPLY_COLLECTOR + Vector2i.LEFT, PURIFIER])
	await _lay([PURIFIER + Vector2i.DOWN, SHELTER + Vector2i.RIGHT])
	await _lay([SUPPLY_COLLECTOR + Vector2i.DOWN, Vector2i(70, 67), Vector2i(67, 67)])
	await _lay([Vector2i(67, 66), Vector2i(67, 65)])
	await _research(&"improved_smelting")
	await _research(&"electronics")
	await _upgrade(SMELTER)
	await _upgrade(WEST_SMELTER)


## The second smelter now feeds an Assembler.
func _make_components() -> void:
	await _wait_for_research(&"electronics")
	await _get_items(BuildingCatalog.find(&"assembler").cost)
	await _remove(Vector2i(61, 58))
	await _remove(Vector2i(62, 58))
	await _build(&"assembler", COMPONENT_ASSEMBLER)
	await _change_setting(COMPONENT_ASSEMBLER, "Mechanical component")
	await _research(&"improved_drills")
	await _build_power(Vector2i(67, 54), [Vector2i(67, 53), Vector2i(68, 53)], Vector2i.UP)
	await _research(&"forestry")


func _make_fuel_line() -> void:
	await _wait_for_research(&"forestry")
	await _build_paid(&"woodcutter", WOODCUTTER)
	await _build_paid(&"workbench", FUEL_WORKBENCH)
	await _upgrade(FUEL_WORKBENCH)
	await _change_setting(FUEL_WORKBENCH, "Fuel")
	await _build_paid(&"generator", FUEL_GENERATOR)
	await _refuel(FUEL_GENERATOR, 3)
	await _lay([Vector2i(57, 72), FUEL_WORKBENCH])
	await _lay([Vector2i(59, 72), FUEL_GENERATOR])
	await _build_paid(&"storage", FUEL_STORAGE)
	await _lay([Vector2i(58, 73), FUEL_STORAGE])
	# From now on the shelter feeds the player, for a day.
	_eats_by_hand = false


func _upgrade_everything() -> void:
	await _research(&"field_gear")
	await _upgrade(Vector2i(65, 54))
	for tile: Vector2i in WEST_DRILLS:
		await _upgrade(tile)
	await _research(&"efficient_generators")
	for tile: Vector2i in [Vector2i(67, 54), COAL_DRILL] + IRON_DRILLS:
		await _upgrade(tile)
	await _research(&"metallurgy")
	for tile: Vector2i in [GENERATOR, Vector2i(65, 52), Vector2i(66, 52), Vector2i(67, 52), Vector2i(68, 52), FUEL_GENERATOR]:
		await _upgrade(tile)
	await _lay([Vector2i(60, 59), SMELTER])
	await _research(&"power_poles")
	await _build_water_line()
	await _get_items({&"steel": 10})


func _explore() -> void:
	_start_task("hands-free day")
	while not _completed.has(&"hands_free_day") and _is_in_time():
		await _approach(SHELTER)
		await _wait_fast(func() -> bool: return _completed.has(&"hands_free_day"))
	_end_task()
	_eats_by_hand = true
	await _get_items({&"mechanical_component": 3, &"stone": 5})
	await _gather(&"food", 8)
	await _search_ruin(Vector2i(84, 74))
	await _build(&"drill", Vector2i(101, 95))


## Power poles carry power to the copper in the forest. Its ore comes all the way
## to the base, where everything else is made.
func _make_copper_line() -> void:
	await _research(&"splitters")
	# So that the drills in the west no longer need coal by hand.
	for tile: Vector2i in [Vector2i(60, 57), Vector2i(53, 60)]:
		await _build_paid(&"power_pole", tile)
	await _build_power(Vector2i(68, 56), [Vector2i(70, 56), Vector2i(70, 57)], Vector2i.RIGHT)
	await _upgrade(Vector2i(68, 56))
	for y: int in [56, 57]:
		await _upgrade(Vector2i(71, y))
	await _research(&"warehousing")
	await _build_paid(&"smelter", COPPER_SMELTER)
	await _change_setting(COPPER_SMELTER, "Copper ingot")
	await _upgrade(COPPER_SMELTER)
	await _build_paid(&"assembler", WIRE_ASSEMBLER)
	await _build_paid(&"assembler", CIRCUIT_ASSEMBLER)
	await _change_setting(CIRCUIT_ASSEMBLER, "Circuit")
	await _build_paid(&"storage", CIRCUIT_STORAGE)
	await _research(&"better_farming")
	await _lay([Vector2i(59, 47), WIRE_ASSEMBLER])
	await _lay([Vector2i(59, 50), CIRCUIT_ASSEMBLER])
	await _lay([Vector2i(59, 57), Vector2i(59, 53), Vector2i(59, 52)])
	await _lay([Vector2i(61, 51), CIRCUIT_STORAGE])
	# Everything for the forest, to walk there only once.
	await _get_items({&"mechanical_component": 17, &"iron_ingot": 20, &"wood": 25, &"stone": 10, &"scrap": 70})
	for tile: Vector2i in [Vector2i(61, 44), Vector2i(59, 37), Vector2i(59, 29), Vector2i(59, 21), Vector2i(59, 13)]:
		await _build(&"power_pole", tile)
	for tile: Vector2i in COPPER_DRILLS:
		await _build(&"drill", tile)
		await _upgrade(tile)
	await _lay([Vector2i(59, 10), Vector2i(58, 10), Vector2i(58, 45), COPPER_SMELTER])
	await _lay([Vector2i(59, 12), Vector2i(58, 12)])


func _research_the_rest() -> void:
	for id: StringName in [
		&"solar", &"batteries", &"autonomous_industry", &"fast_logistics", &"advanced_power", &"signaling",
	]:
		await _research(id)


func _call_for_help() -> void:
	await _wait_for_research(&"advanced_power")
	await _build_paid(&"advanced_generator", ADVANCED_GENERATOR)
	await _wait_for_research(&"signaling")
	await _get_items(BuildingCatalog.find(&"beacon").cost)
	await _refuel(ADVANCED_GENERATOR, 50)
	await _build(&"beacon", BEACON)
	_start_task("Beacon runs")
	await _approach(SHELTER)
	await _press(KEY_T)
	while not _completed.has(&"call_for_help") and _is_in_time():
		await _look_after_player()
		if _machine(ADVANCED_GENERATOR).input.get_total() < 10:
			await _refuel(ADVANCED_GENERATOR, 40)
		await _wait(1)
	await _press(KEY_T)
	_end_task()


# --- Building ---


## Gets what a building costs, then builds it.
func _build_paid(id: StringName, tile: Vector2i) -> void:
	await _get_items(BuildingCatalog.find(id).cost)
	await _build(id, tile)


func _build(id: StringName, tile: Vector2i) -> void:
	await _look_after_player()
	await _approach(tile, BuildingCatalog.find(id).footprint)
	await super(id, tile)
	_expect(_is_built(tile) and _simulation.buildings.get_at(tile).definition.id == id, "%s built at %s" % [id, tile])


## A coal drill with conveyors that lead straight into a generator each. Some coal
## by hand starts it, and in a shortage it must be the last to stop.
func _build_power(drill: Vector2i, belts: Array[Vector2i], direction: Vector2i) -> void:
	await _build_paid(&"drill", drill)
	for tile: Vector2i in belts:
		await _build_paid(&"generator", tile + direction)
		await _lay([tile, tile + direction])
		await _refuel(tile + direction, 5)
	await _change_setting(drill, "High")


func _build_water_line() -> void:
	await _build_paid(&"water_purifier", SECOND_PURIFIER)
	await _build_paid(&"storage", WATER_STORAGE)
	for x: int in [68, 70, 72]:
		await _build_paid(&"water_collector", Vector2i(x, 69))
	await _lay([Vector2i(72, 70), Vector2i(72, 71), Vector2i(67, 71), SECOND_PURIFIER])
	for x: int in [68, 70]:
		await _lay([Vector2i(x, 70), Vector2i(x, 71)])
	await _lay([Vector2i(65, 71), WATER_STORAGE])


## Gets what a machine's next upgrade costs, then buys it.
func _upgrade(tile: Vector2i) -> void:
	var upgrade: UpgradeDefinition = _machine(tile).building.get_next_upgrade()
	if upgrade == null:
		return
	var technology: TechnologyDefinition = _simulation.get_upgrade_lock(upgrade)
	if technology != null:
		await _wait_for_research(technology.id)
	await _get_items(upgrade.cost)
	await _change_setting(tile, "Upgrade")
	_expect(_machine(tile).building.get_next_upgrade() == null, "%s at %s upgraded" % [_machine(tile).definition.id, tile])


func _change_setting(tile: Vector2i, text: String) -> void:
	await _approach(tile)
	await super(tile, text)


func _remove(tile: Vector2i) -> void:
	await _approach(tile)
	await _move_mouse(_get_click_point(tile))
	await _press(KEY_X)
	_expect(not _is_built(tile), "removed %s" % tile)


## Conveyors through all corners. The last tile is what they lead into, which may
## be there already. Long lines are placed in parts, walking along.
func _lay(corners: Array[Vector2i]) -> void:
	var tiles: Array[Vector2i] = [corners[0]]
	for corner: Vector2i in corners.slice(1):
		while tiles.back() != corner:
			tiles.append(tiles.back() + (corner - tiles.back()).sign())
	await _get_items({&"scrap": tiles.size()})
	var from: int = 0
	while from < tiles.size() - 1:
		var to: int = mini(from + DRAG_LENGTH, tiles.size() - 1)
		# A part must not start on a corner, because that is only turned by the part
		# that placed it.
		while to < tiles.size() - 1 and tiles[to + 1] - tiles[to] != tiles[to] - tiles[to - 1]:
			to -= 1
		await _approach(tiles[(from + to) / 2])
		await _drag_conveyors(tiles.slice(from, to + 1))
		from = to
	for index: int in tiles.size() - 1:
		var building: PlacedBuilding = _simulation.buildings.get_at(tiles[index])
		var direction: int = Grid.DIRECTIONS.find(tiles[index + 1] - tiles[index])
		_expect(building != null and building.definition.is_belt() and building.rotation == direction, "conveyor at %s" % tiles[index])


## Walks to where a building can be used and seen, or placed.
func _approach(tile: Vector2i, footprint := Vector2i.ZERO) -> void:
	var area := Rect2i(tile, Vector2i.ONE if footprint == Vector2i.ZERO else footprint)
	if footprint == Vector2i.ZERO and _is_built(tile):
		area = _simulation.buildings.get_at(tile).get_footprint()
	await _walk_path(_find_path(func(from: Vector2i) -> bool:
		var distance: float = Grid.get_distance(Vector2(from) + Vector2(0.5, 0.5), area)
		return distance > 0.4 and distance < 2.6))


## A visible part of a building, or the middle of an empty tile.
func _get_click_point(tile: Vector2i) -> Vector2:
	var manager: BuildingManager = _main.get_node("BuildingManager")
	var placer: BuildingPlacer = _main.get_node("BuildingPlacer")
	var building: PlacedBuilding = _simulation.buildings.get_at(tile)
	var center: Vector2 = Grid.tile_to_screen(tile)
	if building != null and not placer.is_active():
		for up: int in range(0, 60, 6):
			for side: int in [0, 8, -8, 16, -16]:
				var point: Vector2 = Grid.get_footprint_center(building.get_footprint()) + Vector2(side, 8 - up)
				if manager.get_building_at_point(point) == building:
					return root.get_canvas_transform() * point
	return root.get_canvas_transform() * center


func _click_tile(tile: Vector2i) -> void:
	await _click(_get_click_point(tile))


func _click_slot(tile: Vector2i, item_id: StringName, is_insert: bool, is_all: bool) -> void:
	await _approach(tile)
	await super(tile, item_id, is_insert, is_all)


# --- Getting things ---


func _get_items(cost: Dictionary[StringName, int]) -> void:
	_start_task("")
	var inventory: Inventory = _simulation.player_inventory
	while cost.keys().any(func(item_id: StringName) -> bool: return inventory.get_count(item_id) < cost[item_id]) and _is_in_time():
		await _gather(&"scrap", cost.get(&"scrap", 0))
		await super(cost)
	_end_task()


## From the storages. Mines ore by hand only while there are few drills.
func _collect_ingots(amount: int) -> void:
	_start_task("iron ingots")
	var inventory: Inventory = _simulation.player_inventory
	while inventory.get_count(&"iron_ingot") < amount and _is_in_time():
		await _look_after_player()
		for tile: Vector2i in [STORAGE, COMPONENT_STORAGE]:
			if _is_built(tile) and _machine(tile).input.get_count(&"iron_ingot") > 0:
				await _take(tile, &"iron_ingot")
		if not _is_built(STORAGE) and _machine(SMELTER).output.get_total() > 0:
			await _take(SMELTER, &"iron_ingot")
		var missing: int = amount - inventory.get_count(&"iron_ingot")
		if missing <= 0:
			break
		if _machine(SMELTER).input.get_total() <= 3 and not _is_built(WEST_DRILLS[0]):
			await _mine(&"iron_ore", mini(missing, 10 - _machine(SMELTER).input.get_total()))
			await _insert(SMELTER, &"iron_ore")
		await _set_smelter("Iron ingot")
		await _wait_fast(_has_ingots.bind(mini(missing, 15)))
	_end_task()


func _has_ingots(amount: int) -> bool:
	if not _is_built(STORAGE):
		return _machine(SMELTER).input.get_total() == 0
	var count: int = _machine(STORAGE).input.get_count(&"iron_ingot")
	if _is_built(COMPONENT_STORAGE):
		count += _machine(COMPONENT_STORAGE).input.get_count(&"iron_ingot")
	return count >= amount


## Components and Fuel come from their lines once there are any.
func _craft(item_id: StringName, ingredient: StringName, amount: int) -> void:
	_start_task(ItemCatalog.find(item_id).display_name)
	if item_id == &"mechanical_component" and _is_built(COMPONENT_ASSEMBLER):
		await _collect(COMPONENT_STORAGE, item_id, amount)
	else:
		if item_id == &"fuel" and _is_built(FUEL_STORAGE) and _machine(FUEL_STORAGE).input.get_total() > 0:
			await _take(FUEL_STORAGE, item_id)
		if _simulation.player_inventory.get_count(item_id) < amount:
			await super(item_id, ingredient, amount)
	_end_task()


func _purify(amount: int) -> void:
	_start_task("clean water")
	await _collect(WATER_STORAGE, &"clean_water", amount)
	_end_task()


func _make_circuits(amount: int) -> void:
	_start_task("circuits")
	await _collect(CIRCUIT_STORAGE, &"circuit", amount)
	_end_task()


func _make_steel(amount: int) -> void:
	_start_task("steel")
	while _simulation.player_inventory.get_count(&"steel") < amount and _is_in_time():
		await _make_some_steel(amount - _simulation.player_inventory.get_count(&"steel"))
	_end_task()


## At most ten, in the first smelter. The second one sends it ingots, too.
func _make_some_steel(amount: int) -> void:
	var inventory: Inventory = _simulation.player_inventory
	var batch: int = mini(amount, 10)
	if inventory.get_count(&"coal") < batch:
		await _mine(&"coal", 30)
	if inventory.get_count(&"iron_ingot") < 10 and _has_ingots(5):
		await _take(STORAGE, &"iron_ingot")
	await _set_smelter("Steel")
	var smelter: MachineState = _machine(SMELTER)
	for item_id: StringName in [&"coal", &"iron_ingot"]:
		if inventory.get_count(item_id) > 0 and smelter.input.has_space_for_item(item_id):
			await _insert(SMELTER, item_id)
	await _wait_fast(func() -> bool: return _machine(STORAGE).input.get_count(&"steel") >= mini(batch, 5))
	await _take(STORAGE, &"steel")


## What the first smelter makes.
func _set_smelter(recipe_name: String) -> void:
	var recipe: RecipeDefinition = _machine(SMELTER).recipe
	var is_steel: bool = recipe.outputs.has(&"steel")
	if is_steel != (recipe_name == "Steel"):
		await _change_setting(SMELTER, recipe_name)


## Waits for a storage to have enough.
func _collect(tile: Vector2i, item_id: StringName, amount: int) -> void:
	var inventory: Inventory = _simulation.player_inventory
	while inventory.get_count(item_id) < amount and _is_in_time():
		var missing: int = amount - inventory.get_count(item_id)
		await _wait_fast(func() -> bool: return _machine(tile).input.get_count(item_id) >= mini(missing, 20))
		await _take(tile, item_id)


func _go_home() -> void:
	await _walk_to(HOME)
	await _look_after_player()


## Fills a generator with coal by hand.
func _refuel(tile: Vector2i, amount: int = 20) -> void:
	if _simulation.player_inventory.get_count(&"coal") < amount:
		await _mine(&"coal", amount + 10)
	if amount < 20:
		for index: int in amount:
			await _insert(tile, &"coal", false)
	else:
		await _insert(tile, &"coal")


# --- Research ---


## Delivers everything for a technology, as soon as the one before is done.
func _research(id: StringName) -> void:
	var technology: TechnologyDefinition = TechnologyCatalog.find(id)
	_start_task("for %s" % technology.display_name)
	await _get_items(technology.cost)
	await _wait_for_station()
	await _get_items(technology.cost)
	await _approach(STATION)
	await _press(KEY_Y)
	var screen: ResearchScreen = _main.get_node("Interface/ResearchScreen")
	(screen.get_node("%Scroll") as ScrollContainer).ensure_control_visible(screen._tree._cards[id])
	await _wait(3)
	await _click(screen._tree._cards[id].get_global_rect().get_center())
	_expect(_simulation.research.current == technology, "%s chosen" % id)
	await _press(KEY_Y)
	while not _simulation.research.is_ready() and _is_in_time():
		var missing: Dictionary[StringName, int] = _simulation.research.get_missing_items(technology)
		await _get_items(missing)
		for item_id: StringName in missing:
			await _insert(STATION, item_id)
	_end_task()


func _wait_for_research(id: StringName) -> void:
	while not _simulation.research.is_done(TechnologyCatalog.find(id)) and _is_in_time():
		await _wait_for_station()


## Makes steel for later instead of only waiting.
func _wait_for_station() -> void:
	_start_task("research to finish")
	while _simulation.research.current != null and _is_in_time():
		var steel: int = _get_still_needed(&"steel") - _simulation.player_inventory.get_count(&"steel")
		if _simulation.research.is_done(TechnologyCatalog.find(&"metallurgy")) and steel > 0:
			await _make_some_steel(steel)
		else:
			await _wait_fast(func() -> bool: return _simulation.research.current == null)
	_end_task()


## For all that is left to research and to build.
func _get_still_needed(item_id: StringName) -> int:
	var needed: int = 0
	for technology: TechnologyDefinition in TechnologyCatalog.get_all():
		if not _simulation.research.is_done(technology) and technology != _simulation.research.current:
			needed += technology.cost.get(item_id, 0)
	for tile: Vector2i in [ADVANCED_GENERATOR, BEACON]:
		if not _is_built(tile):
			needed += BuildingCatalog.find(&"beacon" if tile == BEACON else &"advanced_generator").cost.get(item_id, 0)
	return needed


# --- Surviving ---


## Eats and drinks, sleeps as soon as it is night, picks berries and fills the
## generators that need coal by hand.
func _look_after_player() -> void:
	if _is_busy_surviving:
		return
	var survival: Survival = _simulation.survival
	var inventory: Inventory = _simulation.player_inventory
	var lowest: float = minf(survival.get_value(Survival.Need.FOOD), survival.get_value(Survival.Need.WATER))
	var is_urgent: bool = lowest < 15.0
	if _eats_by_hand or is_urgent:
		if survival.get_value(Survival.Need.FOOD) < 50.0 and inventory.get_count(&"food") > 0:
			await _press(KEY_F)
		if survival.get_value(Survival.Need.WATER) < 50.0 and inventory.get_count(&"water") + inventory.get_count(&"clean_water") > 0:
			await _press(KEY_G)
	if not _is_built(SHELTER):
		return
	var needs_shelter: bool = not _eats_by_hand and lowest < 45.0 and not _is_near_shelter()
	var needs_food: bool = _eats_by_hand and survival.get_value(Survival.Need.FOOD) < 50.0 and inventory.get_count(&"food") == 0
	var needs_water: bool = _eats_by_hand and survival.get_value(Survival.Need.WATER) < 50.0
	needs_water = needs_water and inventory.get_count(&"water") == 0 and _machine(COLLECTOR).output.get_total() > 0
	var empty: Array[Vector2i] = HAND_FED.filter(func(tile: Vector2i) -> bool:
		return _is_built(tile) and _machine(tile).input.get_total() < 3 and not _has_enough_power())
	if not (_simulation.clock.is_night() or needs_shelter or needs_food or needs_water or not empty.is_empty()):
		return
	_is_busy_surviving = true
	var start: Vector2i = Grid.screen_to_tile(_player.global_position)
	var runner: SimulationRunner = _main.get_node("SimulationRunner")
	var is_fast: bool = runner.speed != SimulationRunner.NORMAL_SPEED
	if is_fast:
		await _press(KEY_T)
	if _simulation.clock.is_night():
		_start_task("sleep")
		_nights[_simulation.clock.get_day()] = true
		await _sleep_until_morning()
		_end_task()
	elif needs_shelter:
		await _approach(SHELTER)
		await _wait(30)
	_start_task("surviving")
	if needs_food:
		await _gather(&"food", 8)
	if needs_water:
		await _take(COLLECTOR, &"water")
	for tile: Vector2i in empty:
		await _refuel(tile)
	_end_task()
	await _walk_to(start)
	if is_fast:
		await _press(KEY_T)
	_is_busy_surviving = false


func _is_near_shelter() -> bool:
	var footprint: Rect2i = _simulation.buildings.get_at(SHELTER).get_footprint()
	return Grid.get_distance(_simulation.player_position, footprint) <= _simulation.survival_settings.supply_reach


## Whether the generators that get their fuel by conveyor are enough.
func _has_enough_power() -> bool:
	var supply: int = 0
	for machine: MachineState in _simulation.machines.values():
		if machine.is_generator() and not HAND_FED.has(machine.building.tile) and machine.input.get_total() > 0:
			supply += machine.building.get_power_output()
	var needed: int = 0
	for network: PowerSolver.Network in _simulation.get_power_networks():
		needed += network.needed_kw
	return supply >= needed and _is_built(Vector2i(53, 60))


# --- Report ---


func _count_sleep() -> void:
	if _simulation.is_sleeping:
		# This many ticks pass in one frame.
		_slept_ticks += 1


## Sleeping frames pass faster, all others count as if at normal speed, because
## players of a released game can't speed it up.
func _get_real_seconds() -> int:
	var speed: int = _simulation.survival_settings.sleep_speed
	var slept: float = _slept_ticks / 60.0
	return roundi(_simulation.clock.ticks / float(Simulation.TICKS_PER_SECOND) - slept * (speed - 1))


func _start_task(what: String) -> void:
	_charge()
	_doing.append(what)


func _end_task() -> void:
	_charge()
	_doing.pop_back()


## Adds the time since the last call to what is being done now.
func _charge() -> void:
	var names: Array[String] = _doing.filter(func(what: String) -> bool: return not what.is_empty())
	var what: String = " > ".join(names.slice(-2)) if not names.is_empty() else "building"
	if names.has("sleep"):
		what = "sleep"
	_spent[what] = _spent.get(what, 0) + _simulation.clock.ticks - _charged_until
	_charged_until = _simulation.clock.ticks


func _count_event(title: String) -> void:
	_charge()
	var now: int = _simulation.clock.ticks
	var gap: int = (now - _last_event) / Simulation.TICKS_PER_SECOND
	print("EVENT  %s  real %s  +%s  %s" % [_format(now / 10), _format(_get_real_seconds()), _format(gap), title])
	if gap > LONG_GAP:
		var names: Array = _spent.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return _spent[a] > _spent[b])
		var parts: Array[String] = []
		for what: String in names.slice(0, 6):
			parts.append("%s %s" % [_format(_spent[what] / 10), what])
		_gaps.append("  %s before %s: %s" % [_format(gap), title, ", ".join(parts)])
	_last_event = now
	_spent.clear()


func _format(seconds: int) -> String:
	return "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]
