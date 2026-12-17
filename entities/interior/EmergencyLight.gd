extends Node2D
class_name EmergencyLight

@export var radius := 190.0
@export var strength := 1.4
@export var color := Colors.RUST_RED
@export var flicker := true
@export var bar := true
@export var door := 0

var door_node: Door = null

var _t := 0.0

func _ready() -> void:
	add_to_group("emergency_lights")
	_t = fmod(absf(position.x) * 0.37 + absf(position.y) * 0.11, 20.0)

func _process(delta: float) -> void:
	_t += delta
	if bar:
		queue_redraw()

func brightness() -> float:
	if not flicker:
		return 1.0
	var b := 0.75 + 0.25 * sin(_t * 1.1)
	if sin(_t * 5.9) > 0.96 and sin(_t * 0.7) > 0.0:
		b *= 0.3
	return b

func current_color() -> Color:
	if door_node and door_node.is_opening():
		return Colors.SIGNAL_GREEN
	return color

func _draw() -> void:
	if not bar:
		return
	var c := Colors.SIGNAL_GREEN if door_node and door_node.is_opening() else Colors.RUST_RED
	draw_rect(Rect2(-6, -2, 12, 4), Color(c, 0.35 + 0.65 * brightness()))
