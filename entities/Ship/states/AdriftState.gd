extends ShipState
class_name AdriftState

const SILENCE := 3.0
const CALL := &"PROMPT_CALL_FOR_A_TOW"
const TUMBLE := 0.1
const TUMBLE_EASE := 0.25
const SLOW := 0.2
const DRIFT_SPEED := 40.0

var _age := 0.0
# `action` must be seen up once before a press counts.
var _armed := false
var _called := false
var _tumble := TUMBLE


func allows_sonar() -> bool:
	return false


func is_waiting() -> bool:
	return _age >= SILENCE and not _called


func enter() -> void:
	super.enter()
	_age = 0.0
	_armed = false
	_called = false
	if not is_ship_valid():
		return
	ship.want_thrust = false
	ship.want_reverse_thrust = false
	ship.want_turn_left = false
	ship.want_turn_right = false
	ship.want_strafe_left = false
	ship.want_strafe_right = false
	ship.want_boost = false
	for particles in [ship.thruster_particles, ship.boost_particles, ship.side_thruster_particles]:
		if particles:
			particles.emitting = false
	_tumble = -TUMBLE if ship.angular_velocity < 0.0 else TUMBLE
	EventBus.action_message_changed.emit("")


func exit() -> void:
	EventBus.action_message_changed.emit("")
	super.exit()


func physics_process(delta: float) -> void:
	if not is_ship_valid():
		return
	ship.sleeping = false
	(ship.state_machine.states["FlyingState"] as FlyingState)._update_camera_shake(delta)
	if _called:
		return
	_age += delta
	if not Input.is_action_pressed("action"):
		_armed = true
	if not is_waiting():
		return
	EventBus.action_message_changed.emit(EventBus.action_prompt(Loc.t(CALL)))
	if _armed and Input.is_action_just_pressed("action"):
		_called = true
		EventBus.action_message_changed.emit("")
		ship.tow_called.emit()


func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	state.angular_velocity = move_toward(state.angular_velocity, _tumble, TUMBLE_EASE * state.step)
	var speed := state.linear_velocity.length()
	if speed > DRIFT_SPEED:
		state.linear_velocity *= maxf(speed * (1.0 - SLOW * state.step), DRIFT_SPEED) / speed
