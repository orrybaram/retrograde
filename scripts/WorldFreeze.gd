extends RefCounted
class_name WorldFreeze

## The outside world held still and out of sight while the ship is inside a derelict
## (InteriorHost). Each node handed to freeze() is disabled (PROCESS_MODE_DISABLED: no
## process, no physics step, and its bodies and areas taken out of the physics space, so
## nothing out there moves, collides, drains or rolls) and hidden (which also takes every
## SonarSurface under it out of the rings). thaw() puts back exactly the process mode and
## visibility each one had, in reverse order, and nothing else: whatever state the nodes
## held is as it was, since none of it ran.
##
## The day is not held here: nothing in the world moves but on a day's turn
## (Calendar.end_day), and none of what turns the day (a rest in a berth, a relaunch, a tow)
## can run while the ship is inside a derelict.

## [node, process_mode, visible] per frozen node, in the order frozen.
var _held: Array = []

## Freeze `nodes` (CanvasItems or CanvasLayers; anything else only stops processing).
## Freezing again adds to what is held.
func freeze(nodes: Array) -> void:
	for item in nodes:
		if not is_instance_valid(item) or not item is Node:
			continue
		var node := item as Node
		var shown: Variant = node.get("visible")
		_held.append([node, node.process_mode, shown])
		node.process_mode = Node.PROCESS_MODE_DISABLED
		if shown != null:
			node.set("visible", false)

## Everything frozen back as it was. Nodes freed meanwhile are skipped.
func thaw() -> void:
	for i in range(_held.size() - 1, -1, -1):
		var entry: Array = _held[i]
		var node: Node = entry[0] if is_instance_valid(entry[0]) else null
		if node == null:
			continue
		if entry[2] != null:
			node.set("visible", entry[2])
		node.process_mode = entry[1]
	_held.clear()

func is_frozen() -> bool:
	return not _held.is_empty()

## How many nodes are held.
func count() -> int:
	return _held.size()

## Whether `node` is one of those held.
func holds(node: Node) -> bool:
	for entry: Array in _held:
		if entry[0] == node:
			return true
	return false

## The world's nodes under `root` to freeze for an interior: every CanvasItem child (the
## system, the dust, the encounter field, wreck gems, Freight, abandoned ships)
## and every background CanvasLayer (layer below 0: the star field), but not `except`
## (the host itself, and the ship that flies inside), plain Nodes (GameState, the spawner)
## or the UI and screen layers. `except` is one node or an Array of them.
static func world_nodes(root: Node, except: Variant = null) -> Array:
	var out: Array = []
	if root == null:
		return out
	var skip: Array = except if except is Array else [except]
	for child in root.get_children():
		if child in skip:
			continue
		if child is CanvasItem or (child is CanvasLayer and (child as CanvasLayer).layer < 0):
			out.append(child)
	return out
