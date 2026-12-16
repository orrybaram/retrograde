class_name ManualFigure
extends TerminalDrawing

## The drawing beside a manual page (Manual, ManualTab), one for all of its steps: the ship with her parts named; every jet
## numbered as the preflight checklist is; the regulator and its pin over what the hand does and what the hull
## does, on one clock; and for orbit the ring, the ship with its fins out and the way down. While
## a page is dark, bars cover most of its drawing and nothing is named: the ends of the marks and
## the edge of the world still show, and the ship over the ring is not drawn at all.

## The bars, here and in the text: dim enough that a block this size doesn't bloom under the glow
## (UIGlow).
const BAR_COLOR := Colors.TERM_DIM
const WIDE := 628.0
## The ring round a station's number on the controls page.
const STATION_RADIUS := 16.0
## What a figure is laid out in. It sits in the middle of whatever room there is.
const PLATE := Vector2(600, 562)

## The regulator's clock: when each tap falls and how long the key is down, then the hold (its
## length is Regulator.HOLD_TIME), in seconds from the left, and how long the clock runs.
const TAPS := [0.5, 1.05, 1.6]
const TAP := 0.18
const HOLD_AT := 2.35
const CLOCK := 5.9
## Between the ship and the clock.
const SPLIT := 291.0
const CLOCK_X := Vector2(24, 576)
const KEY_Y := 364.0
const KEY_HEIGHT := 34.0
const HULL_Y := 456.0
const REGULATOR_BARS := [Rect2(120, 20, 330, 210), Rect2(104, 294, 386, 172)]

const WORLD_AT := Vector2(285, 790)
const WORLD_RADIUS := 440.0
const RING_RADIUS := 590.0
const DUST := 150
const ORBIT_BARS := [Rect2(60, 120, 250, 160), Rect2(290, 150, 230, 180)]

var _id := ""
var _dark := false


func _init() -> void:
	super()
	custom_minimum_size.x = WIDE
	size_flags_vertical = Control.SIZE_EXPAND_FILL


## The harvesting page: the ship and the piece it cuts, over the bar of the cut (HarvestMeter). The
## band is drawn where HarvestTiming can put it, and as wide.
const PIECE_AT := Vector2(440, 120)
const PIECE: PackedVector2Array = [Vector2(-40, 0), Vector2(-20, -28), Vector2(-2, -33), Vector2(34, -27),
	Vector2(32, 18), Vector2(19, 38), Vector2(-12, 45)]
const BAR := Rect2(40, 288, 520, 14)
const BAR_CELLS := 40
const BAND_AT := 0.56
const MARKER := 0.66
## The towing page: a block on the nose, then one in the bay's beam.
const BLOCK_AT := Vector2(287, 140)
const BLOCK_SCALE := 5.0
const BEAM_Y := 430.0
const BEAM_BLOCK := Vector2(300, BEAM_Y)
const BEAM_SCALE := 2.6
## A block as ScrapBlock's plainest outline, laid along x, and the straps round it.
const BLOCK: PackedVector2Array = [Vector2(-15, -12), Vector2(16, -12), Vector2(17, 0), Vector2(16, 12), Vector2(-15, 12)]
const STRAPS: PackedFloat32Array = [-6.0, 7.0]
## From one stacked block to the next.
const BLOCK_STEP := 33.0


func show_page(id: String, dark: bool) -> void:
	_id = id
	_dark = dark
	redraw()


func page_id() -> String:
	return _id


## Where the drawing parts into an upper and a lower half, px down (UnlockShow opens each).
func split() -> float:
	return _plate_at().y + SPLIT


## The middles the halves open from: the regulator's pin, and the long hold on the clock.
func middles() -> Array[Vector2]:
	return [_plate_at() + Vector2(210, 132), _plate_at() + Vector2(297, 379)]


## Both halves on the screen.
func halves() -> Array[Rect2]:
	var r := get_global_rect()
	return [Rect2(r.position, Vector2(r.size.x, split())), Rect2(r.position + Vector2(0, split()), r.size - Vector2(0, split()))]


func _plate_at() -> Vector2:
	return ((size - PLATE) / 2.0).round()


func _lines(c: CanvasItem) -> void:
	grid(c)
	var o := _plate_at()
	match _id:
		Manual.SHIP:
			_draw_ship(c, o)
		Manual.CONTROLS:
			_draw_controls(c, o)
		Manual.REGULATOR:
			_draw_regulator(c, o)
		Manual.ORBIT:
			_draw_orbit(c, o)
		Manual.HARVESTING:
			_draw_harvesting(c, o)
		Manual.TOWING:
			_draw_towing(c, o)
	if _id in [Manual.HARVESTING, Manual.TOWING]:  # their foot is where the pen goes
		word(o + Vector2(PLATE.x - 14, 14), "FIG " + _id, Colors.TERM_DIM, Side.RIGHT)
	elif _id != "":
		word(o + Vector2(PLATE.x - 48, PLATE.y - 32), "FIG " + _id, Colors.TERM_DIM, Side.RIGHT)


