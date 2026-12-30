class_name MachineSettings
extends VBoxContainer
## The settings in the machine window: on or off, power priority, output limit,
## recipe and upgrade, or what a loading dock or a sensor does. Only shows what
## matters for the machine.

## The player wants to click what a sensor watches or switches.
signal links_requested(mode: SensorLinker.Mode)

const PRIORITY_TEXT: Dictionary[BuildingDefinition.Priority, String] = {
	BuildingDefinition.Priority.HIGH: "High",
	BuildingDefinition.Priority.NORMAL: "Normal",
	BuildingDefinition.Priority.LOW: "Low",
}

## Of buttons with a picture instead of a name.
const PICTURE_SIZE := Vector2(44.0, 40.0)
## Room for two rows of them.
const ITEMS_HEIGHT := 84.0
## How much the buttons change an amount.
const AMOUNT_STEPS: Array[int] = [-10, -1, 1, 10]

var _simulation: Simulation
var _machine: MachineState
## Button -> function that says whether it is the current choice.
var _choices: Dictionary[Button, Callable] = {}
## Null if the machine has no output to limit.
var _limit: Label
## Null if there is nothing to upgrade.
var _upgrade: Button
var _upgrade_cost: Label
## Button -> recipe it chooses.
var _recipe_buttons: Dictionary[Button, RecipeDefinition] = {}
## Names the technologies that locked recipes need.
var _recipe_locks: Label
## Sensors: what it watches, its amounts and how many machines it switches.
var _watched: Label
var _low: Label
var _high: Label
var _switched: Label
## The building whose items are shown.
var _shown_id: int = SensorState.NOTHING


func setup(simulation: Simulation, machine: MachineState) -> void:
	_simulation = simulation
	_machine = machine
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_choices.clear()
	_recipe_buttons.clear()
	_recipe_locks = null
	_limit = null
	_upgrade = null
	_watched = null
	if machine.dock != null:
		_add_dock(machine.dock)
		refresh()
		return
	var definition: BuildingDefinition = machine.definition
	var row: Container = _add_row("Machine")
	_add_choice(row, "On", func() -> void: machine.is_on = true, func() -> bool: return machine.is_on)
	_add_choice(row, "Off", func() -> void: machine.is_on = false, func() -> bool: return not machine.is_on)
	if definition.power_use_kw > 0:
		row = _add_row("Power priority")
		for priority: BuildingDefinition.Priority in PRIORITY_TEXT:
			_add_choice(
				row, PRIORITY_TEXT[priority],
				func() -> void: machine.priority = priority,
				func() -> bool: return machine.priority == priority
			)
	if machine.sensor != null:
		_add_sensor(machine.sensor)
	if definition.output_capacity > 0:
		row = _add_row("Output limit")
		_add_button(row, "-").pressed.connect(_change_limit.bind(-1))
		_limit = Label.new()
		_limit.custom_minimum_size.x = 90.0
		_limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(_limit)
		_add_button(row, "+").pressed.connect(_change_limit.bind(1))
	if machine.has_recipe_choice():
		row = _add_row("Makes", HFlowContainer.new())
		var pictures: Container = null
		var makes_parts: bool = definition.get_recipes().any(func(recipe: RecipeDefinition) -> bool:
			return ItemCatalog.find(recipe.outputs.keys()[0]).is_vehicle_part)
		for recipe: RecipeDefinition in definition.get_recipes():
			var item: ItemDefinition = ItemCatalog.find(recipe.outputs.keys()[0])
			if item.is_rare() and pictures == null:
				pictures = _add_row("Makes gear and vehicle parts" if makes_parts else "Makes gear", HFlowContainer.new())
			var button: Button = _add_choice(
				pictures if item.is_rare() else row, item.display_name,
				func() -> void: simulation.set_recipe(machine, recipe),
				func() -> bool: return machine.recipe == recipe
			)
			_recipe_buttons[button] = recipe
			if item.is_rare():
				# There are many of them, so only their pictures are shown.
				_show_picture(button, recipe, item)
		row = _add_row("")
		_recipe_locks = Label.new()
		_recipe_locks.modulate = UiColors.RED
		_make_wrapping(_recipe_locks)
		row.add_child(_recipe_locks)
	if not definition.upgrades.is_empty():
		_add_upgrade()
	refresh()


