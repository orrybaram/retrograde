extends ShipState
class_name PlanetLandedState

## The ship sitting on a planet's surface, over an ore seam. (LandedState is docking.)
## Entered from FlyingState on a gentle touchdown (see Touchdown). The ship settles on
## the ground and then locks to the planet, riding its orbit; engines are off, so no fuel
## burns. The seam is only where the ship can set down: ore is out of the economy (#256),
## so there is no mining here and `action` does nothing. (OreDeposit still keeps its
## harvest sweep and GemData its ore rolls, for when seams are worked again.)
## Thrust lifts off. Nothing is thrown and
## nothing is charged: the ship is released where it stands, at rest relative to the
## planet, and climbs out of the gravity well on its own engines for as long as the player
## holds thrust. A heavy planet makes that climb longer, so it burns more
## thruster fuel - and running dry on the way up strands the ship where it sits.
## Owns the landed camera zoom.

const CAMERA_ZOOM := Vector2(1.5, 1.5)
const LANDED_HEIGHT := 13.0  # bare ship centre above the surface (tail length)
const SETTLE_TIME := 0.35

var ore: OreDeposit = null

var _offset := Vector2.ZERO  # locked position relative to the planet centre
var _start_offset := Vector2.ZERO
var _start_rotation := 0.0
var _settle := 0.0
var _launching := false

func enter() -> void:
	super.enter()
	ore = ship.get_meta("pending_ore", null) as OreDeposit
	ship.remove_meta("pending_ore")
	if not is_instance_valid(ore) or not is_instance_valid(ore.planet):
		ore = null
		_exit_to_flying.call_deferred()
		return
	Sfx.play(&"touchdown")

	var planet := ore.planet
	_start_offset = ship.global_position - planet.global_position
	_start_rotation = ship.rotation
	_offset = ground_offset(ore, ship.global_position, ship.aft_overhang)
	_settle = 0.0
	_launching = false

	ship.want_thrust = false
	ship.want_reverse_thrust = false
	ship.want_boost = false
	ship.want_turn_left = false
	ship.want_turn_right = false
	ship.want_strafe_left = false
	ship.want_strafe_right = false
	_flying()._update_particles()
	ship.camera.zoom_camera_in(CAMERA_ZOOM)
	ship.damage_shake_time = ship.harvest_lockon_shake_duration
	ship.damage_shake_current_intensity = ship.harvest_lockon_shake_intensity

	# Arrived: the seam target has done its job
	if NavSystem.get_target() == ore.tracking_target():
		NavSystem.clear()
	EventBus.action_message_changed.emit("")

func exit() -> void:
	super.exit()
	ore = null
	_launching = false
	EventBus.action_message_changed.emit("")
	ship.camera.zoom_camera_out()

## Where the ship sits relative to the planet centre: straight out from the surface at
## its touchdown bearing, held within reach of the seam, standing on the tail of whatever
## is fitted furthest aft (`overhang`, Ship.aft_overhang).
static func ground_offset(deposit: OreDeposit, ship_position: Vector2, overhang := 0.0) -> Vector2:
	var planet := deposit.planet
	var bearing := (ship_position - planet.global_position).angle()
	var reach := deposit.reach_angle()
	var clamped := deposit.global_rotation + clampf(angle_difference(deposit.global_rotation, bearing), -reach, reach)
	return Vector2.from_angle(clamped) * (deposit.surface_radius() + LANDED_HEIGHT + overhang)

func physics_process(delta: float) -> void:
	if not is_ship_valid() or not ore:
		return
	_settle += delta
	_flying()._update_camera_shake(delta)
	if _launching or _flying()._is_ui_blocking_input():
		return
	if Input.is_action_pressed("thrust"):
		lift_off()

## What the ship rides when the day turns (Ship.ride_day): the planet it stands on. Its
## offsets are from the planet's centre, so the move needs nothing else.
func day_anchor() -> Node2D:
	return ore.planet if is_instance_valid(ore) and is_instance_valid(ore.planet) else null

## Release the ship. Nothing is charged for it: the climb is the player's to fly, on
## ordinary thruster fuel, and running the tank dry on the way up strands them.
func lift_off() -> void:
	_launching = true
	Sfx.play(&"liftoff")
	ship.thruster_particles.emitting = true

func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if not is_ship_valid() or not ore or not is_instance_valid(ore.planet):
		return
	var planet := ore.planet
	var up := _offset.normalized()
	if _launching:
		# Released where it stands, matching the planet, with no push of its own: from
		# here the engines do the lifting and gravity fights them.
		state.linear_velocity = planet.linear_velocity
		state.angular_velocity = 0.0
		_launching = false
		_flying().ignore_ground_for(FlyingState.LIFTOFF_GRACE)
		_exit_to_flying.call_deferred()
		return
	var t := ease(clampf(_settle / SETTLE_TIME, 0.0, 1.0), 0.5)
	state.transform = Transform2D(
		lerp_angle(_start_rotation, up.angle(), t),
		planet.global_position + _start_offset.lerp(_offset, t))
	state.linear_velocity = planet.linear_velocity
	state.angular_velocity = 0.0

func _flying() -> FlyingState:
	return ship.state_machine.states.get("FlyingState") as FlyingState

func _exit_to_flying() -> void:
	if ship.state_machine.current_state == self:
		ship.state_machine.change_state("FlyingState")
