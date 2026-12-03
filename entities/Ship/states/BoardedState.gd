extends FlyingState
class_name BoardedState

## The ship flying inside a big derelict (InteriorHost). It is free flight as anywhere, with
## the same thrust, turn, strafe, boost, crash damage and ping (it is a FlyingState). It
## leaves out what only the open world has: no berth to dock at, no Freight for the magnet,
## nothing to harvest. Its body also meets the interior's walls (INTERIOR_LAYER) for as
## long as it is aboard.
##
## While the ship is inside, the world outside is frozen (WorldFreeze), so the Aux cell
## holds (Ship._drains_cell) and no tow comes (Ship.can_be_towed). Knocks into the walls
## still cost the cell like any other hit.
##
## A save made aboard records the ship parked outside the breach (park(), aboard_key()), and
## the load resumes there in flight.
##
## The host stages the derelict (stage) before the transition, as Ship.dock_at does a berth.

var derelict: BigDerelict = null
var _staged: BigDerelict = null
var _mask_before := 0

## What the next enter() is aboard.
func stage(at: BigDerelict) -> void:
	_staged = at

func enter() -> void:
	super.enter()
	derelict = _staged
	_staged = null
	if not is_ship_valid():
		return
	ship.drift_spin = 0.0
	if ship.sonar:
		ship.sonar.cancel()
	_mask_before = ship.collision_mask
	ship.collision_mask = _mask_before | INTERIOR_LAYER

func exit() -> void:
	if is_ship_valid():
		ship.collision_mask = _mask_before
	derelict = null
	super.exit()

## Nothing to dock at, clamp or harvest in here: `action` is only the ping.
func _update_action() -> void:
	pass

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
