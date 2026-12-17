extends RefCounted
class_name EncounterContact

var label: String = Loc.t(&"NAV_CONTACT")
var nodes: Array[Node] = []

func _init(contact_label: String = Loc.t(&"NAV_CONTACT")) -> void:
	label = contact_label

func add(node: Node) -> void:
	nodes.append(node)

func drop(node: Node) -> void:
	nodes.erase(node)

func remaining() -> int:
	var live := 0
	for node in nodes:
		if is_instance_valid(node):
			live += 1
	return live

func is_alive() -> bool:
	return remaining() > 0

func position() -> Vector2:
	var sum := Vector2.ZERO
	var live := 0
	for node in nodes:
		if is_instance_valid(node) and node is Node2D:
			sum += (node as Node2D).global_position
			live += 1
	return sum / live if live > 0 else Vector2.ZERO
