class_name GearScreen
extends Control
## I screen: the player with what they wear, how worn it is and what they carry.
## Clicking gear puts it on or takes it off. Near a Workbench, everything worn can
## be repaired at once.

const SLOT_NAMES: Dictionary[StringName, String] = {
	Gear.AXE: "Axe", Gear.PICKAXE: "Pickaxe", Gear.BODY: "Body", Gear.BACK: "Back"
}
const WORN_ICON := preload("res://assets/sprites/Update1_Gear/status_worn.png")
const WORN_ICON_SIDE := 32.0
const SLOT_SIDE := 54.0
const TEXT_WIDTH := 300.0
const BAR_WIDTH := 110.0
const PERCENT_WIDTH := 44.0


## What changes in the row of a slot.
class Row:
	var button: Button
	var title: Label
	var effect: Label
	var condition: ColorBar
	var percent: Label
	var warning: TextureRect


@export var runner: SimulationRunner
@export var build_bar: BuildBar
@export var overview: FactoryOverview
@export var machine_panel: MachinePanel
@export var research_screen: ResearchScreen
@export var map_screen: MapScreen
@export var journal_screen: JournalScreen
@export var workers_screen: WorkersScreen
@export var log_panel: LogPanel
@export var placer: BuildingPlacer

var _gear: Gear
var _rows: Dictionary[StringName, Row] = {}
## What the bag shows, to only replace its slots when that changes.
var _shown: Array = []

@onready var _picture: TextureRect = %Picture
@onready var _slots: VBoxContainer = %Slots
@onready var _weight: Control = %Weight
@onready var _weight_text: Label = %WeightText
@onready var _weight_bar: ColorBar = %WeightBar
@onready var _weight_note: Label = %WeightNote
@onready var _bag: HFlowContainer = %Bag
@onready var _nothing: Label = %Nothing
@onready var _repair_row: Control = %RepairRow
@onready var _repair: Button = %Repair
@onready var _repair_note: Label = %RepairNote


