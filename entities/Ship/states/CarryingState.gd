extends FlyingState
class_name CarryingState

## Flying with Freight clamped to the nose. Everything FlyingState does -
## thrust, turning (slowed by the load through Ship.turn_ratio), knocks, particles - except
## that `action` means one thing here: hold it to let go, anywhere - a deliberate hold, so
## a tap never drops the load. Let go within tolerance of its Mount, a Section is pulled
## home (Mount.seat), a Component into SRV-7's Cradle (Cradle.seat), a ScrapBlock into SRV-7's
## cargo bay for Stores (ScrapIntake.seat), a chunk of the Veld Gate into its own hole
## (GateHole.seat), and the prompt reads RELEASE there before the hold starts. A carrying ship cannot Sweep, dock, harvest or touch down.
## The ship is here exactly while it holds Freight: the only way in is Ship.carry, which
## stages the piece for enter() to clamp, and leaving lets go of whatever is still on the
## nose (the other verbs - surrender_to_void, hand_over, discard_freight - take it off first).

## Seconds `action` must be held to let go.
const RELEASE_HOLD := 0.8
const METER_CELLS := 6

var _release_held := 0.0
var _staged: Freight = null
var _staged_quiet := false

## Ship.carry: the piece the next enter() clamps, and whether without the clunk.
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
	# Only Ship.carry comes in here: without a load there is nothing to carry
	if is_ship_valid() and not ship.is_carrying():
		push_error("CarryingState entered with no Freight: use Ship.carry")
		ship.state_machine.change_state("FlyingState")

func exit() -> void:
	_drop_hitch()
	if is_ship_valid():
		ship._release_freight()
	EventBus.action_message_changed.emit("")
	super.exit()

## How far the release hold has got, 0 to 1 (the manual check's RELEASE row, BootLog).
func release_progress() -> float:
	return clampf(_release_held / RELEASE_HOLD, 0.0, 1.0)

func allows_sonar() -> bool:
	return false

## A safety net, not a way out: carry is the only way in and the verbs are the ways out,
## but a piece freed out from under the clamp (a scenario or a lab clearing it) leaves
## nothing to carry, so the ship flies on unladen without touching the freed node.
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
		# Let go within tolerance of its place: the Mount, the Cradle or the intake takes it.
		# The bay takes a whole stack, front first, one block after another
		if home is ScrapIntake:
			(home as ScrapIntake).seat_all(pieces)
		elif is_instance_valid(pieces.back()):
			home.call("seat", pieces.back())
		return
	EventBus.action_message_changed.emit(action_label(_release_held / RELEASE_HOLD, home != null))

## Where the load would be taken if let go of now (home_for): the nose's block, or failing
## that any block of its stack in the bay's reach.
static func home_for_load(s: Ship) -> Node2D:
	var home := home_for(s.get_tree(), s.freight)
	if home:
		return home
	for f in s.stack:
		var intake := ScrapIntake.accepting(s.get_tree(), f)
		if intake:
			return intake
	return null

## The block the magnet is drawing onto the front of the stack, or null.
var _hitching: Freight = null

## Hitching (Ship.stack): with the front of the load in the magnet's reach of a loose
## stackable block's Lug, the prompt reads HITCH and holding `action` draws it on, as the
## nose's magnet does; seated, it couples on. Returns true while hitching owns `action`.
func _update_hitch() -> bool:
	var holding := _action_armed and Input.is_action_pressed("action") and ControlLock.allows(ControlLock.CLAMP)
	var front := ship.to_global(ship.stack_front())
	if _hitching and (not is_instance_valid(_hitching) or not _hitching.is_loose() or not holding \
			or not ship.can_stack() or not Freight.in_reach(front, _hitching.lug_global(), Freight.MAGNET_HOLD_RANGE)):
		_drop_hitch()
		if Input.is_action_pressed("action"):
			_action_armed = false  # the hold that reached for it never turns into a release
	if _hitching == null:
		var near := hitch_in_reach()
		if near == null:
			return false
		EventBus.action_message_changed.emit(HITCH_LABEL)
		if not holding:
			return true
		_hitching = near
		_snag.reset()
		near.add_collision_exception_with(ship)
	EventBus.action_message_changed.emit(HITCH_LABEL)
	Sfx.hold(&"magnet", 1.0 - clampf(front.distance_to(_hitching.lug_global()) / Freight.MAGNET_RANGE, 0.0, 1.0))
	var pose := ship.global_transform * ship.stack_pose(_hitching)
	if snagged(_hitching, pose):
		_drop_hitch()
		return true
	if _hitching.magnet_step(pose, ship.linear_velocity):
		var f := _hitching
		_hitching = null
		ship.stack_on(f)
		_action_armed = false  # the hold that hitched is not the start of a release
	return true

const HITCH_LABEL := "HITCH"

## The loose block whose Lug is nearest the front of the load, within the magnet's reach,
## that could couple on now; null if none, or the stack is full.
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
			continue  # nowhere near: leave its Lug alone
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

## Light the block a hold would hitch now (Freight.reach_lit), as the nose's clamp does.
func _update_reach() -> void:
	var f: Freight = null
	if _hitching == null and ControlLock.allows(ControlLock.CLAMP):
		f = hitch_in_reach()
	_show_reach(f)

## Where `f` would be pulled home if let go of right now - a Section's Mount, a
## Component's Cradle, a Veld Gate chunk's own hole (GateHole), a ScrapBlock's intake in
## SRV-7's cargo bay - or null.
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

## What the prompt reads: nothing until the hold starts - except RELEASE when the load
## would seat in its Mount, the Cradle or the intake - then the word and the bar filling.
static func action_label(progress: float, at_home: bool) -> String:
	if progress > 0.0:
		return release_label(progress)
	return "RELEASE" if at_home else ""

## What the prompt reads partway through the release hold: "RELEASING ███···".
static func release_label(progress: float) -> String:
	return "RELEASING " + release_meter(progress)

## The release hold as a row of cells, filling left to right: "███···".
static func release_meter(progress: float) -> String:
	var filled := clampi(int(progress * METER_CELLS), 0, METER_CELLS)
	return "█".repeat(filled) + "·".repeat(METER_CELLS - filled)

## No touching down with a load on: ground is ground, with the ordinary knocks.
func _ground_contact(_state: PhysicsDirectBodyState2D, _planet: Planet, _contact_velocity: Vector2) -> bool:
	return false
