extends Node2D
class_name ShaftLight

const HOLD := 0.6
const FADE := 1.4
const RADIUS := 2.0
const UNLIT_ALPHA := 0.3
const NEVER := -1.0e9

var lock: GrateLock = null
var _since := NEVER

func _ready() -> void:
	add_to_group("sonar_listeners")
	add_to_group("shaft_lights")

func sonar_point() -> Vector2:
	return global_position

func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	_since = 0.0
	queue_redraw()

func brightness() -> float:
	if lock and lock.is_heard():
		return 1.0
	if _since < 0.0:
		return 0.0
	return clampf(1.0 - (_since - HOLD) / FADE, 0.0, 1.0)

func is_lit() -> bool:
	return brightness() > 0.0

func _process(delta: float) -> void:
	if _since < 0.0 or _since > HOLD + FADE:
		return
	_since += delta
	queue_redraw()

func _draw() -> void:
	var b := brightness()
	draw_circle(Vector2.ZERO, RADIUS + 1.5, Color(Colors.HULL_DARK, 0.9))
	draw_circle(Vector2.ZERO, RADIUS, Color(Colors.RUST_RED, UNLIT_ALPHA).lerp(Colors.MUSTARD, b))
	if b > 0.0:
		draw_circle(Vector2.ZERO, RADIUS * 2.4, Color(Colors.MUSTARD, 0.22 * b))
