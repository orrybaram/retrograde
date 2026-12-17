extends ShipState
class_name DestroyedState

var _impact := Vector2.ZERO

func allows_sonar() -> bool:
	return false

func enter() -> void:
	super.enter()

	if not is_ship_valid():
		return

	if ship.thruster_particles:
		ship.thruster_particles.emitting = false
	if ship.boost_particles:
		ship.boost_particles.emitting = false
	if ship.side_thruster_particles:
		ship.side_thruster_particles.emitting = false

	_impact = ship.global_position
	_create_explosion()
	ship.linear_velocity = Vector2.ZERO
	ship.angular_velocity = 0.0

	if ship.ship_polygon:
		ship.ship_polygon.visible = false

	ship.set_process(false)
	ship.set_physics_process(false)

func physics_process(_delta: float) -> void:
	pass

func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	state.transform.origin = _impact
	state.linear_velocity = Vector2.ZERO
	state.angular_velocity = 0.0

func _create_explosion() -> void:
	var world := ship.get_parent()
	if not world:
		return
	var explosion := ShipExplosion.new()
	world.add_child(explosion)
	explosion.start(ship.ship_polygon, ship.linear_velocity, ship.camera, ship.camera_base_offset)
