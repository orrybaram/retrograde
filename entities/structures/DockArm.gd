extends Polygon2D
class_name DockArm

## SR-7's refuel boom and the dock at its head. It is out from day 1, so the pilot always has
## a berth to sleep in: a new game wakes adrift beside the dead station, and a ship that
## docks there is met by nobody, only its own DEPART and REST (SpacePortDialogue,
## LandedState).
##
## Its lamps run off the core's standby battery (the same battery lighting the bay's aux
## strips, CoreHousing), so they stay dark until every piece of SR-7 is home. The last piece
## going home catches them a beat after the bay's strips, while the player watches; a load
## or a new game snaps them.
##
## The node is the arm's track: a mask (`clip_children`) over the boom and the port. `Slide`
## carries both, and the boom's own collision.
##
## Whether the lamps are lit is the world's state, never saved on its own: the station whole,
## or the core already running (a dev skip, a playtest).
##
## The lamps catching is also where the player is sent next: the core is woken from the dock's
## terminal, so once they are lit the ship's tracker points at the dock (DOCK_LABEL), and
## docking there clears it (NavSystem.docked_at). The pointer is not saved, so a load into a
## whole station that has not been woken points at the dock again once the ship is placed
## (unless it comes back on that dock, or carrying Freight, whose destination it tracks).

## The lamps have caught on a live run (the last piece going home).
signal lit

## The beat after the last piece goes home before the lamps catch, s: long enough for the
## bay's aux strips to catch first, so the battery is seen to come up before it is used.
const LAMP_DELAY := 2.2
## What the tracker calls the dock it points the pilot at once the lamps catch.
const DOCK_LABEL := "DOCK"
## How close counts as there, world px: the tracker's marker goes from over the berth.
const DOCK_ARRIVAL := 60.0

@export var port: NodePath

var _catching := false
## A load put the world back: the ship is placed after it (Session), and the pointer waits
## for that (_on_ship_respawned).
var _awaiting_ship := false

func _ready() -> void:
	add_to_group("dock_arms")
	clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	# The boom overlaps the hull it leaves: it never pushes its own station (one the orbit
	# does not hold frozen would be shoved off by it)
	var boom := get_node_or_null("Slide/BoomBody") as PhysicsBody2D
	var station := get_parent() as PhysicsBody2D
	if boom and station:
		boom.add_collision_exception_with(station)
	EventBus.planets_restored.connect(_on_planets_restored)
	EventBus.ship_respawned.connect(_on_ship_respawned)
	EventBus.section_seated.connect(_on_section_seated)
	EventBus.core_started.connect(refresh)
	refresh.call_deferred()

## Whether SR-7's dock lamps belong lit in the game `gs` describes.
static func should_be_lit(gs: GameState) -> bool:
	return gs != null and (gs.station_whole() or gs.progress.flagged(Progress.CORE_STARTED))

func get_port() -> SpacePort:
	return get_node_or_null(port) as SpacePort

## Whether the dock's lamps are on.
func is_lit() -> bool:
	var p := get_port()
	return p != null and p.is_lit()

## The lamps are on their way: the last piece is home and they catch after LAMP_DELAY.
func is_catching() -> bool:
	return _catching

## Match the game's state, instantly: a load, a new game.
func refresh() -> void:
	if _catching:
		return
	var p := get_port()
	if p:
		var gs := get_tree().get_first_node_in_group("game_state") as GameState
		p.set_lit(should_be_lit(gs))

## A new game or a load has put the world back: snap the lamps, and point at the dock once
## the ship is placed.
func _on_planets_restored() -> void:
	refresh()
	_awaiting_ship = true

## The ship is in place after a load: a whole station whose core is still cold sends it to
## the dock again, as the live catch did before the save.
func _on_ship_respawned() -> void:
	if not _awaiting_ship:
		return
	_awaiting_ship = false
	if needs_pointer(get_tree().get_first_node_in_group("game_state") as GameState):
		var ship := get_tree().get_first_node_in_group("ship") as Ship
		if ship == null or not ship.is_carrying():
			point_to_dock()

## Whether the game `gs` describes sends the player to the dock: every piece home, the core
## not yet woken from the dock's terminal.
static func needs_pointer(gs: GameState) -> bool:
	return gs != null and gs.station_whole() and not gs.progress.flagged(Progress.CORE_STARTED)

## The last piece going home catches the lamps while the player watches.
func _on_section_seated(_id: String) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if not is_lit() and not _catching and should_be_lit(gs):
		catch_lamps()

## A beat for the bay's strips, then the lamps.
func catch_lamps() -> void:
	if _catching:
		return
	_catching = true
	await get_tree().create_timer(LAMP_DELAY, false).timeout
	_catching = false
	var p := get_port()
	if p:
		p.set_lit(true)
	lit.emit()
	point_to_dock()

## Track the dock, unless the ship is already on it: the station is whole, and the core
## behind the dock's terminal is the next thing to do.
func point_to_dock() -> void:
	var p := get_port()
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if p == null or (ship and ship.docked_port() == p):
		return
	NavSystem.track(dock_target())

## The dock as something to steer toward.
func dock_target() -> NodeTrackingTarget:
	return NodeTrackingTarget.new(get_port(), DOCK_LABEL, DOCK_ARRIVAL)
