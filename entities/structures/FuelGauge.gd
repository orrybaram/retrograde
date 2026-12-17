extends Node2D
class_name FuelGauge

const SLOT := Rect2(8.0, -95.0, 102.0, 7.0)
const TICKS := 4
const TICK_LENGTH := 3.0
const EASE_TIME := 1.2

var level := 0.0:
	set(v):
		level = clampf(v, 0.0, 1.0)
		queue_redraw()
var shown := 0.0

func _process(delta: float) -> void:
	if not is_equal_approx(shown, level):
		shown = move_toward(shown, level, delta / EASE_TIME)
		queue_redraw()

func snap(v: float) -> void:
	level = v
	shown = level
	queue_redraw()

func fill_rect() -> Rect2:
	var inner := SLOT.grow(-1.5)
	return Rect2(inner.position, Vector2(inner.size.x * shown, inner.size.y))

func _draw() -> void:
	draw_rect(SLOT, Colors.HULL_DARK)
	draw_rect(SLOT.grow(-1.0), Colors.SPACE_BG)
	var fill := fill_rect()
	if fill.size.x > 0.0:
		draw_rect(fill, Colors.PRIMARY)
	for i in TICKS + 1:
		var x := SLOT.position.x + SLOT.size.x * float(i) / TICKS
		var color := Colors.PRIMARY_DIM if i > 0 else Colors.PRIMARY
		draw_line(Vector2(x, SLOT.end.y), Vector2(x, SLOT.end.y + TICK_LENGTH), color, 1.0)
