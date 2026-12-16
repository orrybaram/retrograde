extends StaticBody2D
class_name GrateLock

## A door's lock, set in a derelict's wall behind a grate (Interior: a letter `a` for door
## `1`, `b` for `2`, ...). The ship can't get at it; a ring can, through the grate
## (SonarMaterial.GRATE), if it still reaches that far. The lock is solid (SonarMaterial.LOCK)
## and listens (`sonar_listeners`, in the interior's realm): the ring is heard at the lock's
## face where it still has SonarRing.FIND of its amplitude, which past a grate means where the
## ring still reaches at all (a grate takes reach, not amplitude). An ordinary ring gets through
## one grate tile; a deeper run needs a stronger one.
##
## Heard, it shows the white touch where the ring met it (its own SonarGlow), then the mustard
## found trace with the FoundChime (SonarGlow.trace_from), its lever flips up and its beacon
## goes from a red strobe to steady green; OPEN_DELAY
## later its door opens (Door.open). `heard` goes out at once, so the interior can mark the
## door open in Progress before the leaf has moved.
##
## A `linked` lock (Interior.crew_door's) is the ship's computer's: a ring gets it to answer
## instead, every time, OPEN_DELAY after it is heard (`answered`), and the Interior puts the
## computer up. Its door waits for `unlock`, which the computer's door row calls.

signal heard
signal answered

const OPEN_DELAY := 0.9
## The breaker panel on the wall (drawn through the interior's lamp, `lamp`): its size, and
## the lever's travel, down while locked and up once heard.
const PANEL := Vector2(24, 32)
const PANEL_FILL := Color(0.165, 0.153, 0.129)  # #2A2721
const PANEL_EDGE := Color(0.541, 0.502, 0.408)  # #8A8068
const LEVER := Color(0.702, 0.659, 0.533)       # #B3A888
## The beacon: a lamp on the panel that strobes red on a BEAT (a sharp flash and a slow fall,
## never quite out) and throws a pool of red up past the panel (beacon_light, through the
## grate above it), steady SIGNAL_GREEN once heard.
const BEAT := 1.6
const BEACON_OFFSET := Vector2(0, -30)
const BEACON_RADIUS := 110.0
const BEACON_STRENGTH := 0.95
const HEARD_STRENGTH := 0.6

var door: Door = null
## The lock's cell, as a rect in the interior's space (this body sits at the interior's origin).
var rect := Rect2()
var glow: SonarGlow = null
## The interior's lamp, for the panel (Interior hands it over before this enters the tree).
var lamp: Material = null
var _panel: Node2D = null
var _t := 0.0
var _heard := false
## Seconds until the door opens (-1: not counting).
var _open_in := -1.0
## A ring raises the ship's computer, not the door.
var linked := false
## Seconds until a linked lock answers (-1: no ring heard).
var _answer_in := -1.0

func _ready() -> void:
	add_to_group("sonar_listeners")
	add_to_group("grate_locks")
	_panel = Node2D.new()
	_panel.name = "Panel"
	_panel.material = lamp
	_panel.show_behind_parent = true
	_panel.draw.connect(_draw_panel)
	add_child(_panel)

func is_heard() -> bool:
	return _heard

## Already open (a load past it): lit, nothing to wait for.
func set_heard_quietly() -> void:
	_heard = true
	_redraw()

func sonar_point() -> Vector2:
	return to_global(rect.get_center())

## A linked lock has heard a ring and is about to answer.
func is_answering() -> bool:
	return _answer_in >= 0.0

## The computer lets the door go: what hearing a ring does for any other lock, at once.
func unlock() -> void:
	if _heard:
		return
	_heard = true
	_redraw()
	heard.emit()
	if door:
		door.open()

func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	if is_answering() or (_heard and not linked):
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship and boxed_in(ship):
		return
	if glow:
		glow.trace_from(ship.global_position if ship else sonar_point())
	Sfx.play(&"grate_unlock")
	if linked:
		_answer_in = OPEN_DELAY
		return
	_heard = true
	_open_in = OPEN_DELAY
	_redraw()
	heard.emit()

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _answer_in >= 0.0:
		_answer_in -= delta
		if _answer_in <= 0.0:
			_answer_in = -1.0
			answered.emit()
	if _open_in < 0.0:
		return
	_open_in -= delta
	if _open_in <= 0.0:
		_open_in = -1.0
		if door:
			door.open()

func _redraw() -> void:
	queue_redraw()
	if _panel:
		_panel.queue_redraw()

## The beacon's strength now, 0 to 1: a flash on each BEAT falling away, steady once heard.
func beacon() -> float:
	if _heard:
		return 1.0
	return 0.25 + 0.75 * exp(-fmod(_t, BEAT) / BEAT * 7.0)

func beacon_color() -> Color:
	return Colors.SIGNAL_GREEN if _heard else Colors.RUST_RED

## The beacon's pool for the interior's lamp: global x, y, radius and how bright.
func beacon_light() -> Vector4:
	var at := to_global(rect.get_center() + BEACON_OFFSET)
	return Vector4(at.x, at.y, BEACON_RADIUS, HEARD_STRENGTH if _heard else BEACON_STRENGTH * beacon())

## The panel and its lever, lit by the lamp like the wall it is on.
func _draw_panel() -> void:
	var c := rect.get_center()
	var box := Rect2(c - PANEL * 0.5, PANEL)
	_panel.draw_rect(box, PANEL_FILL)
	_panel.draw_rect(box, PANEL_EDGE, false, 2.0)
	_panel.draw_rect(Rect2(c.x - 2, box.position.y + 10, 4, 16), Colors.SPACE)
	var lever := Rect2(c.x - 6, box.position.y + (11.0 if _heard else 21.0), 12, 5)
	_panel.draw_rect(lever, LEVER)
	_panel.draw_rect(lever, Colors.CREAM_SOFT, false, 1.0)

## The beacon's lamp and a faint rim round the panel, over the dark.
func _draw() -> void:
	var c := rect.get_center()
	var box := Rect2(c - PANEL * 0.5, PANEL).grow(0.5)
	draw_rect(box, Color(Colors.HULL_LIGHT, 0.3), false, 1.0)
	var b := beacon()
	var col := beacon_color()
	var lamp_at := Vector2(c.x, box.position.y + 5.0)
	draw_circle(lamp_at, 9.0, Color(col, 0.18 * b))
	draw_rect(Rect2(lamp_at - Vector2(3, 2), Vector2(6, 4)), Color(col, b))

## Whether a hold container (HoldCrate) stands between the ship and the lock: a ring that
## gets round it doesn't count, so whatever sits on the pit over a grate has to be moved first.
## Walls, grates and doors are passed over here: they are the ring's business (SonarMaterial).
func boxed_in(ship: Node2D) -> bool:
	var space := get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(ship.global_position, sonar_point(), collision_layer)
	var skip: Array[RID] = [get_rid()]
	if ship is CollisionObject2D:
		skip.append((ship as CollisionObject2D).get_rid())
	for _i in 32:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return false
		if hit.collider is HoldCrate:
			return true
		skip.append(hit.rid)
	return false
