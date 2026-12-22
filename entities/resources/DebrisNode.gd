extends ScrapNode
class_name DebrisNode

@export var ship_hull := false


func _ready() -> void:
	kind = "Debris"
	super._ready()
	add_to_group("debris_nodes")

const DENSITY := 0.0045
const MASS_CAP := 11.25
const CONE_RADIUS_SHARE := 0.6

static var dev_mass_scale := 1.0

func _density() -> float:
	return DENSITY * dev_mass_scale

func _mass_range() -> Vector2:
	return Vector2(MASS_FLOOR, maxf(MASS_FLOOR, MASS_CAP * dev_mass_scale))

func refresh_mass() -> void:
	if body != null:
		_fit_body_to_scale()

func _load_shape() -> void:
	shape_index = 0
	_shape_instance = get_node_or_null("Polygon2D") as Node2D
	if get_node_or_null("CollisionShape2D"):
		return
	var reach := 20.0
	var poly := _shape_instance as Polygon2D
	if poly:
		var r := 0.0
		for p in poly.polygon:
			r = maxf(r, (p * poly.scale).length())
		reach = maxf(reach, r * CONE_RADIUS_SHARE)
	var circle := CircleShape2D.new()
	circle.radius = reach
	var cshape := CollisionShape2D.new()
	cshape.name = "CollisionShape2D"
	cshape.shape = circle
	add_child(cshape)

func _hides_until_pinged() -> bool:
	return false

func _rolls_trophy() -> bool:
	return false

func _pulses_when_trophy() -> bool:
	return false

func drops_for_hit(grade: HarvestTiming.Grade, final: bool) -> Array[String]:
	if ship_hull:
		return GemData.hull_drops(grade, final, RNG.rng)
	return GemData.junk_drops(grade, final, RNG.rng)

func echoes_as_debris() -> bool:
	return not _is_depleted

func on_swept() -> void:
	pass

func _register_with_minimap() -> void:
	_register_debris_echo()

func on_spawn() -> void:
	super.on_spawn()
	if not is_in_group("debris_nodes"):
		add_to_group("debris_nodes")

func on_despawn() -> void:
	if is_in_group("debris_nodes"):
		remove_from_group("debris_nodes")
	super.on_despawn()
