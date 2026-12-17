extends Resource
class_name EncounterDef

@export var id: StringName = &""

@export var contact_label: String = "NAV_CONTACT"

@export_range(0.0, 100.0) var weight: float = 1.0

@export var budget: int = 0

@export var min_radius: float = 0.0
@export var max_radius: float = 0.0

func fits(radius: float) -> bool:
	if radius < min_radius:
		return false
	return max_radius <= 0.0 or radius <= max_radius

# Draw only from the rng passed in (the cell's seed).
func plan(_rng: RandomNumberGenerator, _origin: Vector2) -> Array[Dictionary]:
	return []

# Must not draw from any RNG.
func build(_field: Node2D, _entry: Dictionary) -> Node:
	return null

func release(node: Node) -> void:
	if node is OrbitalNode:
		ResourceNodePool.return_instance(node)
	elif is_instance_valid(node):
		node.queue_free()
