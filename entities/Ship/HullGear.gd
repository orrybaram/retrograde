extends RefCounted
class_name HullGear

## The ship's gear (Gear) drawn on its hull: the BOOST rig a burn can bolted to the stern,
## where the Burn's plume comes out, and the big CELL a pod on the port flank, its charge lit
## in the cell's blue. Polygon2Ds under the Body, as FittedParts draws, so a hull left as a
## derelict keeps them (DerelictShip copies every Polygon2D). Art only: no collider, no mass.
##
## Ship.show_gear puts on exactly what is owned, every physics step and on Gear's
## announcement, so a purchase, a load, a new game or the dev panel shows at once.
## Takes a Node2D, not a Ship: Ship names this class.

const ART := "Gear"

## Make `ship` wear gear `id` on its hull, or not.
static func wear(ship: Node2D, id: String, on: bool) -> void:
	if wears(ship, id) == on:
		return
	var body := ship.get_node_or_null("Body") as Node2D
	if body == null:
		return
	var art := body.get_node_or_null(ART) as Node2D
	if on:
		if art == null:
			art = Node2D.new()
			art.name = ART
			body.add_child(art)
		var piece := _piece(id)
		if piece:
			art.add_child(piece)
		return
	var piece := art.get_node(NodePath(id))
	art.remove_child(piece)
	piece.free()  # at once: a derelict made this frame must not copy it


## Whether `ship` wears gear `id` on its hull right now.
static func wears(ship: Node, id: String) -> bool:
	return ship.get_node_or_null(NodePath("Body/%s/%s" % [ART, id])) != null


static func _piece(id: String) -> Node2D:
	var part := Node2D.new()
	part.name = id
	match id:
		Gear.BOOST:
			_boost(part)
		Gear.CELL:
			_cell(part)
		_:
			part.free()
			return null
	return part


## A burn can on the stern, on the hull's centre line, its bell pointing aft: a clamp
## band over the stern, the bell flaring out of it, a scorched mustard lip at the mouth.
## The main engine's exhaust (Ship.THRUSTER_AT) and the Burn's come out through it.
static func _boost(part: Node2D) -> void:
	_rect(part, Rect2(-14, -4, 3, 8), Colors.HULL_MID)    # clamp band
	_rect(part, Rect2(-13, -3, 1, 6), Colors.HULL_LIGHT)  # its bolt line
	_poly(part, [Vector2(-14, -2), Vector2(-14, 2), Vector2(-17, 4), Vector2(-17, -4)], Colors.HULL_LIGHT)
	_poly(part, [Vector2(-15, -1), Vector2(-15, 1), Vector2(-17, 2), Vector2(-17, -2)], Colors.HULL_DARK)
	_rect(part, Rect2(-18, -4, 1, 8), Colors.MUSTARD)     # the lip


## A cell pod strapped to the port flank, astern of the midships: a khaki case standing proud
## of the hull's edge, its terminal forward, and a strip of blue charge (Colors.CELL).
static func _cell(part: Node2D) -> void:
	_rect(part, Rect2(-7, -11, 9, 5), Colors.HULL_LIGHT)  # case
	_rect(part, Rect2(-6, -10, 7, 3), Colors.HULL_MID)
	_rect(part, Rect2(-5, -9, 5, 1), Colors.CELL)         # charge
	_rect(part, Rect2(2, -10, 1, 3), Colors.CREAM_SOFT)   # terminal
	_rect(part, Rect2(-3, -11, 1, 5), Colors.CREAM_SOFT)  # strap


static func _rect(part: Node2D, r: Rect2, color: Color) -> void:
	_poly(part, [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], color)


static func _poly(part: Node2D, points: Array[Vector2], color: Color) -> void:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array(points)
	p.color = color
	part.add_child(p)
