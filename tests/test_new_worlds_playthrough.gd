extends SettlerBot
## Plays from a new game to the finished Beacon in generated worlds, with only
## simulated keys and mouse and nothing given. Run with --fixed-fps 60, and one
## seed after --, so that several can run at once:
## godot --headless --path . --fixed-fps 60 -s res://tests/test_new_worlds_playthrough.gd -- 1
## The seeds to check are 1, 2 and 3. Takes several minutes.

const STAGES: Array[StringName] = [
	&"_open", &"_automate", &"_grow_food", &"_make_fuel_line", &"_live_hands_free", &"_explore",
	&"_research_the_rest", &"_call_for_help",
]
const LAST_TECHNOLOGIES: Array[StringName] = [
	&"improved_smelting", &"improved_drills", &"efficient_generators", &"electronics", &"metallurgy", &"field_gear",
	&"better_farming", &"power_poles", &"splitters", &"warehousing", &"solar", &"batteries", &"autonomous_industry",
	&"fast_logistics", &"advanced_power", &"defense", &"lighting", &"repair", &"shock_defense", &"signaling",
]

## Between the two first patches, where the base is built.
var _base: Vector2i
## Generators that must be loaded by hand, because no conveyor leads there yet.
var _hand_fed: Array[Vector2i] = []
## For steel and copper, loaded by hand.
var _second_smelter: Vector2i
var _third_generator: Vector2i = NO_SPOT
var _is_busy_surviving: bool = false


func _initialize() -> void:
	_run()


func _run() -> void:
	_time_limit_seconds = 60000
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var world: GeneratedWorld = GeneratedWorld.create(int(args[0]) if not args.is_empty() else 1)
	await _start_game(world)
	_start_counting()
	for stage: StringName in STAGES:
		_report("--- %s" % String(stage).trim_prefix("_").replace("_", " "))
		await call(stage)
	var left: Array[StringName] = []
	for objective: ObjectiveDefinition in _simulation.progress.get_objectives():
		if not _simulation.progress.is_done(objective):
			left.append(objective.id)
	_expect(left.is_empty(), "every objective done %s" % [left])
	_expect(TechnologyCatalog.get_all().all(_simulation.research.is_done), "every technology researched")
	_expect(_deaths == 0, "without dying")
	var seconds: int = _simulation.clock.ticks / Simulation.TICKS_PER_SECOND
	print("Seed %d: the Beacon was answered after %d:%02d:%02d of game time" % [world.world_seed, seconds / 3600, seconds / 60 % 60, seconds % 60])
	print("%d failures" % _failures)
	quit(_failures)


# --- Stages ---


## By hand, until the first drill feeds the smelter.
func _open() -> void:
	await _press(KEY_O)
	var iron: Rect2i = _get_patch(&"iron")
	var coal: Rect2i = _get_patch(&"coal")
	_iron_drills = _plan_drills(iron)
	_coal_drills = _plan_drills(coal)
	_coal_drills.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(_simulation.world_data.start_tile) < b.distance_squared_to(_simulation.world_data.start_tile))
	_expect(_iron_drills.size() >= 3 and _coal_drills.size() >= 3, "%d iron and %d coal drills fit" % [_iron_drills.size(), _coal_drills.size()])
	_base = _simulation.world_data.start_tile
	# Reaches every iron drill, and lies as near to the coal as it can.
	GENERATOR = _find_spot(&"generator", coal.get_center(), func(area: Rect2i) -> bool:
		return _iron_drills.slice(0, 3).all(func(drill: Vector2i) -> bool: return _reaches(area.position, Rect2i(drill, Vector2i(2, 2)))))
	_reserved[GENERATOR] = true
	SMELTER = _find_spot(&"smelter", iron.get_center(), func(area: Rect2i) -> bool: return _reaches(GENERATOR, area))
	HOME = _base
	_reserved[HOME] = true
	await _gather(&"wood", 45)
	WORKBENCH = _find_spot(&"workbench", _base)
	await _build(&"workbench", WORKBENCH)
	await _gather(&"stone", 5)
	CAMPFIRE = _find_spot(&"campfire", _base)
	await _build(&"campfire", CAMPFIRE)
	await _gather(&"scrap", 5)
	COLLECTOR = _find_spot(&"water_collector", _base)
	await _build(&"water_collector", COLLECTOR)
	await _gather(&"stone", 50)
	await _gather(&"scrap", 45)
	await _gather(&"wood", 62)
	await _gather(&"food", 6)
	await _make_axe()
	_reserved.erase(GENERATOR)
	await _build(&"generator", GENERATOR)
	_hand_fed.append(GENERATOR)
	await _build(&"smelter", SMELTER)
	SHELTER = _find_spot(&"shelter", _base)
	await _build(&"shelter", SHELTER)
	await _refuel(GENERATOR)
	await _get_items({&"mechanical_component": 3, &"stone": 5})
	await _build(&"drill", _iron_drills[0])
	await _connect_buildings(_iron_drills[0], SMELTER)
	STORAGE = _find_spot(&"storage", SMELTER)
	await _build_paid(&"storage", STORAGE)
	await _connect_buildings(SMELTER, STORAGE)


