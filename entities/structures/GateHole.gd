extends Node2D
class_name GateHole

## One jagged hole in a broken Gate's ring (Gate.broken), where chunk `chunk_id` (GateChunks)
## broke out. The Gate puts one under itself per chunk, at the chunk's seated pose, so this
## node's frame is the chunk's own frame home in the ring.
##
## The fourth place CarryingState lets go into, after a Section's Mount, the Cradle and before
## SRV-7's cargo bay, on the same contract: `accepting`, `fits`, `seat`, `tracking_target`.
## Only its own chunk fits, let go of with its centre within FIT_RANGE of the hole, at any
## angle: the Gate turns it to fit. Seated, it is no longer Freight (never saved loose again),
## the fit is in the ledger at once (Progress.FITTED_STONES), and it is drawn into the ring
## over SEAT_TIME and freed. Stone 1 (the TALLOW's) home is day 3's job done
## (Progress.end_day_3). No ARTIFACT_DELIVERED: that is SRV-7's artifact locker, and the stone
## never goes in it. The Gate draws it as rock from then on, and powers up when the
## last one is home (Gate.chunk_home); stone 1 home on any other fit has the crew react
## (EventBus.stone_fitted, CrewChatter).
##
## Names no Gate: the Gate names this class, so it reaches its Gate untyped.

## Close enough to fit: the chunk's centre this far from the hole's (world px).
const FIT_RANGE := 70.0
## How long the Gate takes to draw a released chunk home.
const SEAT_TIME := 1.6
## The tracker goes quiet this close (px): the chunk rides ahead of the ship, over the hole.
const TRACK_ARRIVAL := FIT_RANGE + 80.0
const TRACK_LABEL := Names.GATE_SHOWN

## Which chunk this hole takes (GateChunks id).
var chunk_id := 0

var _tracking: NodeTrackingTarget
var _seating: Tween
var _block: ScrapBlock

func _ready() -> void:
	add_to_group("gate_holes")
	EventBus.planets_restored.connect(_let_go)

## The hole chunk `id` goes into in `tree`, or null.
static func for_chunk(tree: SceneTree, id: int) -> GateHole:
	for node in tree.get_nodes_in_group("gate_holes"):
		var h := node as GateHole
		if h and h.chunk_id == id:
			return h
	return null

## The hole `f` would be drawn into if let go of right now, or null: its own, and only there.
static func accepting(tree: SceneTree, f: Freight) -> GateHole:
	var block := f as ScrapBlock
	if block == null or not block.is_chunk():
		return null
	var h := for_chunk(tree, block.chunk)
	return h if h and h.fits(f) else null

## Whether `f` would be taken if let go of now: this hole's chunk, its centre within FIT_RANGE,
## the hole still open.
func fits(f: Freight) -> bool:
	var block := f as ScrapBlock
	if block == null or block.chunk != chunk_id or is_filled() or is_seating():
		return false
	return block.global_position.distance_to(global_position) <= FIT_RANGE

## The chunk is home, in the ledger.
func is_filled() -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.holds(Progress.FITTED_STONES, str(chunk_id))

## A chunk is being drawn in: the Gate still draws the hole until it is home.
func is_seating() -> bool:
	return _seating != null and _seating.is_valid()

## Take `f`, just let go of within `fits`: recorded at once, so a save mid-way never loses
## it, then drawn into the ring and freed.
func seat(f: Freight) -> void:
	var block := f as ScrapBlock
	if block == null or is_seating() or not fits(block):
		return
	block.handled = false
	block.lodged = false
	block.lodged_in = null
	block.remove_from_group("freight")
	block.remove_from_group("sonar_listeners")
	block.remove_from_group(ScrapBlock.TALLOW_GROUP)  # home: Dalla's lines are done with it
	block.process_mode = Node.PROCESS_MODE_DISABLED
	block.reparent(self, true)
	_block = block
	var gs := _game_state()
	if gs:
		gs.progress.mark(Progress.FITTED_STONES, str(chunk_id))
		if chunk_id == GateChunks.STONE_1:
			gs.progress.end_day_3()  # the TALLOW's stone home is day 3's job done
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()
	var from := block.position
	var turn := block.rotation
	var draw_in := func(t: float) -> void:
		if not is_instance_valid(block):
			return
		Sfx.hold_at(&"tractor", self, t)
		var e := t * t * (3.0 - 2.0 * t)
		block.position = from.lerp(Vector2.ZERO, e)
		block.rotation = lerp_angle(turn, 0.0, e)
	_seating = create_tween()
	_seating.tween_method(draw_in, 0.0, 1.0, SEAT_TIME)
	_seating.tween_callback(_home)

func _home() -> void:
	_seating = null
	if is_instance_valid(_block):
		_block.queue_free()
	_block = null
	Mount.clunk(self, Vector2.ZERO)
	var gate := get_parent()
	if gate and gate.has_method("chunk_home"):
		gate.call("chunk_home", chunk_id)

## A load or a new game puts the world back: a chunk caught half way goes (its fit is already
## in the ledger, or the new game's world has its own).
func _let_go() -> void:
	if _seating:
		_seating.kill()
		_seating = null
	if is_instance_valid(_block):
		_block.queue_free()
	_block = null

## Where a clamped chunk is headed (ScrapBlock.destination): the tracker points here.
func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(self, TRACK_LABEL, TRACK_ARRIVAL)
	return _tracking

func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
