class_name TallowPlan
extends TerminalDrawing

const HEIGHT := 260.0
const SCALE := 0.44
const CENTRE := Vector2(-20, 44)
const HOLDS: Array[float] = [-588.0, -149.0, 290.0]
const HOLD := Vector2(356, 472)
const STOW := Rect2(28, 40, 300, 392)
const POD := [Vector2(328, 240), Vector2(612, 240), Vector2(604, 262), Vector2(578, 332), Vector2(366, 332), Vector2(342, 298)]
const CABIN := 3
const DOORS: Array[float] = [-188.5, 250.5]

var picked := 0
var door_open := false
var stowed: Array[Array] = []


func _init() -> void:
	super()
	custom_minimum_size.y = HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func show_state(pick: int, open: bool) -> void:
	picked = pick
	door_open = open
	redraw()


func put() -> Transform2D:
	return Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, size / 2.0 - CENTRE * SCALE)


func _lines(c: CanvasItem) -> void:
	var at := put()
	var dim := Colors.TERM_DIM
	for r: Rect2 in [Rect2(-1208, -205, 48, 410), Rect2(-1160, -246, 470, 492), Rect2(-1120, -190, 150, 150),
			Rect2(-1120, 40, 150, 150), Rect2(-690, -98, 102, 196), Rect2(-228, -100, 79, 200), Rect2(211, -100, 79, 200),
			Rect2(700, -83, 98, 166), Rect2(798, -232, 176, 464), Rect2(824, 40, 124, 110), Rect2(974, -150, 34, 310)]:
		path(c, at * box(r), dim, true, THIN)
	for y: float in [-145.0, 0.0, 145.0]:
		path(c, at * PackedVector2Array([Vector2(-1208, y - 26), Vector2(-1260, y - 48), Vector2(-1260, y + 48), Vector2(-1208, y + 26)]), dim, false, THIN)
	path(c, at * PackedVector2Array([Vector2(646, -204), Vector2(700, -168), Vector2(700, 168), Vector2(646, 204)]), dim, false, THIN)
	for mast: Array in [[Vector2(1008, -50), Vector2(1300, -50)], [Vector2(1180, -106), Vector2(1180, 6)], [Vector2(1240, -74), Vector2(1240, -26)]]:
		path(c, at * PackedVector2Array(mast), dim, false, THIN)
	for k in 4:
		for y: float in [-190.0, 40.0]:
			path(c, at * PackedVector2Array([Vector2(-1120, y + (k + 1) * 30), Vector2(-970, y + (k + 1) * 30)]), dim, false, THIN)
	for i in HOLDS.size():
		_draw_hold(c, at, i)
	_draw_cabin(c, at)
	_draw_door(c, at, DOORS[0], door_open)
	_draw_door(c, at, DOORS[1], true)
	c.draw_rect(Rect2(at * Vector2(468, 206) - Vector2(5, 5), Vector2(10, 10)), Colors.TERM_HIGH)


func _draw_hold(c: CanvasItem, at: Transform2D, i: int) -> void:
	var on := i == picked
	var r := Rect2(Vector2(HOLDS[i], -HOLD.y / 2.0), HOLD)
	solid(c, at * box(r), Colors.TERM_FAINT if on else Colors.TERM_GLASS)
	for s: Rect2 in stowed[i] if i < stowed.size() else []:
		var can := Rect2(r.position + STOW.position + s.position * STOW.size, s.size * STOW.size)
		path(c, at * box(can), dim_for(on), true, THIN)
	path(c, at * box(r), Colors.TERM_HIGH if on else Colors.TERM, true, WIDTH if on else THIN)
	var mid := at * r.get_center()
	word(mid - Vector2(0, TerminalScreen.LARGE / 2.0), str(i + 1), Colors.TERM_HIGH if on else Colors.TERM, Side.CENTER, false, TerminalScreen.LARGE)


func dim_for(on: bool) -> Color:
	return Colors.TERM_DIM if on else faded(Colors.TERM_DIM, 0.6)


func _draw_cabin(c: CanvasItem, at: Transform2D) -> void:
	var on := picked == CABIN
	var pod := at * PackedVector2Array(POD)
	solid(c, pod, Colors.TERM_FAINT if on else Colors.TERM_GLASS)
	path(c, pod, Colors.TERM_HIGH if on else Colors.TERM, true, WIDTH if on else THIN)
	word(at * Vector2(470, 284) - Vector2(0, LETTER.y / 2.0), Loc.t(&"PAINT_CREW"), Colors.TERM_HIGH if on else Colors.TERM, Side.CENTER)


func _draw_door(c: CanvasItem, at: Transform2D, x: float, open: bool) -> void:
	if not open:
		path(c, at * PackedVector2Array([Vector2(x, -100), Vector2(x, 100)]), Colors.TERM_HIGH, false, 8.0)
		return
	for side: float in [-1.0, 1.0]:
		path(c, at * PackedVector2Array([Vector2(x, side * 100), Vector2(x, side * 62)]), Colors.TERM, false, 8.0)