## Coal by conveyor for every generator, and three iron drills.
func _automate() -> void:
	var coal: Vector2i = _get_patch(&"coal").get_center()
	var reaches_coal := func(area: Rect2i) -> bool:
		return _coal_drills.slice(0, 3).all(func(drill: Vector2i) -> bool: return _reaches(area.position, Rect2i(drill, Vector2i(2, 2))))
	SECOND_GENERATOR = _search_spot(&"generator", coal, func(area: Rect2i) -> bool:
		return reaches_coal.call(area) and _are_generators_joined(area.position, GENERATOR))
	if SECOND_GENERATOR == NO_SPOT:
		# The third one then joins the two.
		SECOND_GENERATOR = _find_spot(&"generator", coal, reaches_coal)
	await _build_paid(&"generator", SECOND_GENERATOR)
	_hand_fed.append(SECOND_GENERATOR)
	await _refuel(SECOND_GENERATOR)
	if not _are_generators_joined(GENERATOR, SECOND_GENERATOR):
		await _build_third_generator()
	STATION = _find_spot(&"research_station", _base, _is_powered)
	await _build_paid(&"research_station", STATION)
	await _research(&"hand_tools")
	for index: int in 2:
		await _build_coal_line(_coal_drills[index], [SECOND_GENERATOR, GENERATOR][index])
	await _add_iron_drill(_iron_drills[1])
	await _research(&"agriculture")
	if _third_generator == NO_SPOT:
		await _build_third_generator()
	await _build_coal_line(_coal_drills[2], _third_generator)
	await _add_iron_drill(_iron_drills[2])
	await _research(&"water_treatment")
	await _wait_for(&"ingots_per_minute")


## Farm and purifier, each with its own collector, supply the shelter.
func _grow_food() -> void:
	await _research(&"workshop_automation")
	FARM = _find_spot(&"farm", SHELTER)
	await _build_paid(&"farm", FARM)
	await _connect_buildings(FARM, SHELTER)
	PURIFIER = _find_spot(&"water_purifier", SHELTER, _is_powered)
	await _build_paid(&"water_purifier", PURIFIER)
	await _connect_buildings(PURIFIER, SHELTER)
	for consumer: Vector2i in [FARM, PURIFIER]:
		var collector: Vector2i = _find_spot(&"water_collector", consumer)
		await _build_paid(&"water_collector", collector)
		await _connect_buildings(collector, consumer)
	await _research(&"forestry")


## A Woodcutter, a Workbench and a generator that need nothing else.
func _make_fuel_line() -> void:
	await _wait_for_research(&"forestry")
	var woodcutter: BuildingDefinition = BuildingCatalog.find(&"woodcutter")
	WOODCUTTER = _find_spot(&"woodcutter", _base, func(area: Rect2i) -> bool:
		return _simulation.get_gather_area(woodcutter, area).get_count() >= 5)
	await _build_paid(&"woodcutter", WOODCUTTER)
	FUEL_WORKBENCH = _find_spot(&"workbench", WOODCUTTER)
	await _build_paid(&"workbench", FUEL_WORKBENCH)
	await _upgrade(FUEL_WORKBENCH)
	await _change_setting(FUEL_WORKBENCH, "Fuel")
	FUEL_GENERATOR = _find_spot(&"generator", FUEL_WORKBENCH, func(area: Rect2i) -> bool:
		return _reaches(area.position, Rect2i(WOODCUTTER, Vector2i(2, 2))))
	await _build_paid(&"generator", FUEL_GENERATOR)
	await _refuel(FUEL_GENERATOR, 5)
	await _connect_buildings(WOODCUTTER, FUEL_WORKBENCH)
	await _connect_buildings(FUEL_WORKBENCH, FUEL_GENERATOR)
	await _wait_for(&"convey_fuel")


