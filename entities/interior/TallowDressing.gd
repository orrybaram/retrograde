extends InteriorDressing
class_name TallowDressing

## MV TALLOW's rooms (Derelict01), put to bed by a crew that had time: the hold's rack empty
## with its straps coiled, bunks stripped, lockers shut, the bridge's chairs under covers.

const FONT := preload("res://assets/fonts/kongtext.ttf")
const DARK := Colors.HULL_DARK
const MID := Colors.HULL_MID
const LIGHT := Colors.HULL_LIGHT
const STRAP := Colors.MUSTARD_DARK

func _draw() -> void:
	_hold()
	_crew_rooms()
	_shaft()
	_bridge()

func _hold() -> void:
	_floor(120, 160, 520)
	_floor(280, 640, 520)
	_pipe(120, 560, 170)
	for i in 3:
		var x := 304.0 + i * 104.0
		_line(x, 212, x, 512, LIGHT, 4.0)
		_line(x, 212, x, 512, DARK, 1.5)
		if i == 2:
			continue
		_line(x, 390, x + 104, 390, MID, 3.0)
		_line(x, 505, x + 104, 505, LIGHT, 4.0)
		_box(Rect2(x + 12, 494, 14, 10), MID, 1.0)
		_box(Rect2(x + 78, 494, 14, 10), MID, 1.0)
		draw_arc(Vector2(x + 52, 222), 9.0, 0, TAU, 16, STRAP, 2.0)
		draw_arc(Vector2(x + 52, 222), 5.0, 0, TAU, 12, STRAP, 2.0)
	# The one container left behind
	_box(Rect2(418, 404, 84, 100), DARK.lerp(MID, 0.4))
	for i in 6:
		_line(428 + i * 12, 408, 428 + i * 12, 500)
	draw_rect(Rect2(468, 416, 24, 12), Colors.ORANGE)
	_sign("HOLD 1", Vector2(526, 420))

func _crew_rooms() -> void:
	_floor(760, 1240, 480)
	_pipe(1120, 1240, 212)
	_sign("CREW", Vector2(776, 252))
	# The lookout
	_box(Rect2(808, 128, 104, 40), Colors.SPACE, 2.0)
	for p: Vector2 in [Vector2(820, 146), Vector2(850, 152), Vector2(884, 140)]:
		draw_circle(p, 1.0, Colors.CREAM)
	for k in 3:
		_box(Rect2(768, 292 + k * 56, 96, 26), DARK)
		draw_rect(Rect2(772, 304 + k * 56, 88, 10), MID)
	for k in 4:
		_box(Rect2(890 + k * 34, 360, 30, 112), MID)
		_line(914 + k * 34, 410, 914 + k * 34, 422, LIGHT, 2.0)
	# The table, its stools, and the galley wall
	draw_rect(Rect2(1060, 420, 110, 8), LIGHT)
	_box(Rect2(1110, 428, 10, 44), MID, 1.0)
	_box(Rect2(1040, 444, 16, 28), MID)
	_box(Rect2(1176, 444, 16, 28), MID)
	_box(Rect2(1176, 300, 36, 90), MID)
	_box(Rect2(1182, 308, 24, 24), Colors.SPACE)
	_box(Rect2(1182, 340, 24, 40), DARK)

func _shaft() -> void:
	_line(1372, 290, 1372, 500, LIGHT, 2.0)
	_line(1396, 290, 1396, 500, LIGHT, 2.0)
	for k in 6:
		_line(1372, 300 + k * 36, 1396, 300 + k * 36, LIGHT, 3.0)

func _bridge() -> void:
	_floor(1360, 1760, 720)
	_pipe(1480, 1720, 526)
	_sign("BRIDGE", Vector2(1372, 560))
	_box(Rect2(1490, 552, 230, 44), Colors.SPACE, 2.0)
	for i in range(1, 4):
		_line(1490 + i * 57, 552, 1490 + i * 57, 596, LIGHT, 2.0)
	for x: float in [1440.0, 1570.0]:
		draw_rect(Rect2(x, 648, 64, 10), LIGHT)
		_box(Rect2(x + 6, 658, 52, 52), MID)
		_box(Rect2(x + 10, 626, 44, 22), Colors.SPACE)
		# Its chair, under a cover
		draw_colored_polygon(PackedVector2Array([Vector2(x - 46, 710), Vector2(x - 41, 654), Vector2(x - 20, 654), Vector2(x - 4, 710)]), Color(Colors.MUSTARD_PALE, 0.6))
		_line(x - 32, 660, x - 36, 708, MID, 1.5)

# --- Pieces ---------------------------------------------------------------------

func _line(x0: float, y0: float, x1: float, y1: float, color := DARK, width := 1.5) -> void:
	draw_line(Vector2(x0, y0), Vector2(x1, y1), color, width)

func _box(r: Rect2, fill: Color, width := 1.5) -> void:
	draw_rect(r, fill)
	draw_rect(r, LIGHT, false, width)

func _floor(x0: float, x1: float, y: float) -> void:
	var x := x0
	while x < x1:
		draw_rect(Rect2(x, y - 8, 18, 6), DARK)
		draw_rect(Rect2(x, y - 8, 18, 6), MID, false, 1.0)
		x += 20.0

func _pipe(x0: float, x1: float, y: float) -> void:
	_box(Rect2(x0, y, x1 - x0, 7), MID, 1.0)
	var x := x0 + 30.0
	while x < x1 - 10.0:
		_box(Rect2(x, y - 3, 8, 13), DARK, 1.0)
		x += 90.0

func _sign(words: String, at: Vector2) -> void:
	draw_string(FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Colors.MUSTARD_PALE)
