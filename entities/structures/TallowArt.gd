extends Node2D
class_name TallowArt

## How the big derelict looks from outside (BigDerelict): MV TALLOW, a long-haul cargo carrier
## built by the same hands as EREBVS (flat plates, seams, ringed necks, hazard stripes) and
## dead: no lit window, most of its cargo slots empty with their clamps open. Drawn from the
## side, bow to +X, in the derelict's local px. Stern to bow: engines, the drive section, three
## equal container holds (the middle one's cargo doors hanging open underneath: the way in;
## the crew cabin hung below the bow one as a sealed pod), the tapered neck, the front section
## and its antenna.
##
## Looks only: the solid shape is BigDerelict.HULL. The solar panels are not in it (the ship
## flies over them), so they are drawn under everything else.
##
## Wear, dead cells and loose straps come off a generator of their own (never RNG.rng).

const FONT := preload("res://assets/fonts/kongtext.ttf")
const PAINT := 0.6
const DARK := Colors.HULL_DARK
const MID := Colors.HULL_MID
const LIGHT := Colors.HULL_LIGHT

## Solar panels: [rect, above the hull, share of cells dead]. The post runs to the hull.
const PANELS := [
	[Rect2(-1030, -770, 172, 440), true, 0.16], [Rect2(-838, -770, 138, 440), true, 0.3],
	[Rect2(-1030, 330, 172, 440), false, 0.2], [Rect2(-838, 330, 138, 440), false, 0.1],
	[Rect2(814, -640, 140, 330), true, 0.42], [Rect2(814, 322, 140, 450), false, 0.12],
]
const POST := 92.0
## The three container holds, stern to bow, each HOLD_W long and HOLD_H either side of the
## middle; a ringed neck between each.
const HOLDS := [-588.0, -149.0, 290.0]
const HOLD_W := 356.0
const HOLD_H := 236.0
## Containers adrift by the hull, left by whoever picked it over first: [centre, size, turn
## (degrees), empty]. The empty one has its doors swung open and nothing inside. They are solid
## (BigDerelict builds them a plate each from flotsam_outline()), held still like the hull.
const FLOTSAM := [
	[Vector2(-340, 440), Vector2(190, 136), 14.0, true],
	[Vector2(-590, 400), Vector2(130, 104), -32.0, false],
	[Vector2(-420, -370), Vector2(184, 136), -8.0, false],
	[Vector2(440, -385), Vector2(184, 136), 21.0, false],
]
## The crew cabin's pod, hung under the bow hold, local px (it is in BigDerelict.HULL too).
const POD := [Vector2(328, 232), Vector2(612, 232), Vector2(604, 258), Vector2(578, 328), Vector2(366, 328), Vector2(342, 294)]

var _rng := RandomNumberGenerator.new()

func _draw() -> void:
	_rng.seed = 113
	for p in PANELS:
		_panel(p[0], p[1], p[2])
	_engines()
	_neck(-690, 100, 196)
	_neck(-228, 79, 200)
	_neck(211, 79, 200)
	_drive()
	_stern_hold()
	_middle_hold()
	_bow_hold()
	_front()
	for f in FLOTSAM:
		_adrift(f[0], f[1], f[2], f[3])

# --- The sections --------------------------------------------------------------

func _engines() -> void:
	for y: float in [-145.0, 0.0, 145.0]:
		_plate([Vector2(-1200, y - 26), Vector2(-1260, y - 48), Vector2(-1260, y + 48), Vector2(-1200, y + 26)], DARK)
		_seam(-1219, y - 33, -1219, y + 33, LIGHT, 1.0)
		_seam(-1241, y - 41, -1241, y + 41, LIGHT, 1.0)
	_box(Rect2(-1208, -205, 48, 410), DARK)
	_seam(-1184, -200, -1184, 200, MID, 5.0)

func _drive() -> void:
	_module(-1160, 470, 246)
	_radiator(Rect2(-1120, -190, 150, 150))
	_radiator(Rect2(-1120, 40, 150, 150))
	_hazard(Rect2(-900, 200, 180, 8))
	_paint(Vector2(-930, 20), 24)

## One of the three container holds, all alike: HOLD_W long from `x`, flanged at both ends.
func _hold(x: float) -> void:
	_module(x, HOLD_W, HOLD_H)
	_flange(x - 4, 256)
	_flange(x + HOLD_W + 4, 256)

func _stern_hold() -> void:
	var x: float = HOLDS[0]
	_hold(x)
	_bay(Rect2(x + 28, -196, 300, 150))
	_container(Rect2(x + 46, -178, 136, 114))
	_slot(Rect2(x + 192, -178, 118, 114))
	_hazard(Rect2(x + 28, -40, 300, 8))
	_bay(Rect2(x + 28, 30, 300, 150))
	_slot(Rect2(x + 46, 48, 264, 114))
	_hazard(Rect2(x + 28, 186, 300, 8))

