extends Node
class_name ResourceManager

var _gain_indicator_scene: PackedScene = preload("res://entities/resources/ResourceGainIndicator.tscn")

const STACK_BASE := 30.0
const STACK_SPACING := 16.0
const X_JITTER := 14.0

var shown: Array[Dictionary] = []
var _live: Array[ResourceGainIndicator] = []

func _ready() -> void:
	add_to_group("resource_manager")

func show_gain_indicator(amount: int, position: Vector2, label: String, color: Color, style: String = "") -> void:
	var main = get_tree().get_first_node_in_group("main")
	var ui: Control = main.get_node_or_null("%UI") if main else null
	if not ui:
		push_error("Could not find Main's UI for resource gain indicator")
		return

	var indicator = _gain_indicator_scene.instantiate() as ResourceGainIndicator
	if not indicator:
		push_error("Failed to instantiate ResourceGainIndicator")
		return

	indicator.follow = get_tree().get_first_node_in_group("ship") as Node2D
	shown.append({"amount": amount, "color": color, "style": style})
	_live = _live.filter(func(i): return is_instance_valid(i))
	indicator.stack_offset = STACK_BASE + STACK_SPACING * _live.size()
	indicator.x_offset = randf_range(-X_JITTER, X_JITTER)
	_live.append(indicator)
	ui.add_child(indicator)

	await get_tree().process_frame
	indicator.show_gain(amount, "", position, label, color, style)
