extends FlyingState
class_name BoardedState

## The ship flying inside a big derelict (InteriorHost). It is free flight as anywhere, with
## the same thrust, turn, strafe, boost, crash damage and ping (it is a FlyingState). It
## leaves out what only the open world has: no berth to dock at, nothing to harvest. Its
## body also meets the interior's walls (INTERIOR_LAYER) for as long as it is aboard.
##
## The Freight magnet works in here on the hold's containers (HoldCrate, group
## CONTAINER_GROUP): held `action` with the nose near a Lug draws the ship onto it
## (FlyingState._draw_onto_lug) and clamps it (Ship.carry). The ship stays in this state
## laden; holding `action` for CarryingState.RELEASE_HOLD lets go. Laden:
## - it is held to LADEN_SPEED;
## - it moves only straight along the Lug it holds, pushing or pulling the load: no turn and
##   no strafe, and it is held to the line it clamped on (LANE_GAIN), so the load stays square
##   to the grid. To move a load the other way, let go and take another of its Lugs;
## - the load is kept off the cargo floor's lip (LIP_LAYER), which the ship's own body never
##   meets: what would carry the load into it is taken off the ship's velocity.
## Leaving the derelict with a load on lets go of it first (into its hold).
##
## While the ship is inside, the world outside is frozen (WorldFreeze), so the Aux cell
## holds (Ship._drains_cell) and no tow comes (Ship.can_be_towed). Knocks into the walls
## still cost the cell like any other hit.
##
## A save made aboard records the ship parked outside the breach (park(), aboard_key()), and
## the load resumes there in flight.
##
## The host stages the derelict (stage) before the transition, as Ship.dock_at does a berth.

## HoldCrate.GROUP (by name: this class does not name the containers).
const CONTAINER_GROUP := &"hold_crates"
## Top speed with a container clamped (px/s).
const LADEN_SPEED := 140.0
## Laden, how hard the ship is drawn back onto the line it clamped on (per second of
## offset), and the fastest it is drawn (px/s).
const LANE_GAIN := 8.0
const LANE_SPEED := 40.0

var derelict: BigDerelict = null
var _staged: BigDerelict = null
var _mask_before := 0
var _release_held := 0.0
## The load the ship is held to a line for, and where that line is: the ship's offset across
## its heading (global px) when it clamped.
var _lane_load: Freight = null
var _lane := 0.0
## What the prompt under the ship says aboard (the interior shows it: Ship.aboard_prompt).
var prompt := ""

## What the next enter() is aboard.
func stage(at: BigDerelict) -> void:
	_staged = at

func enter() -> void:
	super.enter()
	derelict = _staged
	_staged = null
	_release_held = 0.0
	_lane_load = null
	prompt = ""
	if not is_ship_valid():
		return
	ship.drift_spin = 0.0
	if ship.sonar:
		ship.sonar.cancel()
	_mask_before = ship.collision_mask
	ship.collision_mask = _mask_before | INTERIOR_LAYER

func exit() -> void:
	if is_ship_valid():
		if ship.is_carrying():
			ship._release_freight()
		ship.collision_mask = _mask_before
	derelict = null
	_lane_load = null
	prompt = ""
	super.exit()

## Nothing to dock at or harvest in here: `action` is the ping, the magnet, or laden, the
## hold that lets go.
func _update_action() -> void:
	if ship.is_carrying():
		_update_release()
		return
	prompt = ""
	_update_magnet()

func _update_release() -> void:
	if _action_armed and Input.is_action_pressed("action") and ControlLock.allows(ControlLock.RELEASE):
		_release_held += get_physics_process_delta_time()
	else:
		_release_held = 0.0
	if _release_held >= CarryingState.RELEASE_HOLD:
		_release_held = 0.0
		_action_armed = false  # the hold that let go doesn't also take hold again
		prompt = ""
		ship.let_go()
		return
	prompt = CarryingState.action_label(_release_held / CarryingState.RELEASE_HOLD, false)

## The hold's containers.
func _magnet_candidates() -> Array[Node]:
	return ship.get_tree().get_nodes_in_group(CONTAINER_GROUP)

func _update_reach() -> void:
	if ship.is_carrying():
		_show_reach(null)
		return
	super._update_reach()