## The way in: its cargo doors hang open underneath, the dark of the hold above them.
func _middle_hold() -> void:
	var x: float = HOLDS[1]
	_hold(x)
	_bay(Rect2(x + 28, -196, 300, 176))
	_slot(Rect2(x + 46, -176, 128, 136))
	_slot(Rect2(x + 182, -176, 128, 136))
	_hazard(Rect2(x + 28, -14, 300, 8))
	var m := x + HOLD_W / 2.0
	var mouth := PackedVector2Array([Vector2(m - 100, 238), Vector2(m - 100, 140), Vector2(m - 70, 118), Vector2(m + 70, 118), Vector2(m + 100, 140), Vector2(m + 100, 238)])
	draw_colored_polygon(mouth, Colors.SPACE)
	draw_polyline(mouth, LIGHT, 2.0)
	draw_polyline(PackedVector2Array([Vector2(m - 86, 232), Vector2(m - 86, 148), Vector2(m - 64, 130), Vector2(m + 64, 130), Vector2(m + 86, 148), Vector2(m + 86, 232)]), MID, 3.0)
	_seam(m - 86, 180, m + 86, 180, MID, 2.0)
	_plate([Vector2(m - 106, 232), Vector2(m - 90, 232), Vector2(m - 126, 322), Vector2(m - 142, 316)], MID)
	_plate([Vector2(m + 106, 232), Vector2(m + 90, 232), Vector2(m + 126, 322), Vector2(m + 142, 316)], MID)
	_hazard(Rect2(x + 16, 212, 52, 8))
	_hazard(Rect2(x + HOLD_W - 68, 212, 52, 8))
	for i in 2:
		var y := 296.0 + i * 16.0
		draw_polyline(PackedVector2Array([Vector2(m - 17, y), Vector2(m, y - 11), Vector2(m + 17, y)]), Color(Colors.MUSTARD, 0.8 - i * 0.3), 2.5)

## The crew cabin hangs under it, a sealed pod: dead windows, its hatch dogged shut.
func _bow_hold() -> void:
	var x: float = HOLDS[2]
	_hold(x)
	_bay(Rect2(x + 28, -196, 300, 150))
	_slot(Rect2(x + 46, -178, 264, 114))
	_hazard(Rect2(x + 28, -40, 300, 8))
	_bay(Rect2(x + 28, 30, 300, 150))
	_slot(Rect2(x + 46, 48, 118, 114))
	_container(Rect2(x + 174, 48, 136, 114))
	_hazard(Rect2(x + 28, 186, 300, 8))
	_plate(POD, MID)
	_seam(x + 56, 286, x + 296, 286)
	_seam(x + 150, 236, x + 150, 328)
	_seam(x + 236, 236, x + 236, 328)
	_windows(Vector2(x + 76, 256), 4)
	_windows(Vector2(x + 166, 256), 4)
	# The hatch, sealed: a dark door with its bars across
	_box(Rect2(x + 252, 294, 34, 30), DARK, 1.5)
	_seam(x + 252, 304, x + 286, 304, Colors.MUSTARD_DARK, 2.5)
	_seam(x + 252, 314, x + 286, 314, Colors.MUSTARD_DARK, 2.5)
	# A whip antenna off its belly
	_seam(x + 96, 328, x + 96, 432, LIGHT, 2.0)
	_seam(x + 88, 380, x + 104, 380, LIGHT, 2.0)
	_seam(x + 84, 411, x + 108, 411, LIGHT, 2.0)
	_seam(x + 122, 328, x + 122, 376, LIGHT, 2.0)

func _front() -> void:
	_plate([Vector2(656, -204), Vector2(700, -168), Vector2(700, 168), Vector2(656, 204)], MID)
	_neck(700, 104, 166)
	_seam(1008, -50, 1300, -50, LIGHT, 5.0)
	_seam(1010, -50, 1298, -50, DARK, 1.5)
	_seam(1180, -106, 1180, 6, LIGHT, 3.0)
	_seam(1240, -74, 1240, -26, LIGHT, 3.0)
	_seam(1008, -30, 1100, -30, LIGHT, 2.5)
	draw_circle(Vector2(1300, -50), 6.0, LIGHT)
	draw_circle(Vector2(1300, -50), 4.0, DARK)
	_module(798, 176, 232)
	_windows(Vector2(822, -120), 8)
	_windows(Vector2(822, -70), 8)
	_radiator(Rect2(824, 40, 124, 110))
	_box(Rect2(974, -150, 34, 310), DARK)
	_seam(991, -146, 991, 156, MID, 5.0)
	_box(Rect2(1008, -70, 26, 52), MID, 1.5)

