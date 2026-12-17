extends FlyingState
class_name CarryingState

const RELEASE_HOLD := 0.8
const METER_CELLS := 6

var _release_held := 0.0
var _staged: Freight = null
var _staged_quiet := false

func stage(f: Freight, quiet: bool) -> void:
	_staged = f
	_staged_quiet = quiet

func enter() -> void:
	super.enter()
	var f := _staged
	_staged = null
	if is_ship_valid() and f and is_instance_valid(f):
		ship._clamp_freight(f, _staged_quiet)
	_release_held = 0.0
	if is_ship_valid() and not ship.is_carrying():
		push_error("CarryingState entered with no Freight: use Ship.carry")
		ship.state_machine.change_state("FlyingState")

func exit() -> void:
	_drop_hitch()
	if is_ship_valid():
		ship._release_freight()
	EventBus.action_message_changed.emit("")
	super.exit()

func release_progress() -> float:
	return clampf(_release_held / RELEASE_HOLD, 0.0, 1.0)

func allows_sonar() -> bool:
	return false

# The load may have been freed under the clamp: check before touching it.
func physics_process(delta: float) -> void:
	if is_ship_valid() and not ship.is_carrying():
		ship.state_machine.change_state("FlyingState")
		return
	super.physics_process(delta)

func _update_action() -> void:
	if _update_hitch():
		_release_held = 0.0
		return
	if _action_armed and Input.is_action_pressed("action") and ControlLock.allows(ControlLock.RELEASE):
		_release_held += get_physics_process_delta_time()
	else:
		_release_held = 0.0
	var home := home_for_load(ship)
	if _release_held >= RELEASE_HOLD:
		var pieces := ship.let_go_all()
		if home == null or pieces.is_empty():
			return
		if home is ScrapIntake:
			(home as ScrapIntake).seat_all(pieces)
		elif is_instance_valid(pieces.back()):
			home.call("seat", pieces.back())
		return
	EventBus.action_message_changed.emit(action_label(_release_held / RELEASE_HOLD, home != null))

static func home_for_load(s: Ship) -> Node2D:
	var home := home_for(s.get_tree(), s.freight)
	if home:
		return home
	for f in s.stack:
		var intake := ScrapIntake.accepting(s.get_tree(), f)
		if intake:
			return intake
	return null

var _hitching: Freight = null

func _update_hitch() -> bool:
	var holding := _action_armed and Input.is_action_pressed("action") and ControlLock.allows(ControlLock.CLAMP)
	var front := ship.to_global(ship.stack_front())
	if _hitching and (not is_instance_valid(_hitching) or not _hitching.is_loose() or not holding \
			or not ship.can_stack() or not Freight.in_reach(front, _hitching.lug_global(), Freight.MAGNET_HOLD_RANGE)):
		_drop_hitch()
		if Input.is_action_pressed("action"):
			_action_armed = false
	if _hitching == null:
		var near := hitch_in_reach()
		if near == null:
			return false
		EventBus.action_message_changed.emit(Loc.t(HITCH_LABEL))
		if not holding:
			return true
		_hitching = near
		_snag.reset()
		near.add_collision_exception_with(ship)
	EventBus.action_message_changed.emit(Loc.t(HITCH_LABEL))
	Sfx.hold(&"magnet", 1.0 - clampf(front.distance_to(_hitching.lug_global()) / Freight.MAGNET_RANGE, 0.0, 1.0))
	var pose := ship.global_transform * ship.stack_pose(_hitching)
	if snagged(_hitching, pose):
		_drop_hitch()
		return true
	if _hitching.magnet_step(pose, ship.linear_velocity):
		var f := _hitching
		_hitching = null
		ship.stack_on(f)
		_action_armed = false
	return true

const HITCH_LABEL := &"PROMPT_HITCH"

func hitch_in_reach() -> Freight:
	if not ship.can_stack() or not ControlLock.allows(ControlLock.CLAMP):
		return null
	var front := ship.to_global(ship.stack_front())
	var best: Freight = null
	var best_d := INF
	for node in ship.get_tree().get_nodes_in_group("freight"):
		var f := node as Freight
		if f == null or not f.is_loose() or not Ship.stackable(f):
			continue
		if front.distance_to(f.global_position) > Freight.MAGNET_HOLD_RANGE + 40.0:
			continue
		if f != _hitching:
			f.offer_lug(front)
		var d := front.distance_to(f.lug_global())
		if d <= Freight.MAGNET_RANGE and d < best_d:
			best = f
			best_d = d
	return best

func _drop_hitch() -> void:
	var f := _hitching
	_hitching = null
	if is_instance_valid(f):
		f.end_slip()
		f.part_from(ship)

func _update_reach() -> void:
	var f: Freight = null
	if _hitching == null and ControlLock.allows(ControlLock.CLAMP):
		f = hitch_in_reach()
	_show_reach(f)

static func home_for(tree: SceneTree, f: Freight) -> Node2D:
	var mount := Mount.accepting(tree, f)
	if mount:
		return mount
	var cradle := Cradle.accepting(tree, f)
	if cradle:
		return cradle
	var hole := GateHole.accepting(tree, f)
	if hole:
		return hole
	return ScrapIntake.accepting(tree, f)

static func action_label(progress: float, at_home: bool) -> String:
	if progress > 0.0:
		return release_label(progress)
	return Loc.t(&"PROMPT_RELEASE") if at_home else ""

static func release_label(progress: float) -> String:
	return Loc.t(&"PROMPT_RELEASING") % release_meter(progress)

static func release_meter(progress: float) -> String:
	var filled := clampi(int(progress * METER_CELLS), 0, METER_CELLS)
	return "█".repeat(filled) + "·".repeat(METER_CELLS - filled)

func _ground_contact(_state: PhysicsDirectBodyState2D, _planet: Planet, _contact_velocity: Vector2) -> bool:
	return false
