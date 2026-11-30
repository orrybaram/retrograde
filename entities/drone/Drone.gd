extends CharacterBody2D
class_name Drone

## The little drone the ship puts through a derelict's breach (Interior): what the player
## flies while boarded. Flown like the ship, scaled down - the same keys (thrust, turn,
## strafe; reverse brakes it to a stop rather than backing it up), a top speed, a gentle
## drag - and it carries the ship's ping: a SonarPulse of its own, a Sweep with the normal
## recharge, tapped or charged on `action` exactly as the ship's is. Rings shape round the
## interior's walls only (the interior is a realm of its own, SonarSurface.realm_of).
##
## A wall is a soft knock: the drone bounces off at BOUNCE of the speed it hit with, gets a
## small jolt and a flash, and takes no damage - there is nothing to damage.
##
## Its lamp is drawn here, a faint warm pool; the interior's art is what it lights
## (Interior's lamp shader reads `global_position`).

## A wall knocked into at more than KNOCK_SPEED (px/s, into the wall).
signal knocked(speed: float)

const RADIUS := 6.0
## px/s² along the nose while thrust is held, and the stop rate while reverse is.
const THRUST := 240.0
const MAX_SPEED := 150.0
## rad/s while a turn key is held.
const TURN_SPEED := 3.6
## Velocity lost per second, as a rate (v *= exp(-DAMPING * dt)).
const DAMPING := 0.55
## Share of the speed into a wall it comes back off it with; along the wall it keeps.
const BOUNCE := 0.35
## Strafing pushes at this share of THRUST, as the ship's side jets do.
const STRAFE_POWER := 0.6
## The least speed into a wall that shows as a knock.
const KNOCK_SPEED := 20.0
## The lamp's reach (px): the dark inside is lit this far round the drone.
const LAMP_RADIUS := 70.0
## Physics layer the interior's walls and the drone share (project layer 12, "interior").
const INTERIOR_LAYER := 1 << 11
const CAMERA_ZOOM := 2.0

var sonar: SonarPulse = null
var camera: Camera2D = null
## Knocks so far (for scenarios and tests).
var knocks := 0
## The prompt shown under the drone (IndicatorManager), set by the interior: "" for none.
var prompt := ""
var want_thrust := false
var want_reverse := false
var want_turn := 0.0
var want_strafe := 0.0
## This hold of `action` began somewhere a ping isn't allowed (a menu): it is ignored until
## the key comes up, as the ship's is. A hold the ship was in when the drone went in is the
## ship's: it starts blocked.
var _sonar_blocked := true
## Seconds left on the knock's flash, and its own RNG for the jolt (never RNG.rng).
var _knock_t := 0.0
var _fx_rng := RandomNumberGenerator.new()
const KNOCK_FLASH := 0.25
const KNOCK_JOLT := 2.5
var _lamp: Node2D = null

func _ready() -> void:
	add_to_group("drone")
	_fx_rng.randomize()
	collision_layer = INTERIOR_LAYER
	collision_mask = INTERIOR_LAYER
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	z_as_relative = false
	z_index = 3
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	add_child(shape)
	sonar = SonarPulse.new()
	sonar.name = "SonarPulse"
	add_child(sonar)
	camera = Camera2D.new()
	camera.name = "Camera2D"
	camera.zoom = Vector2.ONE * CAMERA_ZOOM
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.ignore_rotation = true
	add_child(camera)
	# The lamp's pool sits under the rings (SonarPulse.RINGS_Z) and the drone over them
	_lamp = Node2D.new()
	_lamp.name = "Lamp"
	_lamp.z_as_relative = false
	_lamp.z_index = 1
	_lamp.draw.connect(_draw_lamp)
	add_child(_lamp)

## Look through the drone.
func take_camera() -> void:
	if camera:
		camera.make_current()

# --- Flight --------------------------------------------------------------------

## One step of the drone's velocity: thrust along `facing` (radians), reverse braking toward
## a stop, strafe (-1 port, 1 starboard) at STRAFE_POWER, then the drag and the top speed.
static func step_velocity(v: Vector2, facing: float, thrust: bool, reverse: bool, strafe: float, dt: float) -> Vector2:
	var nose := Vector2.from_angle(facing)
	if thrust:
		v += nose * THRUST * dt
	if strafe != 0.0:
		v += Vector2(0.0, signf(strafe)).rotated(facing) * THRUST * STRAFE_POWER * dt
	if reverse:
		v = v.move_toward(Vector2.ZERO, THRUST * dt)
	v *= exp(-DAMPING * dt)
	return v.limit_length(MAX_SPEED)

