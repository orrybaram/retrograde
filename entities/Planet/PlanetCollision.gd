extends CollisionShape2D


func _ready() -> void:
	var planet = get_parent() as Planet
	var planet_radius: float = 160.0
	var collision_ratio: float = 1.0

	if planet:
		planet_radius = planet.radius
		collision_ratio = planet.collision_radius_ratio

	var collision_radius = planet_radius * collision_ratio

	if shape is CircleShape2D:
		var new_shape = shape.duplicate()
		if new_shape is CircleShape2D:
			new_shape.radius = collision_radius
			shape = new_shape