func _live_hands_free() -> void:
	await _wait_for(&"convey_food")
	await _wait_for(&"convey_clean_water")
	await _approach(SHELTER)
	_eats_by_hand = false
	await _wait_for(&"hands_free_day")
	_eats_by_hand = true


## The nearest ruin, and a drill on the nearest rich patch, however far it is.
func _explore() -> void:
	await _search_ruin(_simulation.ruins.get_all()[0].tile)
	await _get_items({&"mechanical_component": 3, &"stone": 5})
	await _gather(&"food", 10)
	# Not into the night.
	await _press(KEY_T)
	while _simulation.clock.get_ticks_until_night() < 2500 and _is_in_time():
		await _look_after_player()
		await _wait(1)
	await _press(KEY_T)
	var iron: Rect2i = _get_patch(&"rich_iron")
	var coal: Rect2i = _get_patch(&"rich_coal")
	var start: Vector2i = _simulation.world_data.start_tile
	var is_iron_nearer: bool = iron.get_center().distance_to(start) < coal.get_center().distance_to(start)
	var places: Array[Vector2i] = _plan_drills(iron if is_iron_nearer else coal)
	await _build(&"drill", places[0])
	_expect(_machine(places[0]).duration < _machine(_iron_drills[0]).duration, "it mines faster, %d tiles from the start" % places[0].distance_to(start))
	await _go_home()


func _research_the_rest() -> void:
	_second_smelter = _find_spot(&"smelter", _base, _is_powered)
	await _build_paid(&"smelter", _second_smelter)
	for id: StringName in LAST_TECHNOLOGIES:
		await _research(id)
		if _simulation.research.is_done(TechnologyCatalog.find(&"improved_smelting")):
			await _upgrade(SMELTER)
			await _upgrade(_second_smelter)
		if _simulation.research.is_done(TechnologyCatalog.find(&"improved_drills")):
			for drill: Vector2i in _iron_drills.slice(0, 3):
				await _upgrade(drill)
		if _simulation.research.is_done(TechnologyCatalog.find(&"efficient_generators")):
			for generator: Vector2i in [GENERATOR, SECOND_GENERATOR]:
				await _upgrade(generator)


func _call_for_help() -> void:
	await _wait_for_research(&"signaling")
	var generator: Vector2i = _find_spot(&"advanced_generator", _base)
	await _build_paid(&"advanced_generator", generator)
	var beacon: Vector2i = _find_spot(&"beacon", generator, func(area: Rect2i) -> bool:
		return Rect2i(generator, Vector2i(2, 2)).grow(BuildingCatalog.find(&"advanced_generator").power_range).intersects(area))
	await _get_items(BuildingCatalog.find(&"beacon").cost)
	await _refuel(generator, 50)
	await _build(&"beacon", beacon)
	await _press(KEY_T)
	while not _completed.has(&"call_for_help") and _is_in_time():
		await _look_after_player()
		if _machine(generator).input.get_total() < 12:
			await _refuel(generator, 40)
		await _wait(1)
	await _skip_ending()
	await _press(KEY_T)


# --- Building ---


func _is_powered(area: Rect2i) -> bool:
	return _reaches(GENERATOR, area) or (_is_built(SECOND_GENERATOR) and _reaches(SECOND_GENERATOR, area))


## Joined to both others, and where conveyors can bring it coal.
func _build_third_generator() -> void:
	_third_generator = _find_spot(&"generator", SECOND_GENERATOR,
		func(area: Rect2i) -> bool:
			return _are_generators_joined(area.position, GENERATOR) and _are_generators_joined(area.position, SECOND_GENERATOR),
		func(area: Rect2i) -> bool:
			return not _find_route(Rect2i(_coal_drills[2], Vector2i(2, 2)), area).is_empty())
	await _build_paid(&"generator", _third_generator)
	_hand_fed.append(_third_generator)
	await _refuel(_third_generator)