func _ready() -> void:
	_gear = runner.simulation.gear
	(%Title as TitleBar).closed.connect(hide)
	_repair.pressed.connect(_repair_all)
	_picture.material = GearColors.create_material()
	machine_panel.gear_requested.connect(open)
	for slot: StringName in Gear.SLOTS:
		_add_row(slot)
	hide()


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_gear"):
		if visible:
			hide()
		else:
			open()
	elif visible and ["toggle_overview", "toggle_research", "toggle_map", "toggle_journal", "toggle_workers"].any(
		func(action: String) -> bool: return event.is_action_pressed(action)
	):
		hide()
	elif visible and event.is_action_pressed("cancel_build"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	overview.hide()
	machine_panel.close()
	research_screen.hide()
	map_screen.hide()
	journal_screen.hide()
	workers_screen.hide()
	log_panel.close()
	placer.cancel()
	_refresh()
	show()


## One line, such as "Gathers 1.6x as fast".
static func describe_effect(gear: GearDefinition) -> String:
	if gear.speed != 1.0:
		var target: String = "Cuts trees" if gear.slot == Gear.AXE else "Mines and dismantles"
		return "%s %sx as fast" % [target, _format(gear.speed)]
	if gear.warmth_time != 1.0:
		return "Warmth lasts %sx as long" % _format(gear.warmth_time)
	if gear.harm_share != 1.0:
		return "%d%% less damage" % roundi((1.0 - gear.harm_share) * 100.0)
	if gear.radiation_share != 1.0:
		return "%d%% less radiation" % roundi((1.0 - gear.radiation_share) * 100.0)
	return "Carries %d kg" % roundi(gear.carry_kg)


## Up to two digits, but no zeros at the end.
static func _format(number: float) -> String:
	return String.num(number, 2).trim_suffix(".0")


func _refresh() -> void:
	GearColors.update(_picture.material, _gear, &"")
	for slot: StringName in _rows:
		_refresh_row(_rows[slot], slot, _gear.get_worn(slot))
	_refresh_weight()
	_refresh_bag()
	_refresh_repair()


func _refresh_row(row: Row, slot: StringName, piece: Gear.Piece) -> void:
	row.button.disabled = piece == null
	row.button.icon = piece.item.icon if piece != null else null
	row.button.tooltip_text = "Click: take it off" if piece != null else ""
	row.title.text = piece.item.display_name if piece != null else SLOT_NAMES[slot]
	row.title.modulate = Color.WHITE if piece != null else UiColors.DIM
	var can_wear_down: bool = piece != null and _gear.has_wear and piece.item.gear.uses_per_percent > 0
	row.condition.visible = can_wear_down
	row.percent.visible = can_wear_down
	row.warning.visible = piece != null and _gear.is_low(piece)
	row.effect.text = describe_effect(piece.item.gear) if piece != null else "Nothing"
	if can_wear_down:
		var condition: float = piece.get_condition()
		row.condition.value = condition / 100.0
		row.condition.color = UiColors.RED if _gear.is_low(piece) else UiColors.GREEN
		row.percent.text = _format_condition(piece)
		if condition == 0.0:
			row.effect.text = "Worn out: works half as well"


## 100% only when nothing needs a repair.
func _format_condition(piece: Gear.Piece) -> String:
	return "%d%%" % floori(piece.get_condition())


func _refresh_weight() -> void:
	_weight.visible = _gear.has_weight
	_weight_note.visible = _gear.is_overloaded()
	var weight: float = _gear.get_weight()
	var most: float = _gear.get_capacity()
	_weight_text.text = "%s / %d kg" % [String.num(weight, 1), roundi(most)]
	_weight_bar.value = weight / most
	_weight_bar.color = UiColors.RED if _gear.is_overloaded() else UiColors.GOLD
	_weight_note.text = "Too heavy: you walk %d%% slower" % roundi((1.0 - _gear.get_walk_share()) * 100.0)


## New gear in the inventory, then used gear.
func _refresh_bag() -> void:
	var inventory: Inventory = runner.simulation.player_inventory
	var shown: Array = []
	for item: ItemDefinition in ItemCatalog.get_all():
		if item.gear != null and inventory.get_count(item.id) > 0:
			shown.append([item, inventory.get_count(item.id)])
	shown.append_array(_gear.get_kept())
	_nothing.visible = shown.is_empty()
	if shown == _shown:
		return
	_shown = shown
	for child: Node in _bag.get_children():
		_bag.remove_child(child)
		child.queue_free()
	for entry: Variant in shown:
		if entry is Gear.Piece:
			var piece: Gear.Piece = entry
			var slot: ItemSlot = _add_to_bag(piece.item, func() -> void: _gear.wear_kept(piece))
			slot.show_count(1)
			slot.show_text(_format_condition(piece))
		else:
			var item: ItemDefinition = entry[0]
			_add_to_bag(item, func() -> void: _gear.wear(item.id)).show_count(entry[1])


func _add_to_bag(item: ItemDefinition, put_on: Callable) -> ItemSlot:
	var slot := ItemSlot.new(item, true)
	slot.tooltip_text += "\n%s\nClick: put it on" % describe_effect(item.gear)
	slot.clicked.connect(func(_button: MouseButton, _is_all: bool) -> void: put_on.call())
	_bag.add_child(slot)
	return slot


func _refresh_repair() -> void:
	var simulation: Simulation = runner.simulation
	_repair_row.visible = _gear.has_wear
	var cost: Dictionary[StringName, int] = _gear.get_repair_cost()
	var is_near: bool = simulation.can_repair_gear_here()
	var can_pay: bool = simulation.get_missing_items(cost).is_empty()
	_repair.disabled = cost.is_empty() or not is_near or not can_pay
	_repair_note.modulate = UiColors.DIM
	if cost.is_empty():
		_repair_note.text = "Nothing needs a repair"
		return
	_repair_note.text = "Needs %s" % Diagnostics.describe_items(cost)
	if not is_near:
		_repair_note.text += ", at a Workbench"
	elif not can_pay:
		_repair_note.modulate = UiColors.RED


func _repair_all() -> void:
	if runner.simulation.repair_gear():
		build_bar.show_status("Repaired your gear")


func _add_row(slot: StringName) -> void:
	var row := Row.new()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	row.button = Button.new()
	row.button.theme_type_variation = &"Slot"
	row.button.custom_minimum_size = Vector2.ONE * SLOT_SIDE
	row.button.focus_mode = Control.FOCUS_NONE
	row.button.expand_icon = true
	row.button.pressed.connect(func() -> void: _gear.take_off(slot))
	box.add_child(row.button)
	var texts := VBoxContainer.new()
	texts.custom_minimum_size.x = TEXT_WIDTH
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	row.title = Label.new()
	texts.add_child(row.title)
	row.effect = Label.new()
	row.effect.theme_type_variation = &"DimLabel"
	texts.add_child(row.effect)
	box.add_child(texts)
	row.condition = ColorBar.new()
	row.condition.custom_minimum_size.x = BAR_WIDTH
	box.add_child(row.condition)
	row.percent = Label.new()
	row.percent.theme_type_variation = &"StrongLabel"
	row.percent.custom_minimum_size.x = PERCENT_WIDTH
	box.add_child(row.percent)
	row.warning = TextureRect.new()
	row.warning.texture = WORN_ICON
	row.warning.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	row.warning.custom_minimum_size = Vector2.ONE * WORN_ICON_SIDE
	row.warning.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(row.warning)
	_slots.add_child(box)
	_rows[slot] = row
