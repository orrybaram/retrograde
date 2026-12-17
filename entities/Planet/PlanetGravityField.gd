extends CollisionShape2D
class_name PlanetGravityField

var planet: Planet = null
var gravity_field: Area2D = null

func _ready() -> void:
	planet = NodeUtils.find_parent_of_type(self, Planet)
	gravity_field = get_parent() as Area2D

	_update_collision_radius()


func _update_collision_radius() -> void:
	if planet and shape is CircleShape2D:
		var new_shape = shape.duplicate()
		if new_shape is CircleShape2D:
			new_shape.radius = planet.radius * planet.gravity_radius_multiplier
			shape = new_shape

func _physics_process(_dt: float) -> void:
	if not planet or not gravity_field:
		return

	var overlapping_bodies = gravity_field.get_overlapping_bodies()
	for body in overlapping_bodies:
		if body is Ship:
			_apply_gravity_to_ship(body)

func _apply_gravity_to_ship(ship: Ship) -> void:
	var dist = planet.global_position.distance_to(ship.global_position)
	var max_gravity_radius = planet.radius * planet.gravity_radius_multiplier

	if dist > max_gravity_radius:
		return
	if PlanetGravityField.in_a_moons_field(planet, ship.global_position):
		return

	var gravity_strength = _get_gravity_strength()
	var dir = planet.global_position.direction_to(ship.global_position)
	# Pull is divided by the parallax, or orbits drift off true.
	if planet.pull_scale <= 0.0:
		return
	var force_mag = PlanetGravityField.pull(gravity_strength, dist, planet.radius, planet.ghost) / maxf(planet.parallax, 0.01) * planet.pull_scale

	# Central: a force off the centre of mass twists the nose when laden.
	ship.apply_central_force(-dir * force_mag)

static func pull(strength: float, dist: float, body_radius: float, is_ghost: bool) -> float:
	if is_ghost and dist < body_radius and body_radius > 0.0:
		return strength * dist / (body_radius * body_radius * body_radius)
	return strength / maxf(dist * dist, 1.0)

static func in_a_moons_field(body: Node, pos: Vector2) -> bool:
	for child in body.get_children():
		var moon := child as Planet
		if moon and pos.distance_to(moon.global_position) <= moon.field_radius():
			return true
	return false

func _get_gravity_strength() -> float:
	return planet.mass * planet.gravitational_constant