func _add_iron_drill(tile: Vector2i) -> void:
	await _build_paid(&"drill", tile)
	await _connect_buildings(tile, SMELTER)


## In a shortage, coal drills must be the last to stop.
func _build_coal_line(drill: Vector2i, generator: Vector2i) -> void:
	await _build_paid(&"drill", drill)
	await _connect_buildings(drill, generator)
	await _change_setting(drill, "High")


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


# --- Getting things ---


func _get_items(cost: Dictionary[StringName, int]) -> void:
	var inventory: Inventory = _simulation.player_inventory
	while cost.keys().any(func(item_id: StringName) -> bool: return inventory.get_count(item_id) < cost[item_id]) and _is_in_time():
		await _gather(&"scrap", cost.get(&"scrap", 0))
		await super(cost)


## From the storage. Mines ore by hand only while there are few drills.
func _collect_ingots(amount: int) -> void:
	var inventory: Inventory = _simulation.player_inventory
	while inventory.get_count(&"iron_ingot") < amount and _is_in_time():
		await _look_after_player()
		var from: Vector2i = STORAGE if _is_built(STORAGE) else SMELTER
		var held: Inventory = _machine(from).input if _is_built(STORAGE) else _machine(from).output
		if held.get_count(&"iron_ingot") > 0:
			await _take(from, &"iron_ingot")
		var missing: int = amount - inventory.get_count(&"iron_ingot")
		if missing <= 0:
			break
		if _machine(SMELTER).input.get_total() <= 3 and not (_iron_drills.size() > 2 and _is_built(_iron_drills[2])):
			await _mine(&"iron_ore", mini(missing, 10 - _machine(SMELTER).input.get_total()))
			await _insert(SMELTER, &"iron_ore")
		await _wait_fast(func() -> bool:
			if not _is_built(STORAGE):
				return _machine(SMELTER).input.get_total() == 0
			return _machine(STORAGE).input.get_count(&"iron_ingot") >= mini(missing, 20))


func _make_steel(amount: int) -> void:
	var missing: int = amount - _simulation.player_inventory.get_count(&"steel")
	await _get_items({&"iron_ingot": 2 * missing, &"coal": missing})
	await _choose_recipe(_second_smelter, "Steel", &"steel")
	await _make(_second_smelter, [&"iron_ingot", &"coal"], &"steel", amount, _second_smelter)


## Copper is mined by hand on the nearest patch.
func _make_circuits(amount: int) -> void:
	var missing: int = amount - _simulation.player_inventory.get_count(&"circuit")
	if not _is_built(ASSEMBLER):
		ASSEMBLER = _find_spot(&"assembler", _base, _is_powered)
		await _build_paid(&"assembler", ASSEMBLER)
	var copper: int = ceili(missing * 1.5)
	await _mine(&"copper_ore", copper)
	await _get_items({&"iron_ingot": missing})
	await _choose_recipe(_second_smelter, "Copper ingot", &"copper_ingot")
	await _make(_second_smelter, [&"copper_ore"], &"copper_ingot", copper, _second_smelter)
	await _choose_recipe(ASSEMBLER, "Wire", &"wire")
	await _make(ASSEMBLER, [&"copper_ingot"], &"wire", missing * 3, ASSEMBLER)
	await _choose_recipe(ASSEMBLER, "Circuit", &"circuit")
	await _make(ASSEMBLER, [&"wire", &"iron_ingot"], &"circuit", amount, ASSEMBLER)


func _choose_recipe(tile: Vector2i, text: String, item_id: StringName) -> void:
	if not _machine(tile).recipe.outputs.has(item_id):
		await _change_setting(tile, text)


func _purify(amount: int) -> void:
	while _simulation.player_inventory.get_count(&"clean_water") < amount and _is_in_time():
		await _wait_fast(func() -> bool: return _machine(PURIFIER).output.get_total() >= 5)
		await _take(PURIFIER, &"clean_water")


