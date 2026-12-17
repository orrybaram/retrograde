extends Node
class_name HoldLayout

@export var origin := Vector2i.ZERO
@export var size := Vector2i(6, 8)
@export var rows := PackedStringArray()
@export var ship_only := PackedStringArray()
@export var doors := PackedStringArray()

static func parse_cells(cells: PackedStringArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for s in cells:
		var xy := s.split(",")
		out.append(Vector2i(int(xy[0]), int(xy[1])))
	return out

func ship_only_cells() -> Array[Vector2i]:
	return parse_cells(ship_only)

func cargo_cells() -> Array[Vector2i]:
	var no := ship_only_cells()
	var out: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			if not no.has(Vector2i(x, y)):
				out.append(origin + Vector2i(x, y))
	for d in parse_cells(doors):
		out.append(origin + d)
	return out

func has_cell(cell: Vector2i) -> bool:
	return Rect2i(origin, size).has_point(cell)
