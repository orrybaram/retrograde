extends FlyingState
class_name BoardedState

const CONTAINER_GROUP := &"hold_crates"
const LADEN_SPEED := 140.0

var derelict: BigDerelict = null
var _staged: BigDerelict = null
var _mask_before := 0
var _release_held := 0.0
var prompt := ""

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
		_action_armed = false
		prompt = ""
		ship.let_go()
		return
	prompt = CarryingState.action_label(_release_held / CarryingState.RELEASE_HOLD, false)

func _magnet_candidates() -> Array[Node]:
	return ship.get_tree().get_nodes_in_group(CONTAINER_GROUP)

func _update_reach() -> void:
	if ship.is_carrying():
		_show_reach(null)
		return
	super._update_reach()

func allows_sonar() -> bool:
	return not (is_ship_valid() and ship.is_carrying()) and super.allows_sonar()

func _integrate(state: PhysicsDirectBodyState2D) -> void:
	super._integrate(state)
	if not ship.is_carrying():
		return
	var f := ship.freight
	state.angular_velocity = squared_spin(state.transform.get_rotation(), state.step)
	state.linear_velocity = kept_off_lip(state.get_space_state(), f, state.transform, state.linear_velocity, state.step)
	state.linear_velocity = state.linear_velocity.limit_length(LADEN_SPEED)

const SQUARE_RATE := 10.0
static func squared_spin(rotation: float, step: float) -> float:
	var off := wrapf(rotation, -PI / 4.0, PI / 4.0)
	if absf(off) < 0.001:
		return 0.0
	return -off * minf(SQUARE_RATE, 0.5 / maxf(step, 0.0001))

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

func _can_approach() -> bool:
	return false

func park() -> Transform2D:
	if derelict and is_instance_valid(derelict):
		return derelict.breach_park()
	return ship.global_transform if is_ship_valid() else Transform2D.IDENTITY

func aboard_key() -> String:
	return derelict.key if derelict and is_instance_valid(derelict) else ""

static func place_ship(body: RigidBody2D, at: Transform2D, velocity := Vector2.ZERO) -> void:
	if body.is_inside_tree():
		var rid := body.get_rid()
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, at)
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, velocity)
		PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	body.global_transform = at
	body.linear_velocity = velocity
	body.angular_velocity = 0.0
