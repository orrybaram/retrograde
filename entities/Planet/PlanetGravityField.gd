extends CollisionShape2D
class_name PlanetGravityField

## Sets the gravity-field Area2D collision radius from Planet.radius * gravity_radius_multiplier.
## Applies gravitational pull to any Ship inside the field each physics tick.

var planet: Planet = null
var gravity_field: Area2D = null

func _ready() -> void:
	# This CollisionShape2D is a child of GravityField (Area2D), which is a child of Planet
	planet = NodeUtils.find_parent_of_type(self, Planet)
	gravity_field = get_parent() as Area2D
	
	_update_collision_radius()
	
	
func _update_collision_radius() -> void:
	if planet and shape is CircleShape2D:
		# Duplicate the shape to avoid modifying the shared SubResource
		var new_shape = shape.duplicate()
		if new_shape is CircleShape2D:
			new_shape.radius = planet.radius * planet.gravity_radius_multiplier
			shape = new_shape

func _physics_process(_dt: float) -> void:
	if not planet or not gravity_field:
		return
	
	# Apply gravity to all ships in the gravity field
	var overlapping_bodies = gravity_field.get_overlapping_bodies()
	for body in overlapping_bodies:
		if body is Ship:
			#print("[%s] Ship detected in Area2D gravity field" % planet.planet_name)
			_apply_gravity_to_ship(body)

func _apply_gravity_to_ship(ship: Ship) -> void:
	var dist = planet.global_position.distance_to(ship.global_position)
	var max_gravity_radius = planet.radius * planet.gravity_radius_multiplier
	
	# Only apply gravity if ship is within the gravity radius
	if dist > max_gravity_radius:
		return
	if PlanetGravityField.in_a_moons_field(planet, ship.global_position):
		return


	var gravity_strength = _get_gravity_strength()
	var dir = planet.global_position.direction_to(ship.global_position)
	# Far below, the ship moves against the layer at its parallax: dividing the pull by it
	# keeps an orbit in the layer's own space what it would be at full rate (PlanetDescent)
	# Deep space is flat: a descent body pulls only as deep as the ship has sunk into it
	if planet.pull_scale <= 0.0:
		return
	var force_mag = PlanetGravityField.pull(gravity_strength, dist, planet.radius, planet.ghost) / maxf(planet.parallax, 0.01) * planet.pull_scale
	
	# Through the centre of mass: with Freight clamped that is ahead of the hull, and a pull
	# anywhere else would twist the nose (no nose drift)
	ship.apply_central_force(-dir * force_mag)

## The force a Body pulling with `strength` puts on a ship `dist` from its centre: falling off
## with the square of the distance, except inside a `ghost` Body (one the ship passes through),
## where it shrinks toward the centre the way it does inside a solid ball, so flying through the
## middle never flings the ship.
static func pull(strength: float, dist: float, body_radius: float, is_ghost: bool) -> float:
	if is_ghost and dist < body_radius and body_radius > 0.0:
		return strength * dist / (body_radius * body_radius * body_radius)
	return strength / maxf(dist * dist, 1.0)

## Inside the field of one of `body`'s children (a moon of a planet, a planet of the Sun), only
## that child pulls (patched conics): the Bodies are held still while the ship falls, so the
## parent's whole pull would otherwise drag every orbit round the child off true, and none could
## be matched (PlanetDescent). Dross sits in Crom's field; TERRA-0's reaches into the Sun's.
static func in_a_moons_field(body: Node, pos: Vector2) -> bool:
	for child in body.get_children():
		var moon := child as Planet
		if moon and pos.distance_to(moon.global_position) <= moon.field_radius():
			return true
	return false

func _get_gravity_strength() -> float:
	return planet.mass * planet.gravitational_constant
