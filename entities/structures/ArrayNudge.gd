extends AnimatableBody2D
class_name ArrayNudge

## SRV-7's lower solar wing. Still on its hinge at the power module, but left
## hanging out of true. It is not Freight and nothing clamps it: the ship pushes it home
## with its hull. Pressed against the wing and moving or thrusting so as to turn it back,
## the wing turns; within SNAP_ANGLE of true it swings the rest of the way and locks with the same
## clunk as a seated Section. It only ever turns toward true - a push the wrong way just
## meets a wing that will not give. The node's own transform is the wing seated; its
## rotation is how far off true it hangs. Seated state: the ledger's Progress.SEATED_SECTIONS.
##
## A ring (a Sweep or the dish's ping) reaching it while it hangs shows where it seats, the
## way an empty Mount shows its gap: the wing's shape at its seated pose, filled the same faint
## amber as a Mount's gap (SonarGlow's fill) and fading, with the found chime. No outline, no
## trace. Seated, it says nothing.

## How far off true a new game leaves it: well down, so it plainly hangs.
const HANG_ANGLE := deg_to_rad(50.0)
## Hanging, the wing sways limply on its hinge, this much either way, this slowly. Looks
## only: the push and the lock work on where it hangs, not the sway.
const SWAY := deg_to_rad(2.5)
const SWAY_PERIOD := 4.2
## Close enough to true to swing home.
const SNAP_ANGLE := deg_to_rad(3.0)
## The ship counts as pressing on the wing with its centre this close to it (px).
const REACH := 16.0
## How much of the turn the ship's push would give the wing actually reaches it, and the
## fastest the wing will turn. A deliberate shove, not a flick.
const PUSH_GAIN := 0.8
const MAX_TURN_SPEED := deg_to_rad(35.0)
## Held against the wing the hull barely moves, so thrusting counts as pushing at this
## speed (px/s) along the way the engine drives - forward, or back on reverse thrust.
const THRUST_PUSH := 120.0
const LOCK_TIME := 0.3
## How long the seated ghost's fill takes to fade once a ring shows it: a Mount gap's whole
## found answer (SonarGlow.FOUND_LIFE), so it reads as long.
const GHOST_FADE := SonarGlow.FOUND_LIFE

@export var section := Sections.SOLAR_ARRAY_2
@export var hang_angle := HANG_ANGLE

var seated := false
var _home: Transform2D
var _reach: PackedVector2Array
var _locking: Tween
var _sway_clock := 0.0
## Sparks at the hinge and a red strobe on the hull beside it, while the wing hangs.
var alarm: CutAlarm
## Where it seats, a faint fill: on the station like the alarm, there only while the wing hangs.
var ghost: Node2D
## When the ghost's fill shows (_sway_clock), after a ring reached the wing.
var _ghost_at := -INF
var _chime: FoundChime
## Whether the fill was drawn last frame, so the frame it goes dark is drawn too.
var _ghost_drawn := false

func _ready() -> void:
	add_to_group("nudges")
	add_to_group("sonar_listeners")
	_home = transform
	# It hangs off the station's own hull: the two never push on each other
	if get_parent() is PhysicsBody2D:
		add_collision_exception_with(get_parent())
	var shape := get_node_or_null("Collision") as CollisionPolygon2D
	if shape:
		var grown := Geometry2D.offset_polygon(shape.polygon, REACH)
		_reach = grown[0] if not grown.is_empty() else shape.polygon
	_build_alarm()
	_build_ghost()
	EventBus.planets_restored.connect(refresh)
	refresh()

## Where the wing sits seated, in its parent's space: its transform once it is locked true.
func home_transform() -> Transform2D:
	return _home

## Match the saved or new game: locked true, or hanging off it.
func refresh() -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	_show_seated(gs != null and gs.progress.holds(Progress.SEATED_SECTIONS, section))

func _show_seated(on: bool) -> void:
	if _locking:
		_locking.kill()
	seated = on
	if alarm:
		alarm.active = not on
	_show_ghost_surface(not on)
	transform = _home * Transform2D(0.0 if on else hang_angle, Vector2.ZERO)

## How far off true it hangs right now (radians, clockwise on screen).
func off_true() -> float:
	return angle_difference(_home.get_rotation(), rotation)

func _process(delta: float) -> void:
	_sway_clock += delta
	if ghost and (is_ghost_showing() or _ghost_drawn):
		ghost.queue_redraw()
	var visual := get_node_or_null("Visual") as Node2D
	if visual == null:
		return
	if seated:
		visual.rotation = 0.0
		return
	visual.rotation = sway_at(_sway_clock)

## The limp sway `t` s in, round the hinge.
static func sway_at(t: float) -> float:
	return sin(t * TAU / SWAY_PERIOD) * SWAY

func _physics_process(delta: float) -> void:
	if seated:
		return
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not is_pressing(ship.global_position):
		return
	# Work in the station's frame, relative to the station's own motion
	var station := get_parent() as Node2D
	var frame := station.global_transform if station else Transform2D.IDENTITY
	var carrier := (station as RigidBody2D).linear_velocity if station is RigidBody2D else Vector2.ZERO
	var at := frame.affine_inverse() * ship.global_position
	var push := frame.basis_xform_inv(ship_push(ship, carrier))
	var off := push_step(off_true(), _home.origin, at, push, delta)
	transform = _home * Transform2D(off, Vector2.ZERO)
	if absf(off) <= SNAP_ANGLE:
		lock()

