extends Node
class_name ResourceManager

## Floating "+N ST" text over the ship: the Stores a scrap block was worth as it went in at
## SRV-7's cargo bay (EventBus.scrap_delivered). Lines still on screen push new ones upward so
## they never overlap.

var _gain_indicator_scene: PackedScene = preload("res://entities/resources/ResourceGainIndicator.tscn")

const STACK_BASE := 30.0  # start above the ship, clear of the harvest meter below it
const STACK_SPACING := 16.0
const X_JITTER := 14.0  # popups scatter sideways a little instead of lining up

var shown: Array[Dictionary] = []  # every line shown: {amount, color, style} (read by playtests)
var _live: Array[ResourceGainIndicator] = []

func _ready() -> void:
	add_to_group("resource_manager")
	EventBus.scrap_delivered.connect(_on_scrap_delivered)

func _on_scrap_delivered(value: int) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship and value > 0:
		show_gain_indicator(value, ship.global_position, "CR", Colors.PRIMARY, "ST")

## `label` is the unit shown after the amount ("" for just the number); `style` picks the pop.
func show_gain_indicator(amount: int, position: Vector2, label: String, color: Color, style: String = "") -> void:
	# With the rest of the UI, so it glows, bands and tears like it
	var main = get_tree().get_first_node_in_group("main")
	var ui: Control = main.get_node_or_null("%UI") if main else null
	if not ui:
		push_error("Could not find Main's UI for resource gain indicator")
		return

	var indicator = _gain_indicator_scene.instantiate() as ResourceGainIndicator
	if not indicator:
		push_error("Failed to instantiate ResourceGainIndicator")
		return

	# A delivery is read at the ship, which keeps flying: pin the text to it.
	indicator.follow = get_tree().get_first_node_in_group("ship") as Node2D
	shown.append({"amount": amount, "color": color, "style": style})
	_live = _live.filter(func(i): return is_instance_valid(i))
	indicator.stack_offset = STACK_BASE + STACK_SPACING * _live.size()
	indicator.x_offset = randf_range(-X_JITTER, X_JITTER)
	_live.append(indicator)
	ui.add_child(indicator)

	# Wait for next frame to ensure _ready() is called and @onready vars are set
	await get_tree().process_frame
	indicator.show_gain(amount, "", position, label, color, style)