func _add_sensor(sensor: SensorState) -> void:
	_shown_id = sensor.watched
	var row: Container = _add_row("Watches")
	_add_button(row, "Choose").pressed.connect(links_requested.emit.bind(SensorLinker.Mode.WATCH))
	_watched = Label.new()
	row.add_child(_watched)
	if sensor.watched != SensorState.NOTHING:
		row = _add_items_row()
		for item_id: StringName in Sensors.get_items(_simulation.machines[sensor.watched]):
			var is_seen: bool = _simulation.progress.seen_items.has(item_id) or sensor.item_id == item_id
			if _simulation.machines[sensor.watched].is_storage() and not is_seen:
				continue
			_show_item(_add_choice(
				row, "", func() -> void: sensor.item_id = item_id,
				func() -> bool: return sensor.item_id == item_id
			), ItemCatalog.find(item_id))
	_low = _add_amount("Switches on below", func(step: int) -> void: _simulation.sensors.set_low(_machine, sensor.low + step))
	_high = _add_amount("Switches off above", func(step: int) -> void: _simulation.sensors.set_high(_machine, sensor.high + step))
	row = _add_row("Machines it switches")
	_add_button(row, "Choose").pressed.connect(links_requested.emit.bind(SensorLinker.Mode.SWITCH))
	_switched = Label.new()
	row.add_child(_switched)


## Scrolls, so that the window stays low enough with many items.
func _add_items_row() -> Container:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	row.minimum_size_changed.connect(
		func() -> void: scroll.custom_minimum_size.y = minf(row.get_combined_minimum_size().y, ITEMS_HEIGHT)
	)
	return row


## `change` gets the step. Returns the label for the amount.
func _add_amount(setting_name: String, change: Callable) -> Label:
	var row: Container = _add_row(setting_name)
	var label := Label.new()
	label.custom_minimum_size.x = 50.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for step: int in AMOUNT_STEPS:
		if step > 0 and label.get_parent() == null:
			row.add_child(label)
		_add_button(row, "%+d" % step).pressed.connect(change.bind(step))
	return label


func _show_item(button: Button, item: ItemDefinition) -> void:
	button.icon = item.icon
	button.expand_icon = true
	button.custom_minimum_size = PICTURE_SIZE
	button.tooltip_text = item.display_name


## The items are those the player ever had, without gear.
func _add_dock(dock: DockState) -> void:
	var row: Container = _add_row("Vehicles")
	for is_loading: bool in [true, false]:
		_add_choice(
			row, "Load" if is_loading else "Unload",
			func() -> void: _simulation.set_dock(_machine, is_loading, dock.filter),
			func() -> bool: return dock.is_loading == is_loading
		)
	row = _add_row("Items", HFlowContainer.new())
	_add_choice(
		row, "All", func() -> void: _simulation.set_dock(_machine, dock.is_loading, &""),
		func() -> bool: return dock.filter.is_empty()
	)
	for item: ItemDefinition in ItemCatalog.get_all():
		if item.gear != null or not (_simulation.progress.seen_items.has(item.id) or dock.filter == item.id):
			continue
		var button: Button = _add_choice(
			row, "", func() -> void: _simulation.set_dock(_machine, dock.is_loading, item.id),
			func() -> bool: return dock.filter == item.id
		)
		_show_item(button, item)


## Shows the current settings, whoever changed them.
func refresh() -> void:
	if _watched != null:
		if _machine.sensor.watched != _shown_id:
			setup(_simulation, _machine)
			return
		_refresh_sensor(_machine.sensor)
	for button: Button in _choices:
		button.set_pressed_no_signal(_choices[button].call())
	if _limit != null:
		_limit.text = "No limit" if _machine.output_limit == MachineState.NO_LIMIT else str(_machine.output_limit)
	if _upgrade != null:
		var next: UpgradeDefinition = _machine.building.get_next_upgrade()
		var lock: TechnologyDefinition = _simulation.get_upgrade_lock(next)
		var can_buy: bool = lock == null and _simulation.get_missing_items(next.cost).is_empty()
		_upgrade.disabled = not can_buy
		_upgrade_cost.text = "Needs %s" % lock.display_name if lock != null else _describe_cost(next.cost)
		_upgrade_cost.modulate = Color.WHITE if can_buy else UiColors.RED
	if _recipe_locks != null:
		_refresh_recipe_locks()


