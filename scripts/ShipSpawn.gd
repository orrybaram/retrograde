extends Node
class_name ShipSpawn

@export var spawn_offset: Vector2 = Vector2(0, -20)

func _ready() -> void:
	add_to_group("ship_spawns")
