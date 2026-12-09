extends StationGoodLook
class_name BarRing

## The bar (StationGoods.BAR): a ring module set into SRV-7's spine where the last crew module
## (the med bay) meets the observatory globe. It stands taller across the spine than the
## collar it sits on, in the station's hull greys with a light edge and a dark shade line, and
## a band of warm windows, yellow and orange, down its face.
##
## It lives in the Observatory, drawn over the collar and under the glass, so the globe's rim
## sits just in front of its fore edge. Its aft edge laps over the med bay's end a little.
## Look only: the station's collision keeps the collar's width here.

## The ring's aft and fore edges and half its height across the spine (px, the Observatory's
## frame: the med bay ends at x 0, the globe's rim starts at x 7).
const AFT := -6.0
const FORE := 8.0
const HALF := 44.0
## How far the corners are cut, like the crew modules'.
const CHAMFER := 3.0
## The window band down the ring's face: two columns of windows (x off the ring's aft edge),
## WINDOWS to a column, each WINDOW_W by WINDOW_H px, one every WINDOW_STEP px, on a dark
## backing, centred on the spine.
const WINDOW_COLUMNS: Array[float] = [3.0, 9.0]
const WINDOWS := 10
const WINDOW_W := 2.0
const WINDOW_H := 4.0
const WINDOW_STEP := 7.0

## The hull's colours, as the crew modules have them, and the windows'.
const FILL := Colors.HULL_MID
const EDGE := Colors.HULL_LIGHT
const SHADE := Colors.HULL_DARK
const WARM: Array[Color] = [Colors.YELLOW, Colors.ORANGE]


func _init() -> void:
	good = StationGoods.BAR


func _draw() -> void:
	var w := FORE - AFT
	var outline := PackedVector2Array([
		Vector2(AFT + CHAMFER, -HALF), Vector2(FORE - CHAMFER, -HALF), Vector2(FORE, -HALF + CHAMFER),
		Vector2(FORE, HALF - CHAMFER), Vector2(FORE - CHAMFER, HALF), Vector2(AFT + CHAMFER, HALF),
		Vector2(AFT, HALF - CHAMFER), Vector2(AFT, -HALF + CHAMFER)])
	draw_colored_polygon(outline, FILL)
	# the shade line near each end, as the crew modules' panel lines
	draw_rect(Rect2(AFT + 1.0, -HALF + 4.0, w - 2.0, 1.5), SHADE)
	draw_rect(Rect2(AFT + 1.0, HALF - 6.0, w - 2.0, 2.0), SHADE)
	# the window band: a dark backing, the windows on it, yellow and orange in turn
	var tall := WINDOWS * WINDOW_STEP - (WINDOW_STEP - WINDOW_H)
	var top := -roundf(tall * 0.5)
	draw_rect(Rect2(AFT + 2.0, top - 2.0, w - 4.0, tall + 4.0), SHADE)
	for row in WINDOWS:
		for c in WINDOW_COLUMNS.size():
			var at := Vector2(AFT + WINDOW_COLUMNS[c], top + row * WINDOW_STEP)
			draw_rect(Rect2(at, Vector2(WINDOW_W, WINDOW_H)), WARM[(row + c) % 2])
	outline.append(outline[0])
	draw_polyline(outline, EDGE, 1.5)
