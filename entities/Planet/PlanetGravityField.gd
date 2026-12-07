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


	var gravity_strength = _get_gravity_strength()
	var dir = planet.global_position.direction_to(ship.global_position)
	var force_mag = PlanetGravityField.pull(gravity_strength, dist, planet.radius, planet.ghost)
	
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

func _get_gravity_strength() -> float:
	return planet.mass * planet.gravitational_constant