## Fills a generator with coal by hand.
func _refuel(tile: Vector2i, amount: int = 20) -> void:
	if _simulation.player_inventory.get_count(&"coal") < amount:
		await _mine(&"coal", amount + 10)
	if amount < 20:
		for index: int in amount:
			await _insert(tile, &"coal", false)
	else:
		await _insert(tile, &"coal")


# --- Waiting ---


## Until an objective is done.
func _wait_for(id: StringName) -> void:
	while not _completed.has(id) and _is_in_time():
		await _look_after_player()
		await _wait_fast(func() -> bool: return _completed.has(id))


func _wait_for_research(id: StringName) -> void:
	while not _simulation.research.is_done(TechnologyCatalog.find(id)) and _is_in_time():
		await _look_after_player()
		await _wait_fast(func() -> bool: return _simulation.research.current == null)


## Delivers everything for a technology, as soon as the one before is done.
func _research(id: StringName) -> void:
	var technology: TechnologyDefinition = TechnologyCatalog.find(id)
	if _simulation.research.is_done(technology):
		return
	await _get_items(technology.cost)
	while _simulation.research.current != null and _is_in_time():
		await _wait_fast(func() -> bool: return _simulation.research.current == null)
	await _get_items(technology.cost)
	await _approach(STATION)
	await _press(KEY_Y)
	var screen: ResearchScreen = _main.get_node("Interface/ResearchScreen")
	(screen.get_node("%Scroll") as ScrollContainer).ensure_control_visible(screen._tree._cards[id])
	await _wait(3)
	await _click(screen._tree._cards[id].get_global_rect().get_center())
	_expect(_simulation.research.current == technology, "%s chosen" % id)
	await _press(KEY_Y)
	while not _simulation.research.is_ready() and _simulation.research.current != null and _is_in_time():
		var missing: Dictionary[StringName, int] = _simulation.research.get_missing_items(technology)
		await _get_items(missing)
		for item_id: StringName in missing:
			await _insert(STATION, item_id)


func _go_home() -> void:
	await _walk_to(HOME)
	await _look_after_player()


## Eats and drinks, sleeps as soon as it is night, picks berries and fills the
## generators that no conveyor feeds yet.
func _look_after_player() -> void:
	if _is_busy_surviving:
		return
	var survival: Survival = _simulation.survival
	var inventory: Inventory = _simulation.player_inventory
	if _eats_by_hand:
		if survival.get_value(Survival.Need.FOOD) < 50.0 and inventory.get_count(&"food") > 0:
			await _press(KEY_F)
		if survival.get_value(Survival.Need.WATER) < 50.0 and inventory.get_count(&"water") + inventory.get_count(&"clean_water") > 0:
			await _press(KEY_G)
	if not _is_built(SHELTER):
		return
	var needs_food: bool = _eats_by_hand and survival.get_value(Survival.Need.FOOD) < 50.0 and inventory.get_count(&"food") == 0
	var needs_water: bool = _eats_by_hand and survival.get_value(Survival.Need.WATER) < 50.0
	needs_water = needs_water and inventory.get_count(&"water") == 0 and _machine(COLLECTOR).output.get_total() > 0
	var empty: Array[Vector2i] = _hand_fed.filter(func(tile: Vector2i) -> bool:
		return not _lines.has(tile) and _is_built(tile) and _machine(tile).input.get_total() < 3)
	if not (_simulation.clock.is_night() or needs_food or needs_water or not empty.is_empty()):
		return
	_is_busy_surviving = true
	var start: Vector2i = Grid.screen_to_tile(_player.global_position)
	var runner: SimulationRunner = _main.get_node("SimulationRunner")
	var is_fast: bool = runner.speed != SimulationRunner.NORMAL_SPEED
	if is_fast:
		await _press(KEY_T)
	if _simulation.clock.is_night():
		await _sleep_until_morning()
	if needs_food:
		await _gather(&"food", 8)
	if needs_water:
		await _take(COLLECTOR, &"water")
	for tile: Vector2i in empty:
		await _refuel(tile)
	await _walk_to(start)
	if is_fast:
		await _press(KEY_T)
	_is_busy_surviving = false
