extends Node2D
class_name GateHole

const FIT_RANGE := 70.0
const SEAT_TIME := 1.6
const TRACK_ARRIVAL := FIT_RANGE + 80.0
const TRACK_LABEL := Names.GATE_SHOWN

var chunk_id := 0

var _tracking: NodeTrackingTarget
var _seating: Tween
var _block: ScrapBlock

func _ready() -> void:
	add_to_group("gate_holes")
	EventBus.planets_restored.connect(_let_go)

static func for_chunk(tree: SceneTree, id: int) -> GateHole:
	for node in tree.get_nodes_in_group("gate_holes"):
		var h := node as GateHole
		if h and h.chunk_id == id:
			return h
	return null

static func accepting(tree: SceneTree, f: Freight) -> GateHole:
	var block := f as ScrapBlock
	if block == null or not block.is_chunk():
		return null
	var h := for_chunk(tree, block.chunk)
	return h if h and h.fits(f) else null

func fits(f: Freight) -> bool:
	var block := f as ScrapBlock
	if block == null or block.chunk != chunk_id or is_filled() or is_seating():
		return false
	return block.global_position.distance_to(global_position) <= FIT_RANGE

func is_filled() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.FITTED_STONES, str(chunk_id))

func is_seating() -> bool:
	return _seating != null and _seating.is_valid()

# Record first, animate after, or a save mid-way loses the stone.
func seat(f: Freight) -> void:
	var block := f as ScrapBlock
	if block == null or is_seating() or not fits(block):
		return
	block.handled = false
	block.lodged = false
	block.lodged_in = null
	block.remove_from_group("freight")
	block.remove_from_group("sonar_listeners")
	block.remove_from_group(ScrapBlock.TALLOW_GROUP)
	block.process_mode = Node.PROCESS_MODE_DISABLED
	block.reparent(self, true)
	_block = block
	var gs := GameState.of(self)
	if gs:
		gs.progress.mark(Progress.FITTED_STONES, str(chunk_id))
		if chunk_id == GateChunks.STONE_1:
			gs.progress.finish_tallow()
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

func _let_go() -> void:
	if _seating:
		_seating.kill()
		_seating = null
	if is_instance_valid(_block):
		_block.queue_free()
	_block = null

func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(self, TRACK_LABEL, TRACK_ARRIVAL)
	return _tracking