## Where the boost cell sits in the hull, in the ship's own units (TerminalDrawing.ship): one
## place in every figure that shows it.
const BOOST_CELL := Rect2(-8.4, -4.6, 10.8, 3.6)


## The ship as she is delivered: her boost shut, nothing on the nose, the antenna (PingArm) stowed
## in the hull and the cutter's opening at the tip.
func _draw_ship(c: CanvasItem, o: Vector2) -> void:
	var at := o + Vector2(275, 269)
	var s := 14.0
	var put := Transform2D(0.0, Vector2(s, s), 0.0, at)
	ship(c, at, s, 0.0, Colors.TERM)
	jet(c, put * Vector2(-12.8, 0), s * 1.2, 0.0)
	jet(c, put * Vector2(5, -6.5), s * 0.6, PI / 2.0)
	jet(c, put * Vector2(-7.5, 7.9), s * 0.6, -PI / 2.0)
	hatched(c, put * BOOST_CELL, Colors.TERM_DIM)
	path(c, placed(PackedVector2Array(PingArm.HEAD), put * Vector2(-1, 4), s * 0.6), Colors.TERM_DIM, true)
	path(c, circle(put * Vector2(9.85, 0), s * 0.64), Colors.TERM, true)
	dashes(c, put * box(Rect2(13.2, -2.5, 5, 5)), Colors.TERM_DIM, DOT, true)
	for part: Array in [["DRIVE", Vector2(-13.8, 2), Vector2(-16, 12)], ["SIDE JETS", Vector2(5, -7.6), Vector2(9, -13)],
			["BOOST CELL", Vector2(-5, -4.8), Vector2(-9, -13)], ["ANTENNA", Vector2(-0.5, 5.9), Vector2(2, 13)],
			["LASER CUTTER", Vector2(10.3, -0.8), Vector2(16, -8)], ["CARGO", Vector2(15.7, 2.7), Vector2(16.5, 10)]]:
		path(c, PackedVector2Array([put * part[1], put * part[2]]), Colors.TERM_DIM)
		word(put * part[2] + Vector2(0, TAG_GAP if part[2].y > 0.0 else -LETTER.y - TAG_GAP), part[0], Colors.TERM, Side.CENTER)


func _draw_controls(c: CanvasItem, o: Vector2) -> void:
	var at := o + Vector2(300, 262)
	var s := 13.0
	var put := Transform2D(0.0, Vector2(s, s), 0.0, at)
	ship(c, at, s, 0.0, Colors.TERM)
	var boost := put * BOOST_CELL
	solid(c, box(boost), Colors.TERM_GLASS)
	hatched(c, boost, Colors.TERM_DIM)
	for j: Array in [[Vector2(-12.8, 0), 1.15, 0.0], [Vector2(9.4, -3.2), 0.6, PI + 0.3], [Vector2(9.4, 3.2), 0.6, PI - 0.3],
			[Vector2(5, -6.4), 0.55, PI / 2], [Vector2(-7.5, 7.9), 0.55, -PI / 2], [Vector2(-2.5, 7.5), 0.8, -PI / 2],
			[Vector2(-2.5, -7.5), 0.8, PI / 2]]:
		jet(c, at + j[0] * s, s * j[1], j[2], true)
	# The preflight's stations, numbered as its checklist is (Manual.CONTROLS)
	_station(c, at + Vector2(-13.6, 2) * s, o + Vector2(76, 420), 1, Colors.TERM)
	_station(c, at + Vector2(10, 3.6) * s, o + Vector2(500, 420), 2, Colors.TERM)
	_station(c, at + Vector2(5, -7.4) * s, o + Vector2(440, 92), 3, Colors.TERM)
	_station(c, at + Vector2(-2.5, 8.6) * s, o + Vector2(340, 470), 4, Colors.TERM)
	_station(c, at + Vector2(-6.3, -3.4) * s, o + Vector2(150, 92), 5, Colors.TERM_DIM)


## A numbered station: a line from `part` to a ring at `to` with `number` in it.
func _station(c: CanvasItem, part: Vector2, to: Vector2, number: int, color: Color) -> void:
	path(c, PackedVector2Array([part, to + (part - to).normalized() * STATION_RADIUS]), color)
	path(c, circle(to, STATION_RADIUS), color, true)
	word(to - Vector2(0, LETTER.y / 2.0), str(number), Colors.TERM_HIGH if color == Colors.TERM else color, Side.CENTER)


