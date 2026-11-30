extends Node2D
class_name InteriorHost

## Boarding a big derelict, and coming back out (one in Main, group GROUP).
##
## Flying the ship into a derelict's armed breach (BigDerelict.breach_entered) boards it:
## the boarding is marked (BigDerelict.mark_boarded), the world outside is frozen and hidden
## (WorldFreeze: every node of it but the ship stops processing and leaves the physics
## space, so no orbit, fuel, cell, ring piece, encounter or Void clock moves), and the
## derelict's `interior_scene` (an Interior) is loaded under this node. The ship itself goes
## in: it flies on in BoardedState (free flight, its body meeting the interior's walls),
## its Sweep rings in the interior's realm (SonarPulse.enter_realm), and it is put at the
## interior's start. The HUD's dashboard goes (SR-7's chart and the world's prompts mean
## nothing inside; the prompt panel shows the interior's); the radio and the goal line stay.
##
## The Interior is a realm of its own for the Sweep (SonarSurface.REALM_GROUP), so it can sit
## at this node's origin, the same coordinates as the frozen world, without a ring inside
## meeting anything outside or the other way round; and its walls are on their own physics
## layer (FlyingState.INTERIOR_LAYER), which only an aboard ship's body meets.
##
## Flying the ship back into the breach (Interior.left_through_breach) leaves: the
## interior is freed, the world thawed exactly as it was, and the ship handed back to
## flight at breach_park(), nose out (breach_outward). Anything that brings a clone up
## (Session.run: a new game, a load, a relaunch, a tow) leaves first, the same way.
##
## Nothing here is saved: a save made aboard records the ship parked outside (Save, through
## BoardedState), and a load never starts inside.

const GROUP := &"interior_host"

signal boarded(interior: Interior)
signal left

## The interior the ship is in, or null.
var interior: Interior = null
## The derelict it is the inside of.
var derelict: BigDerelict = null
var _freeze: WorldFreeze = null

func _ready() -> void:
	add_to_group(GROUP)
	_listen.call_deferred()

## Hear every big derelict's breach.
func _listen() -> void:
	for node in get_tree().get_nodes_in_group("big_derelicts"):
		var d := node as BigDerelict
		if d and not d.breach_entered.is_connected(_on_breach_entered):
			d.breach_entered.connect(_on_breach_entered.bind(d))

func is_inside() -> bool:
	return interior != null

func _on_breach_entered(_ship: Node2D, d: BigDerelict) -> void:
	# The physics step is still flushing: the world leaves the space once it is done
	board.call_deferred(d)

## Board `d`: freeze the world, load the inside, fly the ship in. Only a ship out flying
## free boards (not carrying, not gone, not already aboard); returns whether it did.
func board(d: BigDerelict) -> bool:
	if interior != null or d == null or not is_instance_valid(d):
		return false
	var ship := _ship()
	if ship == null or ship.state_machine == null:
		return false
	var current := ship.state_machine.current_state
	if not current is FlyingState or current is BoardedState:
		return false
	if not ship.state_machine.has_state("BoardedState"):
		return false
	var scene := load(d.interior_scene) as PackedScene
	if scene == null:
		push_error("InteriorHost: no interior at %s" % d.interior_scene)
		return false
	var aboard := ship.state_machine.states["BoardedState"] as BoardedState
	aboard.stage(d)
	ship.state_machine.change_state("BoardedState")
	d.mark_boarded()
	derelict = d
	_freeze = WorldFreeze.new()
	_freeze.freeze(WorldFreeze.world_nodes(get_parent(), [self, ship]))
	interior = scene.instantiate() as Interior
	interior.left_through_breach.connect(leave, CONNECT_DEFERRED)
	add_child(interior)
	interior.ship = ship
	if ship.sonar:
		ship.sonar.enter_realm(interior)
	ship.hold_ping_until_released()
	BoardedState.place_ship(ship, interior.global_transform * Transform2D(0.0, interior.spawn_position()))
	_settle_camera(ship)
	_put_away_hud(true)
	boarded.emit(interior)
	return true

## Out through the breach: the inside freed, the world back as it was, the ship flying
## outside the breach, nose out. Nothing happens when not aboard.
func leave() -> void:
	if interior == null:
		return
	var d := derelict
	var inside := interior
	interior = null
	derelict = null
	# Gone from sight and from the step now; freed at the end of the frame. Its walls are in
	# a realm of their own, so no ring outside meets them meanwhile.
	inside.visible = false
	inside.process_mode = Node.PROCESS_MODE_DISABLED
	inside.queue_free()
	if _freeze:
		_freeze.thaw()
	_freeze = null
	var ship := _ship()
	if ship:
		if ship.sonar:
			ship.sonar.enter_realm(null)
		if ship.state_machine and ship.state_machine.current_state is BoardedState:
			ship.state_machine.change_state("FlyingState")
			ship.hold_ping_until_released()
			if d and is_instance_valid(d):
				BoardedState.place_ship(ship, d.breach_park())
		_settle_camera(ship)
	_put_away_hud(false)
	left.emit()

## The ship's camera on the ship at once, not panning across from where it was.
func _settle_camera(ship: Ship) -> void:
	if ship.camera:
		ship.camera.make_current()
		ship.camera.reset_smoothing()

## The dashboard away while aboard (the radio and the goal line stay). The world's prompts
## go by themselves: aboard, the prompt panel shows only the interior's (IndicatorManager).
func _put_away_hud(away: bool) -> void:
	get_tree().call_group("hud", "set_aboard", away)

func _ship() -> Ship:
	return get_tree().get_first_node_in_group("ship") as Ship