func allows_sonar() -> bool:
	return not (is_ship_valid() and ship.is_carrying()) and super.allows_sonar()

func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	super.integrate_forces(state)
	if not is_ship_valid() or not ship.is_carrying():
		return
	var f := ship.freight
	var rotation := state.transform.get_rotation()
	var axis := Vector2.RIGHT.rotated(snappedf(rotation, PI / 2.0))
	if _lane_load != f:
		_lane_load = f
		_lane = state.transform.origin.dot(axis.orthogonal())
	state.angular_velocity = squared_spin(rotation, state.step)
	state.linear_velocity = on_lane(state.linear_velocity, state.transform.origin, axis, _lane)
	state.linear_velocity = kept_off_lip(state.get_space_state(), f, state.transform, state.linear_velocity, state.step)
	state.linear_velocity = state.linear_velocity.limit_length(LADEN_SPEED)

## `velocity` for a laden ship at `at` heading along `axis` (a quarter turn): only what goes
## along `axis` kept (a push or a pull), plus a draw back onto the line `lane` across it.
static func on_lane(velocity: Vector2, at: Vector2, axis: Vector2, lane: float) -> Vector2:
	var across := axis.orthogonal()
	var off := at.dot(across) - lane
	return axis * velocity.dot(axis) + across * clampf(-off * LANE_GAIN, -LANE_SPEED, LANE_SPEED)

## With a load on, the ship holds square to the hold (the nearest quarter turn) whatever is
## held, so the load goes straight down a lane or through a doorway instead of tilted.
## The spin that gets it there over a few steps (SQUARE_RATE per second of what's left).
const SQUARE_RATE := 10.0
static func squared_spin(rotation: float, step: float) -> float:
	var off := wrapf(rotation, -PI / 4.0, PI / 4.0)
	if absf(off) < 0.001:
		return 0.0
	return -off * minf(SQUARE_RATE, 0.5 / maxf(step, 0.0001))

## A query for load `f`'s box (shrunk by `margin`) with the ship at `ship_xform`.
func _load_query(f: Freight, ship_xform: Transform2D, margin: float, mask: int) -> PhysicsShapeQueryParameters2D:
	var box := Freight.bounds(f.outline)
	var shape := RectangleShape2D.new()
	shape.size = (box.size - Vector2.ONE * 2.0 * margin).max(Vector2.ONE)
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape
	q.transform = ship_xform * f.transform * Transform2D(0.0, box.get_center())
	q.collision_mask = mask
	q.exclude = [ship.get_rid()]
	return q

## `velocity` with whatever would carry load `f` into the lip this step taken off.
func kept_off_lip(space: PhysicsDirectSpaceState2D, f: Freight, ship_xform: Transform2D,
		velocity: Vector2, step: float) -> Vector2:
	if velocity == Vector2.ZERO:
		return velocity
	var q := _load_query(f, ship_xform, 0.5, LIP_LAYER)
	q.motion = velocity * step
	var cast := space.cast_motion(q)
	if cast.size() < 2 or cast[1] >= 1.0:
		return velocity
	q.transform = q.transform.translated(q.motion * cast[1])
	q.motion = Vector2.ZERO
	var info := space.get_rest_info(q)
	if info.is_empty():
		return Vector2.ZERO
	var n: Vector2 = info["normal"]
	var into := velocity.dot(n)
	return velocity - n * into if into < 0.0 else velocity

## It is inside one already.
func _can_approach() -> bool:
	return false

## Where a save made aboard puts the ship: outside the breach, or where it is with no
## derelict.
func park() -> Transform2D:
	if derelict and is_instance_valid(derelict):
		return derelict.breach_park()
	return ship.global_transform if is_ship_valid() else Transform2D.IDENTITY

## The key of the derelict the ship is inside (Save writes it), or "".
func aboard_key() -> String:
	return derelict.key if derelict and is_instance_valid(derelict) else ""

## Put `body` at `at`, moving at `velocity`, in the physics server and on the node alike.
static func place_ship(body: RigidBody2D, at: Transform2D, velocity := Vector2.ZERO) -> void:
	if body.is_inside_tree():
		var rid := body.get_rid()
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, at)
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, velocity)
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	body.global_transform = at
	body.linear_velocity = velocity
	body.angular_velocity = 0.0
