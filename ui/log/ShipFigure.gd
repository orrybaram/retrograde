class_name ShipFigure
extends TerminalDrawing

## The ship on the Log's SHIP tab: the hull from above with its four parts named (PARTS)
## and the one picked solid. The boost cell fills with what is in it, and is hatched over
## while it is locked out; the place on the nose is dotted while nothing is clamped there.

enum { DRIVE, JETS, BOOST, CARGO }
const PARTS: Array[String] = ["DRIVE", "SIDE JETS", "BOOST CELL", "CARGO"]

## Px to one of the ship's own units, and how much of that the drive and the side jets are drawn at.
const SCALE := 15.0
const DRIVE_SCALE := 1.2
const JET_SCALE := 0.6
## The ship sits this far left of the middle, to leave room for what is on its nose.
const ASIDE := Vector2(-20, -10)
const CELL_SLOTS := 8
const LOAD := 76.0
## The most blocks drawn; the tab's message counts them all.
const LOADS_SHOWN := 3
## What is left in a cell running low blinks, seconds on and off.
const BLINK := 0.5

## The part picked, of PARTS.
var picked := 0
## How full the boost cell is, or -1 while it is locked out.
var fuel := -1.0
## How many blocks are on the nose.
var loads := 0
## Whether the cell is running low.
var low := false
var _lit := true


func _init() -> void:
	super()
	set_process(false)


func _process(_delta: float) -> void:
	var lit := fmod(Time.get_ticks_msec() / 1000.0, BLINK * 2.0) < BLINK
	if lit != _lit and is_visible_in_tree():
		_lit = lit
		redraw()


func show_ship(part: int, fuel_ratio: float, load_count: int, running_low := false) -> void:
	picked = part
	fuel = fuel_ratio
	loads = load_count
	low = running_low
	_lit = _lit or not low
	set_process(low)
	redraw()


## How many of the cell's slots `ratio` fills: never none while there is anything in it.
static func slots(ratio: float) -> int:
	return ceili(clampf(ratio, 0.0, 1.0) * CELL_SLOTS)


func _lines(c: CanvasItem) -> void:
	grid(c)
	var at := (size / 2.0 + ASIDE).round()
	var put := Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, at)
	var nose := _load(c, put * Vector2(11.52, 0))

	ship(c, at, SCALE, 0.0, Colors.TERM)
	jet(c, put * Vector2(-12.8, 0), SCALE * DRIVE_SCALE, 0.0, picked == DRIVE)
	jet(c, put * Vector2(5, -6.5), SCALE * JET_SCALE, PI / 2.0, picked == JETS)
	jet(c, put * Vector2(-7.5, 7.9), SCALE * JET_SCALE, -PI / 2.0, picked == JETS)
	_cell(c, put)

	var parts := [
		[put * Vector2(-13.8, 2), at + Vector2(-300, 180), Side.CENTER],
		[put * Vector2(5, -7.6), at + Vector2(140, -202), Side.LEFT],
		[put * Vector2(-5, -4.8), at + Vector2(-150, -202), Side.RIGHT],
		[nose + Vector2(0, LOAD / 2.0), nose + Vector2(20, 180), Side.CENTER],
	]
	for i in parts.size():
		tag(c, parts[i][0], parts[i][1], PARTS[i], Colors.TERM_HIGH if i == picked else Colors.TERM_DIM, parts[i][2])


## The boost cell's slots along the hull.
func _cell(c: CanvasItem, put: Transform2D) -> void:
	var on := picked == BOOST
	if fuel < 0.0:
		_locked(c, put * Rect2(-8.4, -4.6, (CELL_SLOTS - 1) * 1.4 + 1.05, 3.6), Colors.TERM_HIGH if on else Colors.TERM_DIM)
		return
	for i in CELL_SLOTS:
		var slot := put * box(Rect2(-8.4 + i * 1.4, -4.6, 1.05, 3.6))
		if i >= slots(fuel) or (low and not _lit):
			path(c, slot, Colors.TERM_FAINT, true, THIN)
		elif on:
			solid(c, slot, Colors.TERM_HIGH)
		else:
			path(c, slot, Colors.TERM, true, THIN)  # full lines would run together


## A part that is there and can't be used: its outline, hatched over.
func _locked(c: CanvasItem, r: Rect2, color: Color) -> void:
	var x := HATCH_GAP - r.size.y
	while x < r.size.x:
		var from := maxf(x, 0.0)
		var to := minf(x + r.size.y, r.size.x)
		path(c, PackedVector2Array([Vector2(r.position.x + from, r.end.y - (from - x)),
				Vector2(r.position.x + to, r.end.y - (to - x))]), color, false, THIN)
		x += HATCH_GAP
	path(c, box(r), color, true)


## What is clamped to the nose at `from`, a line and a crate for each. Gives the first one's middle.
func _load(c: CanvasItem, from: Vector2) -> Vector2:
	var on := picked == CARGO
	var first := from + Vector2(24 + LOAD / 2.0, 0)
	if loads <= 0:
		dashes(c, box(Rect2(first, Vector2.ZERO).grow(LOAD / 2.0)), Colors.TERM_HIGH if on else Colors.TERM_DIM, DOT, true)
		return first
	for i in mini(loads, LOADS_SHOWN):
		var at := first + Vector2(i * (LOAD + 16), 0)
		var crate := box(Rect2(at, Vector2.ZERO).grow(LOAD / 2.0))
		path(c, PackedVector2Array([at - Vector2(LOAD / 2.0 + (24 if i == 0 else 16), 0), at - Vector2(LOAD / 2.0, 0)]), Colors.TERM)
		if on:
			solid(c, crate, Colors.TERM_HIGH)
		else:
			path(c, crate, Colors.TERM, true)
		for k in 2:
			path(c, PackedVector2Array([crate[k], crate[k + 2]]), Colors.TERM_INK if on else Colors.TERM_DIM)
	return first
