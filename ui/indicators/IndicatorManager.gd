extends Control
class_name IndicatorManager

const PROMPT_SHIP_OFFSET := 26.0
const BREATH := 0.15

var ship: Ship = null
var camera: Camera2D = null

var _prompt: KeyPrompt
var _prompt_text := ""

func _ready() -> void:
	add_to_group("indicator_manager")
	process_mode = Node.PROCESS_MODE_ALWAYS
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

func _interior() -> Node:
	return get_tree().get_first_node_in_group("interiors")

func prompt_text() -> String:
	var inside := _interior()
	if inside:
		return str(inside.get("prompt"))
	return _prompt_text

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
	_prompt.modulate.a = 1.0 - BREATH * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 0.6))
	var viewport_size := get_viewport_rect().size
	var ship_screen := (target.global_position - view.global_position) * view.zoom + viewport_size / 2.0
	var pos := ship_screen + Vector2(-_prompt.size.x / 2.0, PROMPT_SHIP_OFFSET)
	_prompt.position = pos.clamp(Vector2.ZERO, (viewport_size - _prompt.size).max(Vector2.ZERO)).round()
