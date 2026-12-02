extends Node2D
class_name ScrapIntake

## SR-7's scrap intake: the cargo bay's hatch in the container strip (the drop bay the DORSAL
## ARM works, DorsalClaw), open to space above the deck. The node sits on the hatch, in the
## station's own space. A ScrapBlock whose centre is within INTAKE_RANGE of the catch point
## above the hatch (intake_point), once the station is running (its SpacePort.is_open:
## before its core starts nobody is there to take delivery), goes in - let go of there, or
## loose and pushed or drifting in (_physics_process). Its `value` is added to
## GameState.stores at once, and the block is drawn down into the hatch over INTAKE_TIME,
## shrinking as it goes, and swallowed with a clunk. EventBus.scrap_delivered fires as it
## disappears (the "+N ST" over the ship and the HUD's Stores count rolling up hang off
## that). This is the third place CarryingState lets go into, after a Section's Mount and
## the Cradle: the same contract - `accepting`, `fits`, `seat`, `tracking_target` - and the
## prompt reads RELEASE in range before the hold starts. Only SR-7 takes scrap.

## Close enough to go in: the block's centre this far from the catch point (intake_point),
## world px, at any angle. The bay's width between the turntable and the right mast.
const INTAKE_RANGE := 100.0
## The catch point, from the hatch, in the station's frame: up off the deck, so a block
## nosed down onto the bay is well inside.
const CATCH_OFFSET := Vector2(0.0, -80.0)
## The tracker goes quiet this close to the ship (px): a block in INTAKE_RANGE rides its
## length ahead of the ship, and the label would sit on the RELEASE prompt.
const TRACK_ARRIVAL := INTAKE_RANGE + 80.0
## How long the port takes to draw a released block in.
const INTAKE_TIME := 0.45
## What the block shrinks to as it goes in.
const INTAKE_SCALE := 0.15
## What the tracker calls the port while a block is clamped.
const TRACK_LABEL := "CARGO BAY"

var _tracking: NodeTrackingTarget
## Blocks on their way in.
var _taking: Array[Node2D] = []

func _ready() -> void:
	add_to_group("scrap_intakes")

## SR-7's intake in `tree`, or null.
static func find(tree: SceneTree) -> ScrapIntake:
	return tree.get_first_node_in_group("scrap_intakes") as ScrapIntake

## The intake `f` would go into if let go of right now, or null.
static func accepting(tree: SceneTree, f: Freight) -> ScrapIntake:
	if not f is ScrapBlock:
		return null
	var intake := find(tree)
	return intake if intake and intake.fits(f) else null

## Whether `f` is a scrap block within INTAKE_RANGE of the catch point, at a station that
## is running.
func fits(f: Freight) -> bool:
	if not f is ScrapBlock or not is_open():
		return false
	return f.global_position.distance_to(intake_point()) <= INTAKE_RANGE

## Where blocks are caught, world space: above the hatch (CATCH_OFFSET).
func intake_point() -> Vector2:
	return to_global(CATCH_OFFSET)

## Where a block goes down, world space: the hatch itself.
func hatch_point() -> Vector2:
	return global_position

## Whether anyone is there to take delivery: SR-7's port is open.
func is_open() -> bool:
	var port := _port()
	return port == null or port.is_open()

## The port of the station this sits on, or null.
func _port() -> SpacePort:
	var station := get_parent()
	if station == null:
		return null
	for node in get_tree().get_nodes_in_group("space_ports"):
		if node is SpacePort and station.is_ancestor_of(node):
			return node
	return null

## A loose block pushed or drifting into the bay goes in as if let go of there. One still
## on the nose waits for the release (CarryingState).
func _physics_process(_dt: float) -> void:
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.is_loose() and not block in _taking and fits(block):
			seat(block)

## Take `f`, which has just been let go of within `fits`: the Stores are the player's now
## (and in the save), and the block is drawn in and freed.
func seat(f: Freight) -> void:
	var block := f as ScrapBlock
	if block == null or block in _taking:
		return
	var value := block.value
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.stores += value
	# From here it is the station's: no saves, marks or Sweep answers, no physics
	block.handled = false
	block.remove_from_group("freight")
	block.remove_from_group("sonar_listeners")
	block.process_mode = Node.PROCESS_MODE_DISABLED
	if gs:
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()
	_taking.append(block)
	var from := block.global_position
	var size := block.scale
	# Chases the pad, which rides the station's orbit
	var draw_in := func(t: float) -> void:
		if not is_instance_valid(block):
			return
		var e := t * t * t
		block.global_position = from.lerp(hatch_point(), e)
		block.scale = size.lerp(size * INTAKE_SCALE, e)
		block.modulate = Color.WHITE.lerp(Color(Colors.PRIMARY, 0.5), e)
	var tween := create_tween()
	tween.tween_method(draw_in, 0.0, 1.0, INTAKE_TIME)
	tween.tween_callback(_swallowed.bind(block, value))

func _swallowed(block: Node2D, value: int) -> void:
	_taking.erase(block)
	Mount.clunk(self, Vector2.ZERO)
	if is_instance_valid(block):
		block.queue_free()
	EventBus.scrap_delivered.emit(value)

## Stores are already paid for a block on its way in: if the station goes before the slide
## ends, the block goes with it rather than staying frozen and half drawn in.
func _exit_tree() -> void:
	for block in _taking:
		if is_instance_valid(block):
			block.queue_free()
	_taking.clear()

## Blocks still on their way in.
func is_taking() -> bool:
	return not _taking.is_empty()

## Where a clamped ScrapBlock is headed (ScrapBlock.destination): the tracker points here.
func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(self, TRACK_LABEL, TRACK_ARRIVAL)
	return _tracking
