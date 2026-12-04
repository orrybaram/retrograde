extends Node
class_name StormAftermath

## The storm's aftermath: the pilot comes out of the derelict after waking the robot
## (OddReturn.storm_hits) and the prologue is over. One in Main, in GROUP.
##
## When the pilot flies out (InteriorHost.left) with the storm hit (Progress.STORM_HIT) and
## the story still in its prologue (`due`), it all lands at once (run):
##
##   wreck_station -> SpaceStation.refresh_all -> the gift's debris -> set_stage(POST_STORM)
##     -> the ship log -> the tracker home -> the shower passing -> the robot on the radio
##
## - SRV-7 is the wreck a POST_STORM new game opens on (GameState.wreck_station): the three
##   Sections cut away and floating outside as Freight (Mount.ensure_section), the lower wing
##   hanging off true, the core dead, the lights and the dock's lamps out. Nothing else of the
##   prologue is undone: Stores, the tally, the gift, fitted Components and the Cradle stay
##   (the claw below deck holds what it held), and so do the ledger's sightings and reads.
##   The ship isn't carrying anything: it can only board a derelict empty.
## - The berth's gift goes off as debris before the stage moves on (the decoration hides at
##   POST_STORM): it drifts slowly out from the berth, parented to SRV-7 so it keeps pace with
##   the station across days, where the pilot sees it on the way home. A cloud of fine hull
##   flakes (WakeDrift) hangs round the berth with it. Neither is saved.
## - The ship's log says SRV-7 is critical and its Sections missing, with the HUD's cue, as a
##   POST_STORM new game's log opens (GameState.open_ship_log). The tracker is put on home.
## - The manual diagnostic (BootLog) a POST_STORM new game runs does not run here: the pilot
##   has flown, swept, clamped and towed for three days, and locking the controls mid-flight
##   would be a second opening. Seating a Section (its MOUNT row) is the one thing it taught
##   that the prologue didn't; the robot says how on the way out (MSG_EXIT).
## - A meteor shower's tail passes round the ship (MeteorShower): effect only, own RNG.
## - UNIT-7, awake since the console, reacts to the wreck and sends the pilot home
##   (MSG_EXIT). Its first_wake at SRV-7's core is marked seen, and so is first_scrap if the
##   pilot has already delivered scrap (RobotRadio.mark_storm_seen).
##
## A save made aboard after the wake loads with the ship outside the breach (Session.resume):
## the aftermath runs on that respawn (EventBus.ship_respawned) as if the pilot had just
## flown out. The ship leaving the derelict because a launch is under way (Session.run) is not
## the pilot flying out: the respawn after it decides. An old save, or any game past the
## storm, never matches `due`: no shower, no debris, no wreck.
##
## That night's empty roll call is RollCall's (run_empty). Nothing here draws from RNG.rng.

const GROUP := &"storm_aftermath"
## What UNIT-7 says coming out to the wreck.
const MSG_EXIT := preload("res://entities/Robot/radio/messages/storm_exit.tres")
## The gift's debris: how fast it drifts out from the berth (px/s) and turns (rad/s).
const DEBRIS_SPEED := 3.0
const DEBRIS_SPIN := 0.22

## How many times the aftermath has run (tests, playtests).
var runs := 0
## The shower it started last, while it lasts.
var shower: MeteorShower = null


static func find(tree: SceneTree) -> StormAftermath:
	return tree.get_first_node_in_group(GROUP) as StormAftermath


## Whether a game at `progress` is owed its aftermath: the storm hit and the story still in
## its prologue (the stage not yet POST_STORM).
static func due(progress: Progress) -> bool:
	return progress != null and progress.flagged(Progress.STORM_HIT) and progress.in_prologue()


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.ship_respawned.connect(_on_respawned)
	_listen.call_deferred()


## Hear the pilot leave the derelict.
func _listen() -> void:
	var host := get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost
	if host and not host.left.is_connected(_on_left):
		host.left.connect(_on_left)


func _on_left() -> void:
	if Session.is_launching():
		return  # a new game, a load, a relaunch or a tow clearing the way: the respawn decides
	run()


func _on_respawned() -> void:
	run()


## The storm's aftermath, if it is owed (`due`) and the pilot is out in the world. Returns
## whether it ran.
func run() -> bool:
	var gs := _gs()
	if gs == null or not due(gs.progress):
		return false
	var host := get_tree().get_first_node_in_group(InteriorHost.GROUP) as InteriorHost
	if host and host.is_inside():
		return false
	runs += 1
	RobotRadio.mark_storm_seen()
	gs.wreck_station()
	SpaceStation.refresh_all(get_tree())
	shed_gift()
	gs.progress.set_stage(Progress.Stage.POST_STORM)
	gs.open_ship_log(true)
	NavSystem.track_home()
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if is_instance_valid(shower):
		shower.queue_free()
	shower = MeteorShower.start(ship.get_parent() if ship else self)
	RobotRadio.request(MSG_EXIT)
	return true


## Everything on the berth goes off as debris, drifting slowly out from it, with fine hull
## flakes round it. Returns the pieces: none with nothing on the berth.
func shed_gift() -> Array[BerthDecoration]:
	var deco := get_tree().get_first_node_in_group(BerthDecoration.GROUP) as BerthDecoration
	var station := get_tree().get_first_node_in_group("space_stations") as Node2D
	if deco == null or station == null:
		return []
	var out := deco.global_position - station.global_position
	out = out.normalized() if out.length() > 0.0 else Vector2.UP
	# The piece moves in the station's frame (it is the station's child)
	var drift := station.global_transform.basis_xform_inv(out).normalized() * DEBRIS_SPEED
	var pieces := deco.spawn_debris(station, drift, DEBRIS_SPIN)
	if not pieces.is_empty():
		var flakes := WakeDrift.new()
		flakes.name = "StormDrift"
		flakes.add_to_group(BerthDecoration.DEBRIS_GROUP)  # a new game or a load clears it too
		station.add_child(flakes)
		flakes.global_position = pieces[0].global_position
	return pieces


func _gs() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
