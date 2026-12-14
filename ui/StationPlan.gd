class_name StationPlan
extends TerminalDrawing

## SRV-7 from above, bow to the right, beside the core console's readout (CoreTerminal). A piece
## still out is dotted and named in the place it belongs; one that is home is part of the hull.

## Px to a station unit, and where the plan's middle sits, of the drawing.
const SCALE := 0.345
const MIDDLE := Vector2(348, 300)

## The hull without the four pieces that come off it, in station units.
const HULL: PackedVector2Array = [
	Vector2(-555, -26), Vector2(-501, -26), Vector2(-501, -74), Vector2(-107, -74), Vector2(-107, -26), Vector2(-55, -26),
	Vector2(-55, -55), Vector2(55, -55), Vector2(55, -26), Vector2(85, -26), Vector2(85, -75), Vector2(415, -75),
	Vector2(415, -26), Vector2(422, -26), Vector2(422, -48), Vector2(518, -48), Vector2(518, -26), Vector2(555, -26),
	Vector2(555, -55), Vector2(745, -55), Vector2(745, 55), Vector2(555, 55), Vector2(555, 26), Vector2(518, 26),
	Vector2(518, 48), Vector2(422, 48), Vector2(422, 26), Vector2(415, 26), Vector2(415, 75), Vector2(85, 75),
	Vector2(85, 26), Vector2(55, 26), Vector2(55, 55), Vector2(-55, 55), Vector2(-55, 26), Vector2(-107, 26),
	Vector2(-107, 74), Vector2(-501, 74), Vector2(-501, 26), Vector2(-555, 26), Vector2(-555, 150), Vector2(-739, 150),
	Vector2(-739, 26), Vector2(-747, 26), Vector2(-747, 194), Vector2(-819, 194), Vector2(-819, 60), Vector2(-823, 60),
	Vector2(-823, 124), Vector2(-953, 124), Vector2(-953, -64), Vector2(-823, -64), Vector2(-823, -60), Vector2(-819, -60),
	Vector2(-819, -194), Vector2(-747, -194), Vector2(-747, -26), Vector2(-739, -26), Vector2(-739, -290), Vector2(-555, -290),
]
## The tower, the hold and the fore section.
const ROOMS: Array[Rect2] = [Rect2(-739, -290, 184, 440), Rect2(-501, -74, 394, 148), Rect2(85, -75, 330, 150)]

## Each piece that comes off (Sections), in station units, the spot its name points at, and
## where the name goes, px in the drawing.
const PIECES := {
	Sections.FUEL_TANK: {"outline": [Vector2(-953, -124), Vector2(-823, -124), Vector2(-823, -64), Vector2(-953, -64)],
		"spot": Vector2(-888, -124), "to": Vector2(64, 160), "side": Side.CENTER},
	Sections.SOLAR_ARRAY: {"outline": [Vector2(-25, -225), Vector2(25, -225), Vector2(25, -55), Vector2(-25, -55)],
		"spot": Vector2(25, -180), "to": Vector2(408, 180), "side": Side.LEFT},
	Sections.DORSAL_ARM: {"outline": [Vector2(-690, -290), Vector2(-620, -290), Vector2(-620, -420), Vector2(-420, -470),
		Vector2(-410, -440), Vector2(-585, -400), Vector2(-585, -290)],
		"spot": Vector2(-500, -440), "to": Vector2(238, 90), "side": Side.LEFT},
	Sections.SOLAR_ARRAY_2: {"outline": [Vector2(-25, 55), Vector2(25, 55), Vector2(25, 225), Vector2(-25, 225)],
		"spot": Vector2(25, 180), "to": Vector2(408, 430), "side": Side.LEFT},
}
## The lower wing was never off, only knocked askew: how far, and about which point.
const ASKEW := 0.2
const HINGE := Vector2(0, 55)

## What is still out, by its name (CoreHousing.missing_pieces).
var missing := PackedStringArray()


func show_missing(pieces: PackedStringArray) -> void:
	missing = pieces
	redraw()


func _lines(c: CanvasItem) -> void:
	grid(c)
	var put := Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, MIDDLE)
	_insides(c, put)
	path(c, put * HULL, Colors.TERM, true)
	path(c, put * box(Rect2(-55, -55, 110, 110)), Colors.TERM, true)
	for id in PIECES:
		var piece: Dictionary = PIECES[id]
		var outline := PackedVector2Array(piece["outline"])
		if not missing.has(Sections.label(id)):
			path(c, put * outline, Colors.TERM, true)
			continue
		if id == Sections.SOLAR_ARRAY_2:
			path(c, put * (Transform2D(ASKEW, HINGE) * (Transform2D(0.0, -HINGE) * outline)), Colors.TERM_HIGH, true)
		dashes(c, put * outline, Colors.TERM_HIGH, DOT, true)
		tag(c, put * (piece["spot"] as Vector2), piece["to"], Sections.label(id), Colors.TERM_HIGH, piece["side"])


## The bulkheads, dim.
func _insides(c: CanvasItem, put: Transform2D) -> void:
	for room in ROOMS:
		path(c, put * box(room), Colors.TERM_DIM, true)
	var walls: Array[PackedVector2Array] = [[Vector2(620, -55), Vector2(620, 55)]]
	for i in range(1, 6):
		walls.append(PackedVector2Array([Vector2(-501 + i * 65.6, -74), Vector2(-501 + i * 65.6, 74)]))
	for i in range(1, 3):
		walls.append(PackedVector2Array([Vector2(85 + i * 110, -75), Vector2(85 + i * 110, 75)]))
	for i in range(1, 4):
		walls.append(PackedVector2Array([Vector2(-739, -290 + i * 110), Vector2(-555, -290 + i * 110)]))
	for wall in walls:
		path(c, put * wall, Colors.TERM_DIM)
	path(c, circle(put * Vector2(470, 0), 44.0 * SCALE), Colors.TERM_DIM)