## The heading after `dt` of `turn` (-1 left, 1 right, 0 none).
static func step_turn(facing: float, turn: float, dt: float) -> float:
	return facing + clampf(turn, -1.0, 1.0) * TURN_SPEED * dt

## `v` off a wall facing `normal`: what went into it comes back at BOUNCE, what ran along
## it stays. Moving away already, it is left alone.
static func bounce(v: Vector2, normal: Vector2) -> Vector2:
	var into := v.dot(normal)
	if into >= 0.0:
		return v
	return v - normal * into * (1.0 + BOUNCE)

func _physics_process(dt: float) -> void:
	var blocked := FlyingState.ui_blocks_input(get_tree())
	_read_stick(blocked)
	rotation = step_turn(rotation, want_turn, dt)
	velocity = step_velocity(velocity, rotation, want_thrust, want_reverse, want_strafe, dt)
	_move(velocity * dt)
	_drive_sonar(blocked)
	if _knock_t > 0.0:
		_knock_t = maxf(_knock_t - dt, 0.0)
		if camera:
			camera.offset = Vector2(_fx_rng.randf_range(-1, 1), _fx_rng.randf_range(-1, 1)) \
				* KNOCK_JOLT * (_knock_t / KNOCK_FLASH)
	queue_redraw()

func _read_stick(blocked: bool) -> void:
	if blocked:
		want_thrust = false
		want_reverse = false
		want_turn = 0.0
		want_strafe = 0.0
		return
	want_thrust = _stick(&"thrust")
	want_reverse = _stick(&"reverse_thrust")
	want_turn = (1.0 if _stick(&"turn_right") else 0.0) - (1.0 if _stick(&"turn_left") else 0.0)
	want_strafe = (1.0 if _stick(&"strafe_right") else 0.0) - (1.0 if _stick(&"strafe_left") else 0.0)

static func _stick(action: StringName) -> bool:
	return Input.is_action_pressed(action) and ControlLock.allows(action)

## Moves `motion`, bouncing off whatever wall it meets (a few contacts in one step at most).
func _move(motion: Vector2) -> void:
	for i in 3:
		var hit := move_and_collide(motion)
		if hit == null:
			return
		var n := hit.get_normal()
		var into := -velocity.dot(n)
		velocity = bounce(velocity, n)
		if into > KNOCK_SPEED:
			_knock(into)
		motion = hit.get_remainder().slide(n)
		if motion.length_squared() < 0.0001:
			return

func _knock(speed: float) -> void:
	knocks += 1
	_knock_t = KNOCK_FLASH
	knocked.emit(speed)

# --- The ping ------------------------------------------------------------------

## `action` held charges a ping and let go sends it, the ship's way (Ship._drive_sonar): a
## charge waits out the recharge, and a hold that began under a menu is ignored to the end.
func _drive_sonar(blocked: bool) -> void:
	if sonar == null:
		return
	var down := Input.is_action_pressed("action")
	if not down:
		_sonar_blocked = false
	elif blocked or not ControlLock.allows(ControlLock.SWEEP):
		_sonar_blocked = true
	if down and not _sonar_blocked:
		if sonar.charging or not sonar.is_recharging():
			sonar.charging = true
	elif sonar.charging:
		if down:
			sonar.cancel()
		else:
			sonar.fire()

# --- Looks ---------------------------------------------------------------------

## The lamp's pool, warm and faint.
func _draw_lamp() -> void:
	for i in 6:
		var f := 1.0 - i / 6.0
		_lamp.draw_circle(Vector2.ZERO, LAMP_RADIUS * f, Color(Colors.MUSTARD, 0.012 + 0.006 * i))

func _draw() -> void:
	if want_thrust:
		var flame := 4.0 + _fx_rng.randf_range(0.0, 3.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-RADIUS + 1, -2.5), Vector2(-RADIUS - flame, 0), Vector2(-RADIUS + 1, 2.5)]),
			Color(Colors.MUSTARD, 0.8))
	var flash := _knock_t / KNOCK_FLASH
	draw_circle(Vector2.ZERO, RADIUS, Colors.HULL_DARK.lerp(Colors.CREAM_SOFT, flash * 0.5))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 20, Colors.CREAM.lerp(Colors.MUSTARD, flash), 1.5, true)
	# The nose, and the lamp's eye in it
	draw_colored_polygon(PackedVector2Array([Vector2(RADIUS + 3, 0), Vector2(RADIUS - 2, -3), Vector2(RADIUS - 2, 3)]), Colors.MUSTARD)
	draw_circle(Vector2(1.5, 0), 1.8, Colors.YELLOW)
