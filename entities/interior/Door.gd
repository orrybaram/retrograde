extends StaticBody2D
class_name Door

## A door across a derelict's corridor (Interior: a run of one digit, `1` to `9`, in the
## layout). Shut, it is solid bulkhead to the drone and to a ring alike (a BULKHEAD piece,
## Interior.add_wall_piece). Its lock (GrateLock) opens it: the leaf slides up into the
## wall over SLIDE_TIME, and then its collision and its SonarSurface go (a disabled
## collision polygon drops the outline), so the drone flies through and rings carry on.
## Open is for good: Progress OPENED_DOORS with `key` (Interior marks it), and a door
## already marked starts open (open(false)).
##
## The leaf is drawn here, through the interior's lamp (the host gives it the lamp material).

signal opened

const SLIDE_TIME := 0.6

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
	_tween = create_tween()
	_tween.tween_method(_set_slide, 0.0, 1.0, SLIDE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_clear)

func _set_slide(v: float) -> void:
	slide = v
	queue_redraw()

## Out of the drone's way and out of the rings.
func _clear() -> void:
	_open = true
	if collision:
		collision.disabled = true
	opened.emit()

func _draw() -> void:
	if slide >= 1.0:
		return
	# The leaf goes up into the wall above: what is left of it hangs from the top
	var leaf := Rect2(rect.position, Vector2(rect.size.x, rect.size.y * (1.0 - slide)))
	draw_rect(leaf, Colors.HULL_MID)
	draw_rect(leaf.grow(-1.0), Colors.HULL_LIGHT, false, 1.0)
	# Hazard chevrons down the leaf's face, cut off where it has gone up
	var step := 10.0
	var y := leaf.end.y - 6.0
	var cx := leaf.get_center().x
	while y > leaf.position.y + 6.0:
		draw_polyline(PackedVector2Array([Vector2(cx - 5, y), Vector2(cx, y - 4), Vector2(cx + 5, y)]), Colors.MUSTARD_DARK, 2.0)
		y -= step
	draw_line(Vector2(leaf.position.x, leaf.end.y), leaf.end, Colors.MUSTARD, 1.0)
