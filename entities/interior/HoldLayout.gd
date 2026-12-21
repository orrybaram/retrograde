extends Node
class_name HoldLayout

@export var origin := Vector2i.ZERO
@export var size := Vector2i(6, 8)
@export var rows := PackedStringArray()
@export var loose := ""

func has_cell(cell: Vector2i) -> bool:
	return Rect2i(origin, size).has_point(cell)
