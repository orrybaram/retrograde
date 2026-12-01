extends Node2D
class_name ScrapIntake

## SR-7's scrap intake, at its dock (a child of the port on the DockArm's Slide). A
## ScrapBlock let go of within INTAKE_RANGE of the port, once the station is running
## (SpacePort.is_open: before its core starts nobody is there to take delivery), goes in:
## its `value` is added to GameState.stores at once, and the block is drawn onto the pad's
## face over INTAKE_TIME, shrinking as it goes, and swallowed with a clunk. (It stays in
## the world while it goes, never under the port: the DockArm masks everything on it.)
## EventBus.scrap_delivered fires as it disappears (the "+N ST" over the ship and the
## HUD's Stores count rolling up hang off that). This is the third place CarryingState
## lets go into, after a Section's Mount and the Cradle: the same contract - `accepting`,
## `fits`, `seat`, `tracking_target` - and the prompt reads RELEASE in range before the
## hold starts. Only SR-7's port takes scrap; a Gate's has no intake.

## Close enough to go in: the block's centre this far from the pad's face (intake_point),
## world px, at any angle. About the pad's width again, so a block nosed up to it is in.
const INTAKE_RANGE := 70.0
## The tracker goes quiet this close to the ship (px): a block in INTAKE_RANGE rides its
## length ahead of the ship, and the label would sit on the RELEASE prompt.
const TRACK_ARRIVAL := INTAKE_RANGE + 80.0
## How long the port takes to draw a released block in.
const INTAKE_TIME := 0.45
## What the block shrinks to as it goes in.
const INTAKE_SCALE := 0.15
## What the tracker calls the port while a block is clamped.
const TRACK_LABEL := "SCRAP INTAKE"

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

## Whether `f` is a scrap block within INTAKE_RANGE of a port that is open.
func fits(f: Freight) -> bool:
	if not f is ScrapBlock or not is_open():
		return false
	return f.global_position.distance_to(intake_point()) <= INTAKE_RANGE

## Where blocks go in, world space: the face of the pad a docked ship sits on.
func intake_point() -> Vector2:
	var port := get_parent() as SpacePort
	return port.get_dock_position() if port else global_position

## Whether anyone is there to take delivery: the port this hangs off is open.
func is_open() -> bool:
	var port := get_parent() as SpacePort
	return port == null or port.is_open()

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
		block.global_position = from.lerp(intake_point(), e)
		block.scale = size.lerp(size * INTAKE_SCALE, e)
		block.modulate = Color.WHITE.lerp(Color(Colors.PRIMARY, 0.5), e)
	var tween := create_tween()
	tween.tween_method(draw_in, 0.0, 1.0, INTAKE_TIME)
	tween.tween_callback(_swallowed.bind(block, value))

func _swallowed(block: Node2D, value: int) -> void:
	_taking.erase(block)
	Mount.clunk(self, to_local(intake_point()))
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
