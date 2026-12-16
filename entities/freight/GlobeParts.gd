extends RefCounted
class_name GlobeParts

## The three parts of the MALLOW's observation deck that SRV-7's observatory is built from: the
## two halves of its glass (FORE, AFT: which end of SRV-7 each faces once it is up) and the
## gallery between them (GALLERY: the lift shaft, two floors and what is left of a wall). What
## each is called, its shape and how it is drawn, adrift (ScrapBlock.make_part) and up in the
## frame (Observatory). Where they drift is MallowParts; who has which is the ledger's
## (Progress.GLOBE_PARTS_IN, GLOBE_PARTS_UP).
##
## Drawn in the globe's own space: its middle at 0, SRV-7's spine along x, the bow at +x. As
## Freight a part lies with the globe's height along its own x axis (TURN), one Lug on an end.
##
## Names only Colors.

const FORE := "fore"
const AFT := "aft"
const GALLERY := "gallery"
const ALL: Array[String] = [FORE, AFT, GALLERY]

## The globe's radius (Observatory.RADIUS).
const RADIUS := 48.0
const LABELS := {FORE: "GLASS SECTION", AFT: "GLASS SECTION", GALLERY: "DECK SECTION"}
const MASSES := {FORE: 1.8, AFT: 1.8, GALLERY: 2.4}
## How far a half of the glass is shifted off the globe's middle, so it turns about its own.
const HALF_MID := 22.0
## The gallery's half length along the shaft, and its half width across the floors: inside the
## bay's mouth (DorsalClaw.bay_right - bay_left).
const SHAFT_HALF := 45.0
const FLOOR_HALF := 38.0
const _STEPS := 24


static func exists(id: String) -> bool:
	return id in ALL


## The way out of the globe a half faces: 1 toward SRV-7's bow, -1 its stern, 0 the gallery.
static func side(id: String) -> float:
	return 1.0 if id == FORE else (-1.0 if id == AFT else 0.0)


## The turn from the globe's space to the part's own, as Freight.
static func turn(id: String) -> float:
	return PI * 0.5 if id != FORE else -PI * 0.5


## Where the globe's middle is in the part's own space.
static func middle(id: String) -> Vector2:
	return Vector2(0, HALF_MID) if side(id) != 0.0 else Vector2.ZERO


## The part's outline in its own space.
static func outline(id: String) -> PackedVector2Array:
	if side(id) == 0.0:
		return PackedVector2Array([Vector2(-SHAFT_HALF, -8), Vector2(-24, -FLOOR_HALF), Vector2(24, -FLOOR_HALF),
			Vector2(SHAFT_HALF, -8), Vector2(SHAFT_HALF, 8), Vector2(24, FLOOR_HALF), Vector2(-24, FLOOR_HALF), Vector2(-SHAFT_HALF, 8)])
	return Transform2D(turn(id), middle(id)) * _arc(RADIUS, side(id))


static func lug(id: String) -> Vector2:
	return Vector2(-RADIUS + 1.0, HALF_MID - 8.0) if side(id) != 0.0 else Vector2(-SHAFT_HALF - 1.0, 0)


## Draws part `id` on `ci`, in the globe's space. `worn`: as it drifts, cracked and grimy, the
## ring it was bolted up by still on the glass. Otherwise as the crew put it up.
static func draw(ci: CanvasItem, id: String, worn: bool) -> void:
	if side(id) == 0.0:
		_draw_gallery(ci)
	else:
		_draw_half(ci, side(id), worn)