## How hard `ship` is pushing, as a velocity relative to the station moving at `carrier`:
## how it is moving, plus the thrust it is putting into whatever it is up against.
static func ship_push(ship: Ship, carrier: Vector2) -> Vector2:
	var heading := Vector2.RIGHT.rotated(ship.global_rotation)
	var thrust := (1.0 if ship.want_thrust else 0.0) - (1.0 if ship.want_reverse_thrust else 0.0)
	return ship.linear_velocity - carrier + heading * thrust * THRUST_PUSH

## Whether a ship with its centre at `at` (global) is pressing on the wing.
func is_pressing(at: Vector2) -> bool:
	return not _reach.is_empty() and Geometry2D.is_point_in_polygon(to_local(at), _reach)

## One step of a push: a wing `off` radians off true, hinged at `hinge`, pressed at `at`
## by something moving at `push` (all in the same frame) for `dt` s. Returns how far off
## true it is after. It turns only toward true, never past it, and no faster than
## MAX_TURN_SPEED.
static func push_step(off: float, hinge: Vector2, at: Vector2, push: Vector2, dt: float) -> float:
	var r := at - hinge
	if r.length_squared() < 1.0 or is_zero_approx(off):
		return off
	var spin := r.cross(push) / r.length_squared() * PUSH_GAIN
	if signf(spin) == signf(off) or is_zero_approx(spin):
		return off
	var turn := minf(absf(spin), MAX_TURN_SPEED) * dt
	return signf(off) * maxf(absf(off) - turn, 0.0)

## Swing the last of the way and lock: seated from here on, and saved at once.
func lock() -> void:
	if seated:
		return
	seated = true
	_show_ghost_surface(false)
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.SEATED_SECTIONS, section)
	_locking = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_locking.tween_property(self, "transform", _home, LOCK_TIME)
	_locking.tween_callback(func() -> void:
		Mount.clunk(self)
		if alarm:
			alarm.active = false
		Sfx.play(&"section_seat")
		EventBus.section_seated.emit(section))

## On the station, not the wing, so it stays put while the wing turns: the hinge's torn
## lines spark out along the wing's root, and a lamp sits on the hull beside it.
func _build_alarm() -> void:
	var station := get_parent() as Node2D
	if station == null:
		return
	alarm = CutAlarm.new()
	alarm.name = "NudgeAlarm"
	alarm.z_index = 2
	alarm.transform = _home
	alarm.segments = [[Vector2(0, -20), Vector2(0, 20), Vector2.RIGHT]]
	alarm.lamps = PackedVector2Array([Vector2(-10, -14)])
	station.add_child.call_deferred(alarm)

## A ring reaches the middle of the wing, wherever it hangs.
func sonar_point() -> Vector2:
	var shape := get_node_or_null("Collision") as CollisionPolygon2D
	if shape == null or shape.polygon.is_empty():
		return global_position
	var mid := Vector2.ZERO
	for p in shape.polygon:
		mid += p
	return to_global(mid / shape.polygon.size())

## Hanging, it answers a ring by showing where it seats: the faint fill, FOUND_DELAY on.
## A ring while it shows starts it again.
func on_sonar_touched(_strength := 1.0) -> void:
	if seated or ghost == null:
		return
	_ghost_at = _sway_clock + SonarGlow.FOUND_DELAY
	if _chime:
		_chime.chime.call_deferred()
	ghost.queue_redraw()

## Whether the seated fill is showing, or due to (a ring has just reached the wing).
func is_ghost_showing() -> bool:
	return ghost != null and ghost.visible and _sway_clock - _ghost_at < GHOST_FADE

## There while it hangs; seated, gone at once.
func _show_ghost_surface(on: bool) -> void:
	if ghost == null:
		return
	if not on:
		_ghost_at = -INF
	ghost.visible = on
	ghost.queue_redraw()

## On the station, at the wing's seated pose, like the alarm: the wing's shape, filled the
## faint amber of an empty Mount's gap when a ring finds it (SonarGlow's fill_polygons).
func _build_ghost() -> void:
	var station := get_parent() as Node2D
	var shape := get_node_or_null("Visual") as Polygon2D
	if station == null or shape == null:
		return
	ghost = Node2D.new()
	ghost.name = "NudgeGhost"
	ghost.z_index = 2
	ghost.transform = _home
	ghost.visible = not seated
	var poly := shape.polygon.duplicate()
	ghost.draw.connect(func() -> void:
		var t := _sway_clock - _ghost_at
		var a := maxf(0.0, 1.0 - t / GHOST_FADE) if t >= 0.0 else 0.0
		_ghost_drawn = a > 0.0
		if _ghost_drawn:
			ghost.draw_colored_polygon(poly, Color(Colors.PRIMARY, SonarGlow.FILL_ALPHA * SonarGlow.FILL_PEAK * a)))
	_chime = FoundChime.new()
	_chime.name = "FoundChime"
	ghost.add_child(_chime)
	station.add_child.call_deferred(ghost)

func is_locking() -> bool:
	return _locking != null and _locking.is_running()
