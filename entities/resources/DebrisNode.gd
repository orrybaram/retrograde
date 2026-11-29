extends OrbitalNode
class_name DebrisNode

## Non-harvestable orbital decoration. Extends OrbitalNode but disables
## harvest detection (Area2D monitoring). Comes back on the minimap as plain debris.

func _ready() -> void:
	_uses_harvest_detection = false
	super._ready()

	add_to_group("debris_nodes")

	# No harvest detection — disable root Area2D monitoring
	monitoring = false
	monitorable = false

## Thin dead plating: big and light, 0.08 to 0.6 against the ship's 3.0 (Debris1 at full
## size is the 0.6). Heavy enough that ploughing through a slab is felt as a thud.
func _density() -> float:
	return 0.00024

func _mass_range() -> Vector2:
	return Vector2(MASS_FLOOR, 0.6)

func _register_with_minimap() -> void:
	_register_debris_echo()

func on_spawn() -> void:
	super.on_spawn()

	if not is_in_group("debris_nodes"):
		add_to_group("debris_nodes")

	# Ensure harvest detection stays off
	monitoring = false
	monitorable = false

func on_despawn() -> void:
	if is_in_group("debris_nodes"):
		remove_from_group("debris_nodes")

	super.on_despawn()
