class_name ManualFigure
extends Control

## The drawing at the foot of a manual page (Manual, ManualTab), in a frame: for the regulator,
## three short marks and a long one; for orbit, the ship over a world's ring with the jets pushing
## on both its sides. While the page is dark, bars cover most of it: the ends of the marks and the
## edge of the world still show, and the ship is not drawn at all.

## The bars, here and in the text: dim enough that a block this size doesn't bloom under the glow
## (UIGlow).
const BAR_COLOR := Colors.TERM_DIM
const SIZE := Vector2(400, 90)
const ORBIT_SIZE := Vector2(400, 130)
## The regulator's marks (x, width), and the bar over them.
const MARKS := [Vector2(40, 16), Vector2(80, 16), Vector2(120, 16), Vector2(172, 180)]
const MARK_Y := 37.0
const MARK_HEIGHT := 16.0
const MARKS_BAR := Rect2(66, 22, 256, 46)
## The orbit drawing's world and ring, and the bars over them.
const WORLD := Vector2(200, 150)
const WORLD_RADIUS := 70.0
const RING_RADIUS := 112.0
const RING_DASHES := 34
const ORBIT_BARS := [Rect2(50, 4, 170, 78), Rect2(214, 28, 140, 98)]

var _id: String
var _dark: bool


func _init(id: String, dark: bool) -> void:
	_id = id
	_dark = dark
	custom_minimum_size = ORBIT_SIZE if id == Manual.ORBIT else SIZE
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _draw() -> void:
	if _id == Manual.ORBIT:
		_draw_orbit()
	else:
		_draw_marks()
	draw_rect(Rect2(Vector2.ONE, custom_minimum_size - Vector2(2, 2)), Colors.TERM_DIM, false, 2.0)


func _draw_marks() -> void:
	for mark: Vector2 in MARKS:
		draw_rect(Rect2(mark.x, MARK_Y, mark.y, MARK_HEIGHT), Colors.TERM)
	if _dark:
		draw_rect(MARKS_BAR, BAR_COLOR)


func _draw_orbit() -> void:
	draw_circle(WORLD, WORLD_RADIUS, Colors.TERM_FAINT)
	draw_arc(WORLD, WORLD_RADIUS, 0.0, TAU, 64, Colors.TERM, 2.0)
	for i in RING_DASHES:
		var a := PI + (i + 0.5) * PI / RING_DASHES
		draw_line(WORLD + Vector2.from_angle(a) * (RING_RADIUS - 4.0), WORLD + Vector2.from_angle(a) * (RING_RADIUS + 4.0), Colors.TERM_DIM, 3.0)
	if _dark:
		for bar: Rect2 in ORBIT_BARS:
			draw_rect(bar, BAR_COLOR)
		return
	var ship := WORLD + Vector2(0, -RING_RADIUS)
	draw_colored_polygon(PackedVector2Array([ship + Vector2(18, 0), ship + Vector2(-11, -9), ship + Vector2(-6, 0), ship + Vector2(-11, 9)]), Colors.TERM_HIGH)
	for side: float in [-1.0, 1.0]:  # a jet's push on each side
		var tip := ship + Vector2(0, side * 13.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, side * 9.0), tip + Vector2(7, side * 9.0)]), Colors.TERM)
		draw_line(tip + Vector2(0, side * 8.0), tip + Vector2(0, side * 18.0), Colors.TERM, 4.0)