static func _arc(rx: float, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in _STEPS + 1:
		var a := -PI * 0.5 + PI * i / _STEPS
		out.append(Vector2(s * cos(a) * rx, sin(a) * RADIUS))
	return out


static func _draw_half(ci: CanvasItem, s: float, worn: bool) -> void:
	var rim := _arc(RADIUS, s)
	ci.draw_colored_polygon(rim, Color(Colors.BLUE_DARK, 0.5 if worn else 0.35))
	for rx: float in [17.0, 33.0]:
		ci.draw_polyline(_arc(rx, s), Color(Colors.HULL_LIGHT, 0.5), 1.0)
	ci.draw_polyline(rim, Colors.HULL_LIGHT, 1.8)
	var shine := PackedVector2Array()
	for i in 8:
		var a := deg_to_rad(-62.0 + i * 5.0)
		shine.append(Vector2(s * cos(a), sin(a)) * 42.0)
	ci.draw_polyline(shine, Color(Colors.CREAM, 0.35), 3.0 if s < 0.0 or worn else 1.0)
	if not worn:
		return
	for crack: Array in [[Vector2(20, 12), Vector2(27, 20), Vector2(24, 30)], [Vector2(27, 20), Vector2(37, 22)],
			[Vector2(27, 20), Vector2(31, 11)], [Vector2(9, -30), Vector2(14, -22), Vector2(11, -15)]]:
		var line := PackedVector2Array()
		for p: Vector2 in crack:
			line.append(Vector2(p.x * s, p.y))
		ci.draw_polyline(line, Color(Colors.CREAM, 0.45), 0.8)
	var ring := PackedVector2Array([Vector2(-5 * s, -44), Vector2(0, -47), Vector2(0, 47), Vector2(-5 * s, 47), Vector2(-5 * s, -44)])
	ci.draw_colored_polygon(ring.slice(0, 4), Colors.HULL_MID)
	ci.draw_polyline(ring, Colors.HULL_LIGHT, 1.0)
	for i in 9:
		ci.draw_rect(Rect2(-2.5 * s - 0.8, -38.8 + i * 9.5, 1.6, 1.6), Colors.HULL_DARK)


## Two floors off the shaft, a wall still standing between them on one side with its window and
## a bench under it, and the other side torn open.
static func _draw_gallery(ci: CanvasItem) -> void:
	# The wall, ragged where it tore
	var wall := PackedVector2Array([Vector2(-34, -18), Vector2(-6, -18), Vector2(-6, 18), Vector2(-34, 18),
		Vector2(-31, 11), Vector2(-35, 5), Vector2(-30, -3), Vector2(-34, -10)])
	ci.draw_colored_polygon(wall, Colors.HULL_DARK.lerp(Colors.HULL_MID, 0.6))
	ci.draw_polyline(PackedVector2Array([wall[3], wall[4], wall[5], wall[6], wall[7], wall[0]]), Colors.HULL_LIGHT, 1.0)
	ci.draw_line(Vector2(-20, -18), Vector2(-20, 18), Colors.HULL_DARK, 1.0)
	ci.draw_rect(Rect2(-18, -11, 10, 8), Colors.BLUE_DARK)
	ci.draw_rect(Rect2(-18, -11, 10, 8), Colors.HULL_LIGHT, false, 1.0)
	ci.draw_rect(Rect2(-28, 11, 18, 3), Colors.HULL_LIGHT.darkened(0.25))
	for x: float in [-26.0, -13.0]:
		ci.draw_line(Vector2(x, 14), Vector2(x, 18), Colors.HULL_LIGHT.darkened(0.25), 1.0)
	# A stub of wall on the torn side, and its frames bent out
	ci.draw_colored_polygon(PackedVector2Array([Vector2(6, 18), Vector2(6, 2), Vector2(11, 6), Vector2(13, 12), Vector2(20, 18)]),
		Colors.HULL_DARK.lerp(Colors.HULL_MID, 0.6))
	ci.draw_polyline(PackedVector2Array([Vector2(6, 2), Vector2(11, 6), Vector2(13, 12), Vector2(20, 18)]), Colors.HULL_LIGHT, 1.0)
	ci.draw_polyline(PackedVector2Array([Vector2(24, 18), Vector2(25, 8), Vector2(29, 2)]), Colors.HULL_LIGHT, 1.2)
	ci.draw_polyline(PackedVector2Array([Vector2(16, -18), Vector2(17, -10), Vector2(14, -5)]), Colors.HULL_LIGHT, 1.2)
	# The floors: plate with its underside in shadow, broken short on the torn side
	for s: float in [-1.0, 1.0]:
		var end := 34.0 if s > 0.0 else 27.0
		var plate := PackedVector2Array([Vector2(-FLOOR_HALF, s * 18), Vector2(end, s * 18), Vector2(end - 4, s * 21),
			Vector2(end - 1, s * 24), Vector2(-FLOOR_HALF + 3, s * 24)])
		ci.draw_colored_polygon(plate, Colors.HULL_MID)
		ci.draw_line(Vector2(-FLOOR_HALF + 3, s * 23), Vector2(end - 2, s * 23), Colors.HULL_DARK, 1.5)
		plate.append(plate[0])
		ci.draw_polyline(plate, Colors.HULL_LIGHT, 1.0)
		for x: float in [-28.0, -16.0, 14.0]:
			ci.draw_line(Vector2(x, s * 18), Vector2(x, s * 22), Colors.HULL_DARK, 1.0)
	# The shaft and its stopped car
	var shaft := Rect2(-6, -SHAFT_HALF, 12, SHAFT_HALF * 2.0)
	ci.draw_rect(shaft, Colors.HULL_DARK)
	for y: float in [-36.0, -28.0, -8.0, 8.0, 28.0, 36.0]:
		ci.draw_line(Vector2(-6, y), Vector2(6, y), Colors.HULL_MID, 1.0)
	ci.draw_rect(shaft, Colors.HULL_LIGHT, false, 1.2)
	ci.draw_rect(Rect2(-4, -4, 8, 10), Colors.HULL_MID)
	ci.draw_rect(Rect2(-4, -4, 8, 10), Colors.MUSTARD_DARK, false, 1.0)
