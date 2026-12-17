extends Node
class_name Resonance

signal marks_changed
signal committed(marks: Array[int])

const SLOTS := 6
const BAR_TIME := HarvestTiming.NORMAL_DURATION
const CHAIN_WINDOW := 1.2
const REACH := 520.0

var marks: Array[int] = []
var _since := 0.0

static func slot_for(held: float) -> int:
	return clampi(int(floor(held / (BAR_TIME / SLOTS))) + 1, 1, SLOTS)

static func is_commit(held: float) -> bool:
	return held >= BAR_TIME

static func available_for(ship: Ship) -> bool:
	if ship == null or ship.state_machine == null:
		return false
	var flying: State = ship.state_machine.states.get("FlyingState")
	if flying == null or ship.state_machine.current_state != flying:
		return false
	return listener_near(ship.get_tree(), ship.global_position) != null

static func listener_near(tree: SceneTree, at: Vector2) -> Node:
	var best: Node = null
	var best_d := REACH
	for node in tree.get_nodes_in_group("procedure_listeners"):
		if not node.has_method("procedure_point") or not node.listens():
			continue
		var d: float = at.distance_to(node.procedure_point())
		if d <= best_d:
			best = node
			best_d = d
	return best

func release(held: float) -> Array[int]:
	_since = 0.0
	if is_commit(held):
		var out := marks.duplicate()
		clear()
		if not out.is_empty():
			Sfx.play(&"commit")
			committed.emit(out)
		return out
	var slot := slot_for(held)
	marks.append(slot)
	Sfx.play(&"mark", float(slot - 1) / (SLOTS - 1))
	marks_changed.emit()
	return []

func tick(delta: float, charging: bool, in_reach: bool) -> void:
	if marks.is_empty():
		return
	if not in_reach:
		clear()
		return
	if charging:
		return
	_since += delta
	if _since > CHAIN_WINDOW:
		Sfx.play(&"lapse")
		clear()

func clear() -> void:
	if marks.is_empty():
		return
	marks.clear()
	marks_changed.emit()