func _draw_regulator(c: CanvasItem, o: Vector2) -> void:
	var at := o + Vector2(346, 132)
	var s := 12.5
	ship(c, at, s, 0.0, Colors.TERM)
	var regulator := box(Rect2(at + Vector2(-12.2, -3.6) * s, Vector2(2.6, 7.2) * s))
	solid(c, regulator, Colors.TERM_GLASS)
	path(c, regulator, Colors.TERM_HIGH, true)
	solid(c, box(Rect2(at + Vector2(-11.4, -5.6) * s, Vector2(1, 11.2) * s)), Colors.TERM_HIGH)
	# The berth, and the room to leave between it and the ship
	var berth := o.x + 16.0
	var aft := at.x - 12.6 * s
	path(c, PackedVector2Array([Vector2(berth + 14, at.y - 90), Vector2(berth, at.y - 90),
		Vector2(berth, at.y + 90), Vector2(berth + 14, at.y + 90)]), Colors.TERM_DIM)
	path(c, PackedVector2Array([Vector2(berth + 8, at.y + 112), Vector2(aft, at.y + 112)]), Colors.TERM_DIM)
	for x: float in [berth + 8, aft]:
		path(c, PackedVector2Array([Vector2(x, at.y + 104), Vector2(x, at.y + 120)]), Colors.TERM_DIM)
	_draw_clock(c, o)
	if _dark:
		_bar_over(c, o, REGULATOR_BARS)
		return
	word(Vector2((berth + aft) / 2.0, at.y + 120), "CLEAR", Colors.TERM_DIM, Side.CENTER)
	tag(c, at + Vector2(-10.9, 5.6) * s, at + Vector2(-10.9 * s, 108), "PIN", Colors.TERM_HIGH, Side.CENTER)
	tag(c, at + Vector2(-12.2, -3) * s, at + Vector2(-236, -84), "REGULATOR", Colors.TERM_DIM, Side.CENTER)


## The boost key, up or down, and the hull under it: a knock for each tap, then a shake that
## grows until the pin goes.
func _draw_clock(c: CanvasItem, o: Vector2) -> void:
	var x := func(t: float) -> float: return o.x + lerpf(CLOCK_X.x, CLOCK_X.y, t / CLOCK)
	var key := o.y + KEY_Y
	var held := HOLD_AT + Regulator.HOLD_TIME
	var downs: Array[Vector2] = []
	for t: float in TAPS:
		downs.append(Vector2(t, t + TAP))
	downs.append(Vector2(HOLD_AT, held))
	var trace := PackedVector2Array([Vector2(x.call(0.0), key)])
	for d in downs:
		var r := Rect2(x.call(d.x), key - KEY_HEIGHT, x.call(d.y) - x.call(d.x), KEY_HEIGHT)
		if not _dark:
			solid(c, box(r), Colors.TERM_HIGH)
		trace.append_array([Vector2(r.position.x, key), r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, key)])
	trace.append(Vector2(x.call(CLOCK), key))
	path(c, trace, Colors.TERM)
	var hull := PackedVector2Array()
	for i in int(CLOCK / 0.02) + 1:
		var t := i * 0.02
		var v := 0.0
		for tap: float in TAPS:
			if t >= tap:
				v += exp(-(t - tap) * 16.0) * sin((t - tap) * 70.0) * 17.0
		if t > HOLD_AT and t < held:
			v += sin(t * 61.0) * (2.0 + 16.0 * (t - HOLD_AT) / Regulator.HOLD_TIME)
		elif t >= held:
			v += exp(-(t - held) * 9.0) * sin((t - held) * 50.0) * 28.0
		hull.append(Vector2(x.call(t), o.y + HULL_Y - v))
	path(c, hull, Colors.TERM_DIM if _dark else Colors.TERM)
	if _dark:
		return
	word(Vector2(x.call(0.0), key - 66), "BOOST KEY", Colors.TERM_DIM)
	word(Vector2(x.call(0.0), o.y + HULL_Y - 46), "HULL", Colors.TERM_DIM)
	for i in TAPS.size():
		word(Vector2(x.call(TAPS[i] + TAP / 2.0), key + 16), str(i + 1), Colors.TERM_HIGH, Side.CENTER)
	word(Vector2(x.call(HOLD_AT), key + 16), "HOLD", Colors.TERM_HIGH)
	for i in range(1, int(Regulator.HOLD_TIME) + 1):
		var at: float = x.call(HOLD_AT + i)
		path(c, PackedVector2Array([Vector2(at, key + 6), Vector2(at, key + 16)]), Colors.TERM_DIM)
		word(Vector2(at - 10, key + 16), str(i), Colors.TERM_HIGH, Side.CENTER)


