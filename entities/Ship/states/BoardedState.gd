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
## - a turn that would swing the load into a wall, a door, a pillar or a big can is refused
##   (the ship doesn't turn), so in a lane it moves straight;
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
## A load is judged this much (px) bigger every way when a turn is tried, so in a lane its
## own cell's width (HoldCrate.GAP narrower than it) it can't turn at all.
const TURN_REACH := 1.5

var derelict: BigDerelict = null
var _staged: BigDerelict = null
var _mask_before := 0
var _release_held := 0.0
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
	var space := state.get_space_state()
	if not (ship.want_turn_left or ship.want_turn_right):
		state.angular_velocity = squared_spin(state.transform.get_rotation(), state.step)
	if state.angular_velocity != 0.0 and turn_blocked(space, f, state.transform, turned(state, state.angular_velocity * state.step)):
		state.angular_velocity = 0.0
	state.linear_velocity = kept_off_lip(space, f, state.transform, state.linear_velocity, state.step)
	state.linear_velocity = state.linear_velocity.limit_length(LADEN_SPEED)

## With a load on and no turn held, the ship settles square to the hold (the nearest quarter
## turn), so a can that just fits a doorway or a lane goes through straight instead of tilted.
## The spin that gets it there over a few steps (SQUARE_RATE per second of what's left).
const SQUARE_RATE := 10.0
static func squared_spin(rotation: float, step: float) -> float:
	var off := wrapf(rotation, -PI / 4.0, PI / 4.0)
	if absf(off) < 0.001:
		return 0.0
	return -off * minf(SQUARE_RATE, 0.5 / maxf(step, 0.0001))

## The body's transform turned by `angle` about its centre of mass, as the step would turn it.
static func turned(state: PhysicsDirectBodyState2D, angle: float) -> Transform2D:
	var com := state.transform * state.center_of_mass_local
	return Transform2D(angle, com) * Transform2D(0.0, -com) * state.transform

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

## Whether turning the ship from `now` to `next` would swing load `f` (judged TURN_REACH
## bigger) further into a wall, a door, the lip or a big can (Freight.stands_fast): such a
## turn is refused. A turn that eases it out is not, and a small crate it would knock aside
## doesn't count.
func turn_blocked(space: PhysicsDirectSpaceState2D, f: Freight, now: Transform2D, next: Transform2D) -> bool:
	var q := _load_query(f, next, -TURN_REACH, INTERIOR_LAYER | LIP_LAYER)
	var exclude: Array[RID] = [ship.get_rid()]
	var blocked := false
	for hit in space.intersect_shape(q, 16):
		var body: Object = hit.get("collider")
		if body is StaticBody2D or (body is Freight and (body as Freight).stands_fast()):
			blocked = true
		else:
			exclude.append(hit.get("rid"))
	if not blocked:
		return false
	q.exclude = exclude
	var deeper := _depth(space, q)
	q.transform = _load_query(f, now, -TURN_REACH, 0).transform
	return deeper > _depth(space, q) + 0.01

## How deep a query's shape sits in what it overlaps (px).
static func _depth(space: PhysicsDirectSpaceState2D, q: PhysicsShapeQueryParameters2D) -> float:
	var pts := space.collide_shape(q, 32)
	var d := 0.0
	for i in range(0, pts.size() - 1, 2):
		d = maxf(d, pts[i].distance_to(pts[i + 1]))
	return d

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
