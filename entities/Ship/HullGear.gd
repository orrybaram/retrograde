extends RefCounted
class_name HullGear

## The ship's gear (Gear) drawn on its hull the way the crew's ships carry it (CrewShip):
## the big CELL a running light on the starboard side that blinks. Polygon2Ds under the Body, as
## FittedParts draws, so a hull left as a derelict keeps them (DerelictShip copies every
## Polygon2D). The boost is every hull's own (Regulator), so it adds nothing.
## Art only: no collider, no mass.
##
## Ship.show_gear puts on exactly what is owned, every physics step and on Gear's
## announcement, so a purchase, a load, a new game or the dev panel shows at once, and
## blinks the light. Takes a Node2D, not a Ship: Ship names this class.

const ART := "Gear"

## The gear that shows on the hull.
const WORN: Array[String] = [Gear.CELL]
## The running light's square, where the crew carry theirs on the stripe, and its blink (s).
const LIGHT := Rect2(-7.0, 2.6, 2.0, 2.0)
const BLINK := 2.2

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


## Blink the cell's running light, if worn: on for the first half of each BLINK seconds.
static func blink(ship: Node, clock: float) -> void:
	var light := ship.get_node_or_null(NodePath("Body/%s/%s" % [ART, Gear.CELL])) as Node2D
	if light:
		light.visible = fmod(clock, BLINK) < BLINK * 0.5


## Whether `ship` wears gear `id` on its hull right now.
static func wears(ship: Node, id: String) -> bool:
	return ship.get_node_or_null(NodePath("Body/%s/%s" % [ART, id])) != null


static func _piece(id: String) -> Node2D:
	var part := Node2D.new()
	part.name = id
	match id:
		Gear.CELL:
			_cell(part)
		_:
			part.free()
			return null
	return part


## A running light in the cell's blue (Colors.CELL), so it reads on the cream hull.
## HullGear.blink makes it blink.
static func _cell(part: Node2D) -> void:
	_rect(part, LIGHT, Colors.CELL)


static func _rect(part: Node2D, r: Rect2, color: Color) -> void:
	_poly(part, [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], color)


static func _poly(part: Node2D, points: Array[Vector2], color: Color) -> void:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array(points)
	p.color = color
	part.add_child(p)
