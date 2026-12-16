extends ShipState
class_name AdriftState

## The reserve has run out: no engine, no sonar, no clamp, no dashboard. The ship drifts on as
## it was going, slowing a little and turning over, while the world goes on round it. After
## SILENCE the prompt offers a call for a tow, and waits for as long as the pilot likes: the
## game never makes the call for them. Main puts the ship in here (Ship.lose_power) and takes
## it home once `Ship.tow_called` goes out.

## Seconds in the dark before the prompt comes up.
const SILENCE := 3.0
const CALL := "CALL FOR A TOW"
## The slow turn the ship falls into (rad/s), and how quickly it does (rad/s per second).
const TUMBLE := 0.1
const TUMBLE_EASE := 0.25
## A fast ship loses this share of its speed a second, down to DRIFT_SPEED (px/s).
const SLOW := 0.2
const DRIFT_SPEED := 40.0

var _age := 0.0
## `action` must be seen up once before a press counts: a key held as the power went is not a call.
var _armed := false
var _called := false
var _tumble := TUMBLE


func allows_sonar() -> bool:
	return false


## Whether the prompt is up, waiting on the pilot.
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
	# Every step: scrap drifting out of reach clears the prompt behind this state's back
	EventBus.action_message_changed.emit(EventBus.action_prompt(CALL))
	if _armed and Input.is_action_just_pressed("action"):
		_called = true
		EventBus.action_message_changed.emit("")
		ship.tow_called.emit()


func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	state.angular_velocity = move_toward(state.angular_velocity, _tumble, TUMBLE_EASE * state.step)
	var speed := state.linear_velocity.length()
	if speed > DRIFT_SPEED:
		state.linear_velocity *= maxf(speed * (1.0 - SLOW * state.step), DRIFT_SPEED) / speed