func _draw_harvesting(c: CanvasItem, o: Vector2) -> void:
	var at := o + Vector2(90, PIECE_AT.y)
	var s := 5.4
	path(c, PackedVector2Array([at + Vector2(11.52 * s, 0), o + PIECE_AT + PIECE[0]]), Colors.TERM_HIGH)
	ship(c, at, s, 0.0, Colors.TERM)
	path(c, placed(PIECE, o + PIECE_AT, 1.0), Colors.TERM, true)
	word(at + Vector2(-8, 58), "SHIP", Colors.TERM_DIM, Side.CENTER)
	word(o + PIECE_AT + Vector2(0, 58), "PLATING OR SCRAP", Colors.TERM_DIM, Side.CENTER)
	var bar := Rect2(BAR.position + o, BAR.size)
	var step := BAR.size.x / BAR_CELLS
	var from := bar.position.x + BAND_AT * BAR.size.x
	var to := from + HarvestTiming.NORMAL_ZONE_WIDTH * BAR.size.x
	var middle := band_middle()
	for i in BAR_CELLS:
		var x := bar.position.x + (i + 0.5) * step
		var along := (i + 0.5) / BAR_CELLS
		var head := absf(along - MARKER) <= 0.5 / BAR_CELLS
		var tall := 26.0 if head else BAR.size.y
		var color := Colors.TERM_FAINT
		if head or absf(x - middle.x) < HarvestTiming.PERFECT_FRACTION * (to - from) / 2.0:
			color = Colors.TERM_HIGH
		elif along <= MARKER or (x > from and x < to):
			color = Colors.TERM
		solid(c, box(Rect2(x - step / 2.0, bar.get_center().y - tall / 2.0, step - 4.0, tall)), color)
	var top := bar.position.y
	path(c, PackedVector2Array([Vector2(from, top - 8), Vector2(from, top - 18), Vector2(to, top - 18), Vector2(to, top - 8)]), Colors.TERM_HIGH)
	word(Vector2(to + 10, top - 28), "BAND", Colors.TERM_HIGH)
	var under := bar.end.y + 10.0
	path(c, PackedVector2Array([Vector2(bar.position.x, under + 8), Vector2(bar.position.x, under), Vector2(middle.x, under),
		Vector2(middle.x, under + 8)]), Colors.TERM_DIM)
	word(Vector2((bar.position.x + from) / 2.0, under + 10), "HOLD", Colors.TERM, Side.CENTER)
	word(Vector2(middle.x, under + 10), "RELEASE", Colors.TERM_HIGH, Side.CENTER)


func _draw_towing(c: CanvasItem, o: Vector2) -> void:
	var at := o + Vector2(120, BLOCK_AT.y)
	ship(c, at, 8.0, 0.0, Colors.TERM)
	_draw_block(c, o + BLOCK_AT, BLOCK_SCALE)
	var lug := o + BLOCK_AT + Vector2(-15 * BLOCK_SCALE, 20)
	for part: Array in [[at + Vector2(-20, 64), "SHIP", Colors.TERM_DIM], [lug, "LUG", Colors.TERM_HIGH]]:
		tag(c, part[0], Vector2(part[0].x, at.y + 90), part[1], part[2], Side.CENTER)
	# The bay, its beam and the block it draws in, all on one line
	var y := o.y + BEAM_Y
	var bay := o.x + 32.0
	path(c, PackedVector2Array([Vector2(bay + 18, y - 52), Vector2(bay, y - 52), Vector2(bay, y + 52), Vector2(bay + 18, y + 52)]), Colors.TERM)
	var edge := o.x + BEAM_BLOCK.x - 15 * BEAM_SCALE
	dotted(c, PackedVector2Array([Vector2(bay + 8, y - 12), Vector2(edge - 6, y - 44), Vector2(edge - 6, y + 44), Vector2(bay + 8, y + 12)]), Colors.TERM_FAINT)
	for side: float in [-1.0, 1.0]:
		path(c, PackedVector2Array([Vector2(bay + 8, y + side * 12), Vector2(edge - 6, y + side * 44)]), Colors.TERM)
	arrow(c, Vector2(edge - 34, y), Vector2(bay + 74, y), Colors.TERM_HIGH)
	_draw_block(c, o + BEAM_BLOCK, BEAM_SCALE)
	word(Vector2(bay - 4, y + 62), "BAY", Colors.TERM_DIM)
	word(o + BEAM_BLOCK + Vector2(0, 62), "BLOCK", Colors.TERM_DIM, Side.CENTER)


