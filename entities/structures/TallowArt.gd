extends Node2D
class_name TallowArt

## How the big derelict looks from outside (BigDerelict): MV TALLOW, a long-haul cargo carrier
## built by the same hands as EREBVS (flat plates, seams, ringed necks, hazard stripes) and
## dead: no lit window, most of its cargo slots empty with their clamps open. Drawn from the
## side, bow to +X, in the derelict's local px. Stern to bow: engines, the drive section, the
## first hold with its cargo doors hanging open underneath, the crew section with the bridge
## cabin hung below it, the second hold, the tapered neck, the front section and its antenna.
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

var _rng := RandomNumberGenerator.new()

func _draw() -> void:
	_rng.seed = 113
	for p in PANELS:
		_panel(p[0], p[1], p[2])
	_engines()
	_neck(-690, 100, 196)
	_neck(-176, 82, 200)
	_neck(276, 46, 200)
	_drive()
	_first_hold()
	_crew_section()
	_second_hold()
	_front()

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

func _first_hold() -> void:
	_plate([Vector2(-560, -232), Vector2(-540, -286), Vector2(-520, -298), Vector2(-236, -298), Vector2(-214, -286), Vector2(-194, -232)], MID)
	for x: float in [-520.0, -378.0, -236.0]:
		_seam(x, -296, x, -236)
	_module(-588, 408, 235)
	_flange(-592, 256)
	_flange(-176, 256)
	_bay(Rect2(-560, -196, 352, 176))
	_slot(Rect2(-536, -176, 148, 136))
	_slot(Rect2(-376, -176, 148, 136))
	_hazard(Rect2(-560, -14, 352, 8))
	# The open cargo doors, and the dark of the hold above them
	var mouth := PackedVector2Array([Vector2(-470, 238), Vector2(-470, 140), Vector2(-440, 118), Vector2(-300, 118), Vector2(-270, 140), Vector2(-270, 238)])
	draw_colored_polygon(mouth, Colors.SPACE)
	draw_polyline(mouth, LIGHT, 2.0)
	draw_polyline(PackedVector2Array([Vector2(-456, 232), Vector2(-456, 148), Vector2(-434, 130), Vector2(-306, 130), Vector2(-284, 148), Vector2(-284, 232)]), MID, 3.0)
	_seam(-456, 180, -284, 180, MID, 2.0)
	_plate([Vector2(-476, 232), Vector2(-460, 232), Vector2(-496, 322), Vector2(-512, 316)], MID)
	_plate([Vector2(-264, 232), Vector2(-280, 232), Vector2(-244, 322), Vector2(-228, 316)], MID)
	_hazard(Rect2(-572, 212, 90, 8))
	_hazard(Rect2(-260, 212, 72, 8))
	for i in 2:
		var y := 296.0 + i * 16.0
		draw_polyline(PackedVector2Array([Vector2(-387, y), Vector2(-370, y - 11), Vector2(-353, y)]), Color(Colors.MUSTARD, 0.8 - i * 0.3), 2.5)

func _crew_section() -> void:
	_module(-94, 366, 240)
	_flange(-96, 262)
	_flange(274, 256)
	_windows(Vector2(-50, -120), 20)
	_windows(Vector2(-50, -60), 14)
	_paint(Vector2(-18, 90), 24)
	# The bridge, hung below
	_plate([Vector2(-80, 240), Vector2(236, 240), Vector2(226, 262), Vector2(196, 336), Vector2(-52, 336), Vector2(-70, 300)], MID)
	_seam(-66, 290, 214, 290)
	_seam(40, 243, 40, 333)
	_seam(130, 243, 130, 333)
	_windows(Vector2(-30, 262), 12)
	_plate([Vector2(170, 262), Vector2(214, 262), Vector2(196, 300), Vector2(170, 300)], Colors.SPACE, 1.2)
	_seam(-20, 336, -20, 440, LIGHT, 2.0)
	_seam(-28, 388, -12, 388, LIGHT, 2.0)
	_seam(-32, 419, -8, 419, LIGHT, 2.0)
	_seam(6, 336, 6, 384, LIGHT, 2.0)

func _second_hold() -> void:
	_module(324, 324, 222)
	_flange(322, 240)
	_flange(650, 240)
	_bay(Rect2(356, -150, 260, 112))
	_container(Rect2(412, -136, 148, 84))
	_hazard(Rect2(356, -32, 260, 8))
	_bay(Rect2(356, 50, 260, 112))
	_slot(Rect2(392, 64, 188, 84))
	_hazard(Rect2(356, 168, 260, 8))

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
				draw_rect(c, DARK.lerp(Colors.BLUE_DARK, 0.45 if roll < 0.6 else 0.25))
				draw_rect(c, MID, false, 1.0)
	_seam(cx, r.position.y, cx, r.end.y, LIGHT, 3.0)
