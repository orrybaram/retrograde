extends Node

signal harvest_available_changed(can_harvest: bool)

signal action_message_changed(message: String)

signal ship_respawned()

signal planets_restored()

# Keep at least one gameplay class_name before radio_message_requested to avoid a boot load-order cycle through RobotRadio.
signal harvest_began(scrap: ScrapNode)

signal harvest_hit(node: Node, grade: HarvestTiming.Grade, gem_ids: Array[String], final: bool)

signal sonar_pulsed(origin: Vector2)

signal freight_answered()

signal seeds_stored()

signal globe_part_stored(id: String)

signal freight_clamped(freight: Node)

signal scrap_swept()

signal readout_read(readout: Node, rows: Array)

signal planet_scanned(planet: Planet)

signal radio_message_requested(conversation: RadioConversation)

signal scrap_delivered(value: int)
signal artifact_stored(tallow: bool)

signal section_seated(id: String)

signal stone_fitted(id: int, powered: bool)

signal gate_identified(gate: Node2D)

signal core_started()

signal ship_damaged(amount: float, severity: float)

signal ship_log_written(entry: Dictionary, cue: bool)

signal day_started(day: int)

signal sky_event_began(event: int, day: int)

signal progress_marked(kind: String, key: String)

signal prologue_stage_changed(stage: int)

signal storm_hit

signal tally_read(stage: int, beat_dalla: bool)

signal cell_level_changed(level: int)

signal credits_gained(amount: int, screen_from: Vector2)

signal gear_fitted(id: String)

signal station_goods_bought(id: String)

var _harvestable_nodes: Dictionary = {}
var _registered_nodes: Dictionary = {}

func register_resource_node(resource_node: ScrapNode) -> void:
	if not resource_node:
		return

	if _registered_nodes.has(resource_node):
		return

	var callable = func(can_harvest: bool):
		_on_resource_can_harvest_changed(resource_node, can_harvest)

	resource_node.can_harvest_changed.connect(callable)

	_registered_nodes[resource_node] = callable

	_cleanup_invalid_nodes()

func unregister_resource_node(resource_node: ScrapNode) -> void:
	if not resource_node:
		return

	if _registered_nodes.has(resource_node):
		var callable = _registered_nodes[resource_node]
		if resource_node.can_harvest_changed.is_connected(callable):
			resource_node.can_harvest_changed.disconnect(callable)

	_registered_nodes.erase(resource_node)
	_harvestable_nodes.erase(resource_node)
	_check_harvest_state()

func _on_resource_can_harvest_changed(resource_node: ScrapNode, can_harvest: bool) -> void:
	if can_harvest:
		_harvestable_nodes[resource_node] = true
	else:
		_harvestable_nodes.erase(resource_node)

	_check_harvest_state()


func _check_harvest_state() -> void:
	_cleanup_invalid_nodes()
	var can_harvest = not _harvestable_nodes.is_empty()
	harvest_available_changed.emit(can_harvest)

	action_message_changed.emit(harvest_prompt() if can_harvest else "")

func harvest_prompt() -> String:
	return action_prompt(Loc.t(&"PROMPT_HARVEST"))

func action_prompt(verb: String) -> String:
	return key_prompt("action", verb)

func key_prompt(action: String, verb: String) -> String:
	return "%s\n[%s]" % [verb, _key_label(action)]

func inline_key_prompt(action: String, verb: String) -> String:
	return "[%s] %s" % [_key_label(action), verb]

func prompt_row(prompts: Array[String]) -> String:
	return "\n\n".join(prompts)

func _key_label(action: String) -> String:
	return Controls.label(action)

func _cleanup_invalid_nodes() -> void:
	for node in _harvestable_nodes.keys():
		if not is_instance_valid(node):
			_harvestable_nodes.erase(node)

	for node in _registered_nodes.keys():
		if not is_instance_valid(node):
			_registered_nodes.erase(node)

func is_harvest_available() -> bool:
	_cleanup_invalid_nodes()
	return not _harvestable_nodes.is_empty()