# --- Adrift --------------------------------------------------------------------

## A drifting container's corners, local px: `size` round `centre`, turned `turn` degrees.
static func flotsam_outline(centre: Vector2, size: Vector2, turn: float) -> PackedVector2Array:
	var h := size * 0.5
	var t := Transform2D(deg_to_rad(turn), centre)
	return t * PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])

## A container adrift: sealed, or `empty`: its far end's doors swung open on the dark inside,
## the ribs on its back wall showing and nothing in it but a loose strap.
func _adrift(centre: Vector2, size: Vector2, turn: float, empty: bool) -> void:
	draw_set_transform(centre, deg_to_rad(turn))
	var r := Rect2(-size * 0.5, size)
	if not empty:
		_container(r)
	else:
		var wall := 9.0
		_box(r, DARK.lerp(MID, 0.5), 1.5)
		var inside := Rect2(r.position + Vector2(wall, wall), r.size - Vector2(wall, 2.0 * wall))
		draw_rect(inside, Colors.SPACE)
		var x := inside.position.x + 14.0
		while x < inside.end.x - 6.0:
			_seam(x, inside.position.y + 3, x, inside.end.y - 3, Color(MID, 0.7), 1.0)
			x += 13.0
		# The doors, hinged top and bottom of the open end, swung out
		var e := r.end.x
		_plate([Vector2(e, r.position.y), Vector2(e + 44, r.position.y - 40), Vector2(e + 54, r.position.y - 30), Vector2(e + 8, r.position.y + 12)], MID, 1.5)
		_plate([Vector2(e, r.end.y), Vector2(e + 58, r.end.y + 18), Vector2(e + 54, r.end.y + 32), Vector2(e - 4, r.end.y + 12)], MID, 1.5)
		draw_polyline(PackedVector2Array([Vector2(inside.position.x + 30, inside.end.y - 4), Vector2(inside.position.x + 60, inside.end.y - 18),
			Vector2(e - 10, inside.end.y - 10), Vector2(e + 26, inside.end.y - 30)]), Colors.MUSTARD_DARK, 2.0)
		draw_rect(Rect2(r.position.x + 10, r.position.y + 2, 22, 6), Color(Colors.ORANGE, 0.5))
	draw_set_transform(Vector2.ZERO)

# --- What they are made of -----------------------------------------------------

func _plate(points: Array, fill: Color, width := 2.0) -> void:
	var p := PackedVector2Array(points)
	draw_colored_polygon(p, fill)
	p.append(p[0])
	draw_polyline(p, LIGHT, width, true)

func _box(r: Rect2, fill: Color, width := 2.0, edge := LIGHT) -> void:
	draw_rect(r, fill)
	draw_rect(r, edge, false, width)

func _seam(x0: float, y0: float, x1: float, y1: float, color := DARK, width := 1.5) -> void:
	draw_line(Vector2(x0, y0), Vector2(x1, y1), color, width)

## A hull section `w` long and `h` px either side of the middle, its corners cut.
func _module(x: float, w: float, h: float) -> void:
	var c := 14.0
	_plate([Vector2(x + c, -h), Vector2(x + w - c, -h), Vector2(x + w, -h + c), Vector2(x + w, h - c),
		Vector2(x + w - c, h), Vector2(x + c, h), Vector2(x, h - c), Vector2(x, -h + c)], MID)
	draw_rect(Rect2(x + 3, h * 0.6, w - 6, h * 0.4 - c), Color(Colors.SPACE, 0.22))
	var i := x + 66.0
	while i < x + w - 30.0:
		_seam(i, -h + 3, i, h - 3)
		i += 66.0
	for k: float in [-0.5, 0.0, 0.5]:
		_seam(x + 3, k * h, x + w - 3, k * h)
	for k in int(w / 36.0):
		var at := Vector2(x + 20 + _rng.randf() * (w - 45), -h + 25 + _rng.randf() * (2 * h - 60))
		draw_rect(Rect2(at, Vector2(6 + _rng.randf() * 10, 10 + _rng.randf() * 26)), Color(Colors.SPACE, 0.16))
		if _rng.randf() < 0.5:
			draw_circle(at, 3.5, LIGHT)
			draw_circle(at, 2.5, Colors.SPACE)

## A ringed neck between two sections.
func _neck(x: float, w: float, h: float) -> void:
	_box(Rect2(x, -h, w, 2 * h), DARK, 1.5)
	var i := x + 8.0
	while i < x + w - 3.0:
		_seam(i, -h + 2, i, h - 2, MID, 4.0)
		i += 11.0

