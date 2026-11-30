extends Node2D
class_name InteriorHost

## Boarding a big derelict, and coming back out (one in Main, group GROUP).
##
## Flying the ship into a derelict's armed breach (BigDerelict.breach_entered) boards it:
## the ship is parked outside the breach (BoardedState, at BigDerelict.breach_park()), the
## boarding is marked (BigDerelict.mark_boarded), the world outside is frozen and hidden
## (WorldFreeze: every node of it stops processing and leaves the physics space, so no orbit,
## fuel, cell, ring piece, encounter or Void clock moves), and the derelict's
## `interior_scene` (an Interior) is loaded under this node, with its drone and the camera
## on the drone. The HUD's dashboard and the world's prompts go (nothing on them means
## anything inside); the radio and the goal line stay.
##
## The Interior is a realm of its own for the Sweep (SonarSurface.REALM_GROUP), so it can sit
## at this node's origin, the same coordinates as the frozen world, without a ring inside
## meeting anything outside or the other way round; and its walls and the drone are on
## their own physics layer (Drone.INTERIOR_LAYER) besides.
##
## Flying the drone back into the breach (Interior.left_through_breach) leaves: the
## interior is freed, the world thawed exactly as it was, and the ship handed back to
## flight at rest at breach_park(), nose out (breach_outward). Anything that brings a clone
## up (Session.run: a new game, a load, a relaunch, a tow) leaves first, the same way.
##
## Nothing here is saved: a save made aboard records the ship parked outside (Save, through
## BoardedState), and a load never starts inside.

const GROUP := &"interior_host"

signal boarded(interior: Interior)
signal left

## The interior the drone is in, or null.
var interior: Interior = null
## The derelict it is the inside of.
var derelict: BigDerelict = null
var _freeze: WorldFreeze = null
## [node, visible] for the HUD pieces put away while aboard.
var _put_away: Array = []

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

## The drone, while aboard.
func drone() -> Drone:
	return interior.drone if interior else null

func _on_breach_entered(_ship: Node2D, d: BigDerelict) -> void:
	# The physics step is still flushing: the world leaves the space once it is done
	board.call_deferred(d)

## Board `d`: park the ship, freeze the world, load the inside. Only a ship out flying
## free boards (not carrying, not gone); returns whether it did.
func board(d: BigDerelict) -> bool:
	if interior != null or d == null or not is_instance_valid(d):
		return false
	var ship := _ship()
	if ship == null or ship.state_machine == null or not ship.state_machine.current_state is FlyingState:
		return false
	if not ship.state_machine.has_state("BoardedState"):
		return false
	var scene := load(d.interior_scene) as PackedScene
	if scene == null:
		push_error("InteriorHost: no interior at %s" % d.interior_scene)
		return false
	var parked := ship.state_machine.states["BoardedState"] as BoardedState
	parked.stage(d)
	ship.state_machine.change_state("BoardedState")
	d.mark_boarded()
	derelict = d
	_freeze = WorldFreeze.new()
	_freeze.freeze(WorldFreeze.world_nodes(get_parent(), self))
	interior = scene.instantiate() as Interior
	interior.left_through_breach.connect(leave, CONNECT_DEFERRED)
	add_child(interior)
	interior.drone.take_camera()
	_put_away_hud(true)
	boarded.emit(interior)
	return true

## Out through the breach: the inside freed, the world back as it was, the ship flying at
## rest outside the breach. Nothing happens when not aboard.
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
	if ship and ship.state_machine and ship.state_machine.current_state is BoardedState:
		ship.state_machine.change_state("FlyingState")
		(ship.state_machine.current_state as FlyingState).hold_stick_until_released()
		ship.hold_ping_until_released()
		if d and is_instance_valid(d):
			BoardedState.park_ship(ship, d.breach_park())
	if ship and ship.camera:
		ship.camera.make_current()
	_put_away_hud(false)
	left.emit()

## The dashboard and the world's prompts away while aboard (the radio and the goal line stay).
func _put_away_hud(away: bool) -> void:
	if away:
		_put_away.clear()
		for group in ["indicator_manager"]:
			for node in get_tree().get_nodes_in_group(group):
				var item := node as CanvasItem
				if item:
					_put_away.append([item, item.visible])
					item.visible = false
	else:
		for entry: Array in _put_away:
			if is_instance_valid(entry[0]):
				(entry[0] as CanvasItem).visible = entry[1]
		_put_away.clear()
	get_tree().call_group("hud", "set_aboard", away)

func _ship() -> Ship:
	return get_tree().get_first_node_in_group("ship") as Ship
