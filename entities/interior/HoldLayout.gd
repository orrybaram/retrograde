extends Node
class_name HoldLayout

## One hold of a derelict, as the hold puzzle workbench writes it (its JSON: `w`, `h`,
## `rows`, `noArea`, `doors`), placed in the interior's grid at `origin`. Put it under an
## Interior in the scene: once the interior is built, it makes the hold's cargo floor
## (Interior.add_cargo_area: every cell but `ship_only`, plus the cargo `doors`) and
## places its containers (Interior.place_containers). A container on ship-only floor is
## decoration: it never moves (HoldCrate.fixed).
##
## Looks only at the cells: the hold's walls, doors and deck are the interior's `layout`.

## The hold's top-left cell in the interior's grid.
@export var origin := Vector2i.ZERO
## The workbench's `w` and `h`.
@export var size := Vector2i(6, 8)
## The workbench's `rows`: `.` floor, `s` crate, `c` credit crate, `X` the artifact can, any
## other capital a big can (two cells).
@export var rows := PackedStringArray()
## The workbench's `noArea`: "x,y" cells (the hold's own) that are ship-only floor.
@export var ship_only := PackedStringArray()
## The workbench's cargo `doors`: "x,y" cells just outside the hold (x = -1 or w, y = -1 or
## h) that are cargo floor too, so a container passes through them.
@export var doors := PackedStringArray()

## `cells` ("x,y" strings) as cells.
static func parse_cells(cells: PackedStringArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for s in cells:
		var xy := s.split(",")
		out.append(Vector2i(int(xy[0]), int(xy[1])))
	return out

## The ship-only cells, the hold's own.
func ship_only_cells() -> Array[Vector2i]:
	return parse_cells(ship_only)

## The cargo floor this hold adds, in the interior's grid: every cell of it but the ship-only
## ones, and its cargo doors.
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

## Whether `cell` (the interior's grid) is in this hold.
func has_cell(cell: Vector2i) -> bool:
	return Rect2i(origin, size).has_point(cell)
