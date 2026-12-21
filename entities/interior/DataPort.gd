extends Node2D
class_name DataPort

signal unlocked

const OPEN_DELAY := 0.9
const LIGHT_RADIUS := 110.0
const LIGHT_OUT := 14.0
const LIGHT_STRENGTH := 0.8
const BEAT := 2.5
const PLATE := Color(0.34, 0.318, 0.259)
const PLATE_EDGE := Color(0.62, 0.584, 0.478)
const FUNNEL := [Vector2(-15, 0), Vector2(15, 0), Vector2(8, 11), Vector2(-8, 11)]
const FINGER := [Vector2(15, 0), Vector2(23, 0), Vector2(21, -11), Vector2(16, -14)]

var door: Door = null
var lamp: Material = null
var _unlocked := false
var _open_in := -1.0
var _t := 0.0

func _ready() -> void:
	add_to_group("data_ports")
	var body := Node2D.new()
	body.name = "Body"
	body.material = lamp
	body.show_behind_parent = true
	body.draw.connect(_draw_body.bind(body))
	add_child(body)

func is_unlocked() -> bool:
	return _unlocked

func set_unlocked_quietly() -> void:
	_unlocked = true

func unlock() -> void:
	if _unlocked:
		return
	_unlocked = true
	_open_in = OPEN_DELAY
	Sfx.play(&"grate_unlock")
	unlocked.emit()

func out() -> Vector2:
	return Vector2.UP.rotated(global_rotation)

func seat() -> Transform2D:
	return Transform2D((-out()).angle(), global_position + out() * (Ship.NOSE.x + 3.0))

func light_color() -> Color:
	return Colors.TERM

func light() -> Vector4:
	var at := global_position + out() * LIGHT_OUT
	return Vector4(at.x, at.y, LIGHT_RADIUS, LIGHT_STRENGTH * glow())

func glow() -> float:
	return 0.82 + 0.18 * sin(_t * BEAT)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _open_in < 0.0:
		return
	_open_in -= delta
	if _open_in <= 0.0:
		_open_in = -1.0
		if door:
			door.open()

func _draw_body(on: Node2D) -> void:
	var plate := Rect2(-40, 0, 80, 18)
	on.draw_rect(plate, PLATE)
	on.draw_rect(plate, PLATE_EDGE, false, 1.5)
	on.draw_colored_polygon(PackedVector2Array(FUNNEL), Colors.SPACE)
	for side: float in [-1.0, 1.0]:
		var finger := Transform2D(0.0, Vector2(side, 1.0), 0.0, Vector2.ZERO) * PackedVector2Array(FINGER)
		on.draw_colored_polygon(finger, PLATE_EDGE)
		on.draw_polyline(finger + PackedVector2Array([finger[0]]), Colors.HULL_DARK, 1.0)
		for k in 3:
			var at := Vector2(side * (24.0 - k * 2.0), -26.0 - k * 12.0)
			on.draw_polyline(PackedVector2Array([at, at + Vector2(-side * 6.0, 6.0)]), Colors.MUSTARD_DARK, 2.0)

func _draw() -> void:
	var b := glow()
	draw_rect(Rect2(-7, 7, 14, 4), Color(Colors.TERM, 0.25 * b))
	for k in 3:
		draw_rect(Rect2(-6 + k * 5, 8, 2, 2), Color(Colors.TERM_HIGH, b))
	var lamp_color := Colors.SIGNAL_GREEN if _unlocked else Colors.RUST_RED
	for side: float in [-1.0, 1.0]:
		draw_rect(Rect2(side * 30.0 - 4.0, 7, 8, 4), Color(lamp_color, b))
