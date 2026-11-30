extends StaticBody2D
class_name GrateLock

## A door's lock, set in a derelict's wall behind a grate (Interior: a letter `a` for door
## `1`, `b` for `2`, ...). The drone can't get at it; a ring can, through the grate
## (SonarMaterial.GRATE), if it still reaches that far. The lock is solid (SonarMaterial.LOCK)
## and listens (`sonar_listeners`, in the interior's realm): the ring is heard at the lock's
## face where it still has SonarRing.FIND of its amplitude, which past a grate means where the
## ring still reaches at all (a grate takes reach, not amplitude). A tap gets through one grate
## tile; a deeper run needs a charged ping.
##
## Heard, it shows the white touch where the ring met it (its own SonarGlow), then the mustard
## found trace with the FoundChime (SonarGlow.trace_from), and its light comes on; OPEN_DELAY
## later its door opens (Door.open). `heard` goes out at once, so the interior can mark the
## door open in Progress before the leaf has moved.

signal heard

const OPEN_DELAY := 0.9
## The lock's light: its radius, and how bright it is unlit.
const LIGHT_RADIUS := 2.5
const UNLIT_ALPHA := 0.35

var door: Door = null
## The lock's cell, as a rect in the interior's space (this body sits at the interior's origin).
var rect := Rect2()
var glow: SonarGlow = null
var _heard := false
## Seconds until the door opens (-1: not counting).
var _open_in := -1.0

func _ready() -> void:
	add_to_group("sonar_listeners")
	add_to_group("grate_locks")

func is_heard() -> bool:
	return _heard

## Already open (a load past it): lit, nothing to wait for.
func set_heard_quietly() -> void:
	_heard = true
	queue_redraw()

func sonar_point() -> Vector2:
	return to_global(rect.get_center())

func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	if _heard:
		return
	_heard = true
	if glow:
		var drone := get_tree().get_first_node_in_group("drone") as Node2D
		glow.trace_from(drone.global_position if drone else sonar_point())
	_open_in = OPEN_DELAY
	queue_redraw()
	heard.emit()

func _process(delta: float) -> void:
	if _open_in < 0.0:
		return
	_open_in -= delta
	if _open_in <= 0.0:
		_open_in = -1.0
		if door:
			door.open()

func _draw() -> void:
	var c := rect.get_center()
	draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), Color(Colors.HULL_LIGHT, 0.5), false, 1.0)
	if _heard:
		draw_circle(c, LIGHT_RADIUS * 2.2, Color(Colors.MUSTARD, 0.2))
		draw_circle(c, LIGHT_RADIUS, Colors.MUSTARD)
	else:
		draw_circle(c, LIGHT_RADIUS, Color(Colors.RUST_RED, UNLIT_ALPHA))
