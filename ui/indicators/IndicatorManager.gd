extends Control
class_name IndicatorManager

## The current action prompt (EventBus.action_message_changed), just below the ship. Which
## piece of scrap a harvest press will cut is marked by its lock (ReadoutLock), not here.
## With a full hold the harvest prompt gives way to HOLD FULL: gems knocked loose would only
## wait in space.
##
## The harvest and resonance meters draw in the same place (group `ship_meters`), so the
## prompt waits until theirs has faded: the two are never up together.
##
## Aboard a derelict (an interior in group `interiors`) it says only what the ship can do
## in there (the interior's `prompt`): nothing out in the frozen world counts.

const PROMPT_SHIP_OFFSET := 26.0  # below the ship's center, in screen px
const BREATH := 0.15  # how far the prompt dims as it breathes

var ship: Ship = null
var camera: Camera2D = null

var _prompt: KeyPrompt
var _prompt_text := ""

func _ready() -> void:
	add_to_group("indicator_manager")
	process_mode = Node.PROCESS_MODE_ALWAYS  # the prompt keeps its place while paused
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_prompt = KeyPrompt.new()
	_prompt.visible = false
	add_child(_prompt)
	EventBus.action_message_changed.connect(_on_action_message_changed)
	if EventBus.is_harvest_available():
		_on_action_message_changed(EventBus.harvest_prompt())

func _on_action_message_changed(message: String) -> void:
	_prompt_text = message

func _process(_delta: float) -> void:
	if not ship:
		ship = get_tree().get_first_node_in_group("ship") as Ship
	if not camera and ship:
		camera = ship.get_node_or_null("Camera2D") as Camera2D
	_place_prompt()

## The derelict interior the ship is flying in, or null. Reached by group, so this panel
## names nothing of the interior's.
func _interior() -> Node:
	return get_tree().get_first_node_in_group("interiors")

## What the prompt says right now: the action; aboard, the interior's.
func prompt_text() -> String:
	var inside := _interior()
	if inside:
		return str(inside.get("prompt"))
	return _prompt_text

## Whether a meter is up under the ship, its fading result included.
func _metering() -> bool:
	return get_tree().get_nodes_in_group("ship_meters").any(
		func(m: Node) -> bool: return m.call("is_showing"))

func _place_prompt() -> void:
	var text := prompt_text()
	var target: Node2D = ship
	var view := camera
	var shown := text != "" and view != null and is_instance_valid(target) and not get_tree().paused \
			and not _metering()
	_prompt.visible = shown
	if not shown:
		return
	_prompt.set_text(text)
	# Soft breathing so it reads as a hint, not a banner
	_prompt.modulate.a = 1.0 - BREATH * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 0.6))
	var viewport_size := get_viewport_rect().size
	var ship_screen := (target.global_position - view.global_position) * view.zoom + viewport_size / 2.0
	var pos := ship_screen + Vector2(-_prompt.size.x / 2.0, PROMPT_SHIP_OFFSET)
	_prompt.position = pos.clamp(Vector2.ZERO, (viewport_size - _prompt.size).max(Vector2.ZERO)).round()
