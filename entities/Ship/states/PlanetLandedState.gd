extends ShipState
class_name PlanetLandedState

const CAMERA_ZOOM := Vector2(1.5, 1.5)
const LANDED_HEIGHT := 13.0
const SETTLE_TIME := 0.35

var ore: OreDeposit = null

var _offset := Vector2.ZERO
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

	if NavSystem.get_target() == ore.tracking_target():
		NavSystem.clear()
	EventBus.action_message_changed.emit("")

func exit() -> void:
	super.exit()
	ore = null
	_launching = false
	EventBus.action_message_changed.emit("")
	ship.camera.zoom_camera_out()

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

func day_anchor() -> Node2D:
	return ore.planet if is_instance_valid(ore) and is_instance_valid(ore.planet) else null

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
