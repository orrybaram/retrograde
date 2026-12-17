extends RefCounted
class_name WorldFreeze

var _held: Array = []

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

func count() -> int:
	return _held.size()

func holds(node: Node) -> bool:
	for entry: Array in _held:
		if entry[0] == node:
			return true
	return false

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
