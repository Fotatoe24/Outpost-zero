class_name BuildTooltip
extends PanelContainer
## What a building in the build bar does, needs and costs.

const ICON_SIDE := 24.0

var _definition: BuildingDefinition
## Item ID -> label with how many the player has and needs.
var _amounts: Dictionary[StringName, Label] = {}

@onready var _title: Label = %Title
@onready var _power: Label = %Power
@onready var _description: Label = %Description
@onready var _costs: HBoxContainer = %Costs
@onready var _lock: Label = %Lock


func _ready() -> void:
	hide()


func open(definition: BuildingDefinition, simulation: Simulation) -> void:
	_definition = definition
	_title.text = definition.display_name
	_power.visible = definition.power_use_kw > 0 or definition.power_output_kw > 0
	_power.text = "%d kW" % definition.power_use_kw if definition.power_use_kw > 0 else "+%d kW" % definition.power_output_kw
	_description.text = ("%s %s" % [definition.description, _get_numbers(definition)]).strip_edges()
	for child: Node in _costs.get_children():
		_costs.remove_child(child)
		child.queue_free()
	_amounts.clear()
	for item_id: StringName in definition.cost:
		_costs.add_child(ItemIcon.new(ItemCatalog.find(item_id), ICON_SIDE))
		_amounts[item_id] = Label.new()
		_amounts[item_id].theme_type_variation = &"StrongLabel"
		_costs.add_child(_amounts[item_id])
	refresh(simulation)
	show()


func close() -> void:
	hide()


## Call when the player's items or the research change.
func refresh(simulation: Simulation) -> void:
	if _definition == null:
		return
	var missing: Dictionary[StringName, int] = simulation.get_missing_items(_definition.cost)
	for item_id: StringName in _amounts:
		var count: int = simulation.player_inventory.get_count(item_id)
		_amounts[item_id].text = "%d / %d" % [count, _definition.cost[item_id]]
		_amounts[item_id].modulate = UiColors.RED if missing.has(item_id) else UiColors.GREEN
	var technology: TechnologyDefinition = simulation.get_building_lock(_definition)
	_lock.visible = technology != null
	if technology != null:
		_lock.text = "Needs %s (Y)" % technology.display_name


## How much it makes or holds, if that says something about it.
func _get_numbers(definition: BuildingDefinition) -> String:
	if definition.is_turret():
		return "Range %d tiles." % definition.action_range
	if definition.is_sensor():
		return "Reaches %d tiles." % definition.sensor_range
	if definition.acts():
		return "%d health every %s seconds, range %d tiles." % [definition.repair_health, Diagnostics.format_number(definition.action_seconds), definition.action_range]
	if definition.category == BuildingDefinition.Category.DEFENSE:
		return "Lights %d tiles." % roundi(definition.light_radius) if definition.light_radius > 0.0 else "%d health." % definition.max_health
	if definition.is_garage():
		return "%d seconds for each part." % roundi(definition.service_seconds)
	if definition.is_belt():
		return Diagnostics.format_rate(60.0 * definition.belt_tiles_per_second * definition.belt_items_per_tile)
	if definition.is_drill():
		return Diagnostics.format_rate(60.0 / definition.mining_seconds)
	if definition.is_gatherer():
		return "Up to %s" % Diagnostics.format_rate(60.0 / definition.gather_seconds)
	if definition.storage_capacity > 0:
		return "%d items" % definition.storage_capacity
	if definition.recipe != null and definition.other_recipes.is_empty() and not definition.recipe.outputs.is_empty():
		var amount: int = definition.recipe.outputs.values()[0]
		return Diagnostics.format_rate(60.0 * amount / definition.recipe.seconds)
	return ""