## A block with the one Lug the manual owns up to (ManualPen draws the other).
func _draw_block(c: CanvasItem, at: Vector2, s: float) -> void:
	for x in STRAPS:
		path(c, placed(PackedVector2Array([Vector2(x, -12), Vector2(x, 12)]), at, s), Colors.TERM)
	path(c, placed(BLOCK, at, s), Colors.TERM_HIGH, true)
	solid(c, placed(box(Rect2(-15, -4, 3, 8)), at, s), Colors.TERM_HIGH)


## The middle of the cut's band, where a PERFECT is, in this drawing.
func band_middle() -> Vector2:
	return _plate_at() + BAR.position + Vector2((BAND_AT + HarvestTiming.NORMAL_ZONE_WIDTH / 2.0) * BAR.size.x, 0)


## Where the plate's top left corner is on the screen.
func plate_on_screen() -> Vector2:
	return global_position + _plate_at()


func _draw_orbit(c: CanvasItem, o: Vector2) -> void:
	var at := o + WORLD_AT
	# As much of the world as is over the foot of the plate
	var half := acos((WORLD_AT.y - PLATE.y) / WORLD_RADIUS)
	var plate := box(Rect2(o, PLATE))
	for piece in Geometry2D.intersect_polygons(plate, circle(at, WORLD_RADIUS)):
		solid(c, piece, Colors.TERM_GLASS)
	for piece in Geometry2D.intersect_polygons(plate, night(at, WORLD_RADIUS, at + Vector2(3000, -900))):
		dotted(c, piece, Colors.TERM_DIM)
	half = minf(half, asin((PLATE.x - WORLD_AT.x) / WORLD_RADIUS))
	path(c, circle(at, WORLD_RADIUS, -PI / 2.0 - asin(WORLD_AT.x / WORLD_RADIUS), -PI / 2.0 + half), Colors.TERM)
	var reach := asin(WORLD_AT.x / RING_RADIUS)
	dashes(c, circle(at, RING_RADIUS, -PI / 2.0 - reach, -PI / 2.0 + asin((PLATE.x - WORLD_AT.x) / RING_RADIUS)), Colors.TERM_DIM)
	for i in DUST:  # spread by steps of the golden ratio: scattered, and the same every time
		var a := -PI / 2.0 + (fposmod(i * 0.61803, 1.0) - 0.5) * 1.06
		var p := at + Vector2.from_angle(a) * (RING_RADIUS + (fposmod(i * 0.414, 1.0) - 0.5) * 54.0)
		if plate[0].x < p.x and p.x < plate[2].x:
			c.draw_rect(Rect2(p, Vector2.ONE * (4.0 if i % 9 == 0 else 2.0)), Colors.TERM_DIM)
	if _dark:
		_bar_over(c, o, ORBIT_BARS)
		return

	var turn := -0.1
	var ship_at := at + Vector2.from_angle(-PI / 2.0 + turn) * RING_RADIUS
	var s := 5.2
	var put := Transform2D(turn, Vector2(s, s), 0.0, ship_at)
	solid(c, put * SHIP_HULL, Colors.TERM_GLASS)
	ship(c, ship_at, s, turn, Colors.TERM)
	for side: float in [-1.0, 1.0]:
		solid(c, put * box(Rect2(-8, 8 if side > 0 else -13, 9, 5)), Colors.TERM_HIGH)
		jet(c, put * Vector2(3.5, side * 8), s * 1.5, turn - side * PI / 2.0, false, true)
	arrow(c, put * Vector2(12, 4), at + Vector2.from_angle(-PI / 2.0 + 0.2) * (WORLD_RADIUS + 50.0), Colors.TERM_HIGH)
	tag(c, put * Vector2(-8, -11), o + Vector2(120, 96), "FINS OUT", Colors.TERM_HIGH, Side.CENTER)
	tag(c, put * Vector2(3.5, -16), o + Vector2(370, 96), "BOTH JETS", Colors.TERM_HIGH, Side.CENTER)
	tag(c, at + Vector2.from_angle(-1.22) * RING_RADIUS, o + Vector2(490, 130), "THE RING", Colors.TERM_HIGH, Side.CENTER)


func _bar_over(c: CanvasItem, o: Vector2, bars: Array) -> void:
	for bar: Rect2 in bars:
		c.draw_rect(Rect2(bar.position + o, bar.size), BAR_COLOR)
