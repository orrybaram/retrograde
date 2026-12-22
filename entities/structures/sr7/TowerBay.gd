extends Node2D
class_name TowerBay

const HALF := 58.0
const DOOR_TIME := 0.7
const LEAF_DEPTH := 10.0
const BEAM_LENGTH := 150.0
const FRAME := Rect2(-30, -62, 30, 124)
const LAMPS: Array[Vector2] = [Vector2(4, -HALF - 9.0), Vector2(4, -HALF - 21.0)]

var wanted := false
var lined_up := false
var beam := 0.0
var open := 0.0


func _ready() -> void:
	z_index = 1


func reset() -> void:
	wanted = false
	lined_up = false
	beam = 0.0
	open = 0.0


func _process(delta: float) -> void:
	open = move_toward(open, 1.0 if wanted else 0.0, delta / DOOR_TIME)
	queue_redraw()


func _draw() -> void:
	draw_rect(FRAME, Colors.HULL_MID)
	draw_rect(FRAME, Colors.HULL_LIGHT, false, 1.5)
	draw_line(Vector2(-23, -HALF + 14.0), Vector2(-23, HALF - 14.0), Colors.HULL_DARK, 2.0)
	for s: float in [-1.0, 1.0]:
		draw_circle(Vector2(-23, s * (HALF - 6.0)), 2.5, Colors.MUSTARD_DARK)
	if beam > 0.01:
		_draw_beam()
	draw_rect(Rect2(-LEAF_DEPTH, -HALF, LEAF_DEPTH, HALF * 2.0), Colors.SPACE)
	var leaf := HALF * (1.0 - open * open * (3.0 - 2.0 * open))
	if leaf > 0.5:
		_draw_leaf(-HALF, leaf, leaf - minf(12.0, leaf))
		_draw_leaf(HALF - leaf, leaf, 0.0)
	for s: float in [-1.0, 1.0]:
		var jamb := Rect2(-12, HALF if s > 0.0 else -HALF - 5.0, 15, 5)
		draw_rect(jamb, Colors.HULL_DARK)
		draw_rect(jamb, Colors.HULL_LIGHT, false, 1.0)
	for at in LAMPS:
		draw_circle(at, 5.0, Colors.HULL_DARK)
		if lined_up:
			draw_circle(at, 7.0, Color(Colors.SAGE, 0.18))
		draw_circle(at, 3.4, Colors.SAGE if lined_up else Colors.MUSTARD_DARK)


func _draw_leaf(top: float, tall: float, edge: float) -> void:
	draw_rect(Rect2(-LEAF_DEPTH, top, LEAF_DEPTH, tall), Colors.HULL_MID)
	draw_rect(Rect2(-2, top, 2, tall), Colors.HULL_LIGHT)
	draw_rect(Rect2(-LEAF_DEPTH, top + edge, LEAF_DEPTH - 2.0, minf(12.0, tall)), Color(Colors.PRIMARY, 0.55))


func _draw_beam() -> void:
	var base := Color(Colors.PRIMARY, 0.16 * beam)
	var gone := Color(Colors.PRIMARY, 0.0)
	draw_polygon(PackedVector2Array([
		Vector2(0, -HALF), Vector2(0, HALF),
		Vector2(BEAM_LENGTH, HALF + 14.0), Vector2(BEAM_LENGTH, -HALF - 14.0),
	]), PackedColorArray([base, base, gone, gone]))