func _flange(x: float, h: float) -> void:
	_box(Rect2(x - 8, -h, 16, 2 * h), MID)
	_seam(x, -h + 4, x, h - 4, DARK, 2.0)
	for k: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
		draw_circle(Vector2(x, k * h), 2.5, LIGHT)

func _radiator(r: Rect2) -> void:
	_box(r, DARK, 1.5)
	var x := r.position.x + 10.0
	while x < r.end.x - 2.0:
		_seam(x, r.position.y + 1, x, r.end.y - 1, MID, 2.0)
		x += 12.0

## A strip of dead windows.
func _windows(at: Vector2, count: int) -> void:
	_box(Rect2(at - Vector2(6, 5), Vector2(count * 15 + 4, 16)), DARK, 1.0)
	for i in count:
		draw_rect(Rect2(at + Vector2(i * 15, 0), Vector2(7, 6)), Colors.SPACE)

func _bay(r: Rect2) -> void:
	_box(r, Colors.SPACE)
	draw_rect(r.grow(-8.0), MID, false, 1.0)

## A cargo slot with nothing in it: the guide rails, open clamps, and a strap left hanging.
func _slot(r: Rect2) -> void:
	var rail := Color(LIGHT, 0.6)
	_seam(r.position.x, r.position.y, r.position.x, r.end.y, rail, 2.0)
	_seam(r.end.x, r.position.y, r.end.x, r.end.y, rail, 2.0)
	var mid := r.get_center().y
	var x := r.position.x
	while x < r.end.x:
		_seam(x, mid, minf(x + 6, r.end.x), mid, MID, 1.0)
		x += 14.0
	for a: float in [r.position.x + 14, r.end.x - 34]:
		_plate([Vector2(a, r.end.y), Vector2(a + 16, r.end.y), Vector2(a + 20, r.end.y - 11), Vector2(a + 13, r.end.y - 13)], MID, 1.0)
	if _rng.randf() < 0.7:
		var s := Vector2(r.position.x + r.size.x * 0.6, r.position.y)
		draw_polyline(PackedVector2Array([s, s + Vector2(9, r.size.y * 0.2), s + Vector2(6, r.size.y * 0.4), s + Vector2(-6, r.size.y * 0.55)]), Colors.MUSTARD_DARK, 2.0)

func _container(r: Rect2) -> void:
	_box(r, DARK.lerp(MID, 0.5), 1.5)
	var x := r.position.x + 14.0
	while x < r.end.x - 6.0:
		_seam(x, r.position.y + 4, x, r.end.y - 4)
		x += 13.0
	for c: Vector2 in [r.position, Vector2(r.end.x - 8, r.position.y), Vector2(r.position.x, r.end.y - 8), r.end - Vector2(8, 8)]:
		_box(Rect2(c, Vector2(8, 8)), DARK, 1.0)
	draw_rect(Rect2(r.end.x - 34, r.position.y + 10, 22, 10), Color(Colors.ORANGE, 0.75))

func _hazard(r: Rect2) -> void:
	draw_rect(r, DARK)
	var x := r.position.x
	while x + r.size.y + 7.0 <= r.end.x:
		draw_colored_polygon(PackedVector2Array([Vector2(x, r.end.y), Vector2(x + r.size.y, r.position.y),
			Vector2(x + r.size.y + 7, r.position.y), Vector2(x + 7, r.end.y)]), Colors.MUSTARD_DARK)
		x += 16.0

func _paint(at: Vector2, size: int) -> void:
	draw_string(FONT, at, "MV " + Names.DERELICT, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(Colors.MUSTARD_PALE, PAINT))

func _panel(r: Rect2, above: bool, dead: float) -> void:
	var cx := r.get_center().x
	var from := r.end.y if above else r.position.y
	var dir := 1.0 if above else -1.0
	_seam(cx, from, cx, from + dir * POST, LIGHT, 7.0)
	draw_circle(Vector2(cx, from + dir * 24), 11.0, LIGHT)
	draw_circle(Vector2(cx, from + dir * 24), 9.0, DARK)
	_box(r, DARK)
	var rows := roundi(r.size.y / 46.0)
	var cell := Vector2(r.size.x / 3.0, r.size.y / rows)
	for i in 3:
		for j in rows:
			var roll := _rng.randf()
			var c := Rect2(r.position + Vector2(i, j) * cell, cell).grow(-3.0)
			if roll < dead:
				draw_rect(c, Colors.SPACE)
			else:
				draw_rect(c, Colors.SOLAR_CELL if roll < 0.6 else DARK.lerp(Colors.BLUE_DARK, 0.25))
				draw_rect(c, MID, false, 1.0)
	_seam(cx, r.position.y, cx, r.end.y, LIGHT, 3.0)
