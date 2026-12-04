extends InteriorDressing
class_name TallowDressing

## MV TALLOW's three cargo holds (Derelict01, 45 px cells), put to bed by a crew that had
## time: each hold's number stencilled on its ship-only floor, hazard sills across the
## doorways and the cargo doors, tie-down rails on the bulkheads, and under the bow-side hold
## the crew cabin no one can get into, its bunks stripped, seen only through the floor grate.

const FONT := preload("res://assets/fonts/kongtext.ttf")
const T := 45.0
const DARK := Colors.HULL_DARK
const MID := Colors.HULL_MID
const LIGHT := Colors.HULL_LIGHT
const STRAP := Colors.MUSTARD_DARK
## Each hold's top-left cell, left to right (as the scene's HoldLayouts).
const HOLDS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(8, 1), Vector2i(15, 1)]

func _draw() -> void:
	_stencil("1", HOLDS[0] + Vector2i(0, 0), Vector2(0.5, 1.4))
	_stencil("2", HOLDS[1] + Vector2i(1, 2), Vector2(0.4, 0.8))
	_stencil("3", HOLDS[2] + Vector2i(0, 2), Vector2(0.3, 0.8))
	for h in HOLDS:
		_rails(h)
	# Sills: the left door, the open doorway on the right, the cargo doors underneath
	_sill(Rect2(Vector2(7, 4) * T, Vector2(T, 2 * T)), true)
	_sill(Rect2(Vector2(14, 4) * T, Vector2(T, 2 * T)), true)
	_sill(Rect2(Vector2(10, 8) * T + Vector2(0, T - 8), Vector2(2 * T, 8)), false)
	_cabin()

## A hold's number painted big on its floor, with HOLD over it, at `cell` + `offset` cells.
func _stencil(n: String, cell: Vector2i, offset: Vector2) -> void:
	var at := (Vector2(cell) + offset) * T
	draw_string(FONT, at + Vector2(0, -26), "HOLD", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(Colors.MUSTARD_PALE, 0.7))
	draw_string(FONT, at, n, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(Colors.MUSTARD_PALE, 0.55))

## Tie-down rails along the hold's top bulkhead, a strap ring every other cell.
func _rails(origin: Vector2i) -> void:
	var top := Vector2(origin) * T
	_line(top.x + 4, top.y + 4, top.x + 6 * T - 4, top.y + 4, LIGHT, 2.0)
	for k in 3:
		var c := Vector2(top.x + (k * 2 + 1) * T, top.y + 9)
		draw_arc(c, 4.0, 0, TAU, 10, STRAP, 1.5)

## Hazard chevrons across a sill (`across` true: a doorway in a side bulkhead).
func _sill(r: Rect2, across: bool) -> void:
	var w := 8.0
	var band := Rect2(r.get_center().x - w * 0.5, r.position.y, w, r.size.y) if across else r
	draw_rect(band, DARK)
	var step := 10.0
	var length := band.size.y if across else band.size.x
	var k := 0.0
	while k < length:
		var a := band.position + (Vector2(0, k) if across else Vector2(k, 0))
		var b := a + (Vector2(w, 5) if across else Vector2(5, w))
		draw_line(a, b, Colors.MUSTARD_DARK, 2.0)
		k += step

## The crew cabin under hold 3 (cells 16-19, rows 10-11): two stripped bunks, a locker, a
## stool, and the cable to the switch (the switch itself is the GrateLock).
func _cabin() -> void:
	var o := Vector2(16, 10) * T
	_box(Rect2(o + Vector2(4, 4), Vector2(78, 14)), MID)
	_box(Rect2(o + Vector2(4, 22), Vector2(78, 14)), MID)
	draw_rect(Rect2(o + Vector2(8, 7), Vector2(18, 8)), Color(Colors.MUSTARD_PALE, 0.5))
	_box(Rect2(o + Vector2(146, 4), Vector2(30, 40)), DARK)
	_line(o.x + 168, o.y + 20, o.x + 168, o.y + 30, LIGHT, 2.0)
	_box(Rect2(o + Vector2(12, 60), Vector2(16, 16)), MID, 1.0)
	draw_string(FONT, o + Vector2(96, 16), "CREW", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(Colors.MUSTARD_PALE, 0.6))
	# Cable from the bunks' panel to the switch
	_line(o.x + 82, o.y + 30, o.x + 112, o.y + 30, STRAP, 1.5)
	_line(o.x + 112, o.y + 30, o.x + 112, o.y + 52, STRAP, 1.5)

# --- Pieces ---------------------------------------------------------------------

func _line(x0: float, y0: float, x1: float, y1: float, color := DARK, width := 1.5) -> void:
	draw_line(Vector2(x0, y0), Vector2(x1, y1), color, width)

func _box(r: Rect2, fill: Color, width := 1.5) -> void:
	draw_rect(r, fill)
	draw_rect(r, LIGHT, false, width)
