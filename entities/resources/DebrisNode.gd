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

## Heavy dead plating: 0.08 to 11.25 against the ship's 3.0 (Debris1 at full size is the
## 11.25). Small chips still get shoved aside; a big slab barely moves and stops the ship.
const DENSITY := 0.0045
const MASS_CAP := 11.25

## Dev-only multiplier on debris density and cap, tuned from the dev panel's GRAVITY
## section. A real session never moves it off 1.0.
static var dev_mass_scale := 1.0

func _density() -> float:
	return DENSITY * dev_mass_scale

func _mass_range() -> Vector2:
	return Vector2(MASS_FLOOR, maxf(MASS_FLOOR, MASS_CAP * dev_mass_scale))

## Refit mass after `dev_mass_scale` moves.
func refresh_mass() -> void:
	if body != null:
		_fit_body_to_scale()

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
