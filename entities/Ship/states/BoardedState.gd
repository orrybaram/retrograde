extends ShipState
class_name BoardedState

## The ship waits outside a big derelict's breach while its drone is inside (InteriorHost).
## No stick and no ping; it is out of sight, still, parked at the derelict's breach_park()
## (just outside the mouth, nose out) - so a save made now records it there, and the
## flight it is handed back to on the way out starts from there at rest.
##
## The host stages the derelict (stage) before the transition, as Ship.dock_at does a berth;
## entered with nothing staged it parks where it is.

var derelict: BigDerelict = null
var _staged: BigDerelict = null

## What the next enter() parks outside.
func stage(at: BigDerelict) -> void:
	_staged = at

func enter() -> void:
	super.enter()
	derelict = _staged
	_staged = null
	if not is_ship_valid():
		return
	for field in ["want_turn_left", "want_turn_right", "want_strafe_left", "want_strafe_right",
			"want_thrust", "want_reverse_thrust", "want_boost"]:
		ship.set(field, false)
	for particles: GPUParticles2D in [ship.thruster_particles, ship.boost_particles, ship.side_thruster_particles]:
		if particles:
			particles.emitting = false
	if ship.sonar:
		ship.sonar.cancel()
	ship.drift_spin = 0.0
	park_ship(ship, park())
	ship.visible = false

func exit() -> void:
	if is_ship_valid():
		ship.visible = true
	derelict = null
	super.exit()

func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	state.linear_velocity = Vector2.ZERO
	state.angular_velocity = 0.0
	if derelict and is_instance_valid(derelict):
		state.transform = derelict.breach_park()

func allows_sonar() -> bool:
	return false

## Where the ship waits: outside the breach, or where it is with nothing staged.
func park() -> Transform2D:
	if derelict and is_instance_valid(derelict):
		return derelict.breach_park()
	return ship.global_transform if is_ship_valid() else Transform2D.IDENTITY

## The key of the derelict the drone is inside (Save writes it), or "".
func aboard_key() -> String:
	return derelict.key if derelict and is_instance_valid(derelict) else ""

## Put `body` at `at`, at rest, in the physics server and on the node alike.
static func park_ship(body: RigidBody2D, at: Transform2D) -> void:
	if body.is_inside_tree():
		var rid := body.get_rid()
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, at)
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	body.global_transform = at
	body.linear_velocity = Vector2.ZERO
	body.angular_velocity = 0.0
