extends StaticBody2D
class_name Door

## A door across a derelict's corridor (Interior: a run of one digit, `1` to `9`, in the
## layout). Shut, it is solid bulkhead to the ship and to a ring alike (a BULKHEAD piece,
## Interior.add_wall_piece: no glow, no reflected arcs). Its lock (GrateLock) opens it: the leaf slides up into the
## wall over SLIDE_TIME, and then its collision and its SonarSurface go (a disabled
## collision polygon drops the outline), so the ship flies through and rings carry on.
## Open is for good: Progress OPENED_DOORS with `key` (Interior marks it), and a door
## already marked starts open (open(false)).
##
## The leaf is drawn here: dark, striped in hazard mustard under a pale frame, and the same
## stripes again in faint luminous paint that the dark doesn't take (its Paint child), so a
## shut door never reads as wall.

signal opened

const SLIDE_TIME := 0.6
const LEAF := Color(0.118, 0.110, 0.090)     # #1E1C17
const FRAME := Color(0.788, 0.745, 0.612)    # #C9BE9C
const STRIPE_WIDTH := 6.0
const STRIPE_STEP := 14.0
## How bright the luminous stripes and frame are over the dark (0 to 1).
const PAINT_GLOW := 0.22
const FRAME_GLOW := 0.35

## `<derelict key>/door_<n>` (Progress OPENED_DOORS).
var key := ""
## The door's digit in the layout.
var number := 0
## The leaf's rect, in the interior's space (this body sits at the interior's origin).
var rect := Rect2()
var collision: CollisionPolygon2D = null
## 0 shut, 1 slid all the way up.
var slide := 0.0
var _open := false
var _opening := false
var _tween: Tween = null
var _paint: Node2D = null

## Open and passable: slid all the way up, its collision and outline gone.
func is_open() -> bool:
	return _open

## Sliding up, or open.
func is_opening() -> bool:
	return _opening

## Open it: slid up over SLIDE_TIME (`animate`), or at once. Then it is passable.
func open(animate := true) -> void:
	if _opening:
		return
	_opening = true
	if not animate or not is_inside_tree():
		_set_slide(1.0)
		_clear()
		return
	Sfx.play(&"door")
	_tween = create_tween()
	_tween.tween_method(_set_slide, 0.0, 1.0, SLIDE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_clear)

func _set_slide(v: float) -> void:
	slide = v
	queue_redraw()
	if _paint:
		_paint.queue_redraw()

## Out of the ship's way and out of the rings.
func _clear() -> void:
	_open = true
	if collision:
		collision.disabled = true
	opened.emit()

func _ready() -> void:
	# The luminous paint goes round the lamp (this body is drawn through it): a child with no
	# material of its own is drawn as it is
	_paint = Node2D.new()
	_paint.name = "Paint"
	_paint.draw.connect(_draw_paint)
	add_child(_paint)

## What is left of the leaf below the wall it slides into.
func leaf() -> Rect2:
	return Rect2(rect.position, Vector2(rect.size.x, rect.size.y * (1.0 - slide)))

func _draw() -> void:
	if slide >= 1.0:
		return
	var r := leaf()
	draw_rect(r, LEAF)
	_stripes(self, r, Colors.MUSTARD, STRIPE_WIDTH)
	draw_rect(r.grow(-1.5), FRAME, false, 3.0)
	draw_line(Vector2(r.position.x, r.end.y), r.end, Colors.MUSTARD, 2.0)

## The stripes and frame again in luminous paint, faint, so the door reads where no light is.
func _draw_paint() -> void:
	if slide >= 1.0:
		return
	var r := leaf()
	_stripes(_paint, r, Color(Colors.MUSTARD, PAINT_GLOW), STRIPE_WIDTH)
	_paint.draw_rect(r.grow(-1.5), Color(Colors.MUSTARD, FRAME_GLOW), false, 1.5)

## Hazard stripes across `r`, rising left to right, cut off at its edges.
static func _stripes(ci: CanvasItem, r: Rect2, color: Color, width: float) -> void:
	var k := -r.size.x
	while k < r.size.y:
		# From the left edge at r.y + k + w up to the right edge at r.y + k, clipped to the leaf
		var a := Vector2(r.position.x, r.position.y + k + r.size.x)
		var b := Vector2(r.end.x, r.position.y + k)
		var t0 := clampf((a.y - r.end.y) / (a.y - b.y), 0.0, 1.0)
		var t1 := clampf((a.y - r.position.y) / (a.y - b.y), 0.0, 1.0)
		if t1 > t0:
			ci.draw_line(a.lerp(b, t0), a.lerp(b, t1), color, width)
		k += STRIPE_STEP