func _refresh_sensor(sensor: SensorState) -> void:
	_watched.text = "Nothing yet"
	if sensor.watched != SensorState.NOTHING:
		_watched.text = _simulation.machines[sensor.watched].definition.display_name
		if sensor.item_id.is_empty():
			_watched.text += ", choose an item"
	_low.text = str(sensor.low)
	_high.text = str(sensor.high)
	_switched.text = "%d chosen" % sensor.machines.size()


func _refresh_recipe_locks() -> void:
	var texts: Array[String] = []
	for button: Button in _recipe_buttons:
		var lock: TechnologyDefinition = _simulation.get_recipe_lock(_recipe_buttons[button])
		button.disabled = lock != null
		if lock != null:
			# Buttons with a picture have no text, and all vehicle parts need the same.
			var text: String = "%s needs %s" % [button.text, lock.display_name]
			if button.text.is_empty():
				text = "parts need %s" % lock.display_name
			if not texts.has(text):
				texts.append(text)
	_recipe_locks.text = ", ".join(texts)
	(_recipe_locks.get_parent() as Control).visible = not texts.is_empty()


func _describe_cost(cost: Dictionary[StringName, int]) -> String:
	var parts: Array[String] = []
	for item_id: StringName in cost:
		parts.append("%d %s" % [cost[item_id], ItemCatalog.find(item_id).display_name.to_lower()])
	return ", ".join(parts)


## Its name and what it needs are shown while the mouse is over it.
func _show_picture(button: Button, recipe: RecipeDefinition, item: ItemDefinition) -> void:
	button.text = ""
	button.icon = item.icon
	button.expand_icon = true
	button.custom_minimum_size = PICTURE_SIZE
	var lines: Array[String] = [item.display_name, "Needs %s" % _describe_cost(recipe.inputs)]
	if item.gear != null:
		lines.insert(1, GearScreen.describe_effect(item.gear))
	button.tooltip_text = "\n".join(lines)


## Counts from 1 to the capacity, with no limit after that and before 1.
func _change_limit(step: int) -> void:
	_machine.output_limit = posmod(_machine.output_limit + step, _machine.definition.output_capacity + 1)
	refresh()


func _add_upgrade() -> void:
	var upgrade: UpgradeDefinition = _machine.building.get_next_upgrade()
	var row: Container = _add_row("Upgrade")
	var description := Label.new()
	description.text = upgrade.description if upgrade != null else "Done"
	_make_wrapping(description)
	row.add_child(description)
	if upgrade == null:
		return
	row = _add_row("")
	_upgrade = _add_button(row, "Upgrade")
	_upgrade.pressed.connect(_buy_upgrade)
	_upgrade_cost = Label.new()
	_make_wrapping(_upgrade_cost)
	row.add_child(_upgrade_cost)


func _buy_upgrade() -> void:
	if _simulation.upgrade_building(_machine.building.id):
		setup(_simulation, _machine)


## With the name above it, if it has one.
func _add_row(setting_name: String, row: Container = HBoxContainer.new()) -> Container:
	if not setting_name.is_empty():
		var label := Label.new()
		label.text = setting_name
		label.theme_type_variation = &"DimLabel"
		add_child(label)
	add_child(row)
	return row


func _make_wrapping(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_choice(row: Container, text: String, choose: Callable, is_chosen: Callable) -> Button:
	var button: Button = _add_button(row, text)
	button.toggle_mode = true
	button.pressed.connect(
		func() -> void:
			choose.call()
			refresh()
	)
	_choices[button] = is_chosen
	return button


func _add_button(row: Container, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.x = 44.0
	button.focus_mode = Control.FOCUS_NONE
	row.add_child(button)
	return button
