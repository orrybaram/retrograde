extends RefCounted
class_name HullGear

const ART := "Gear"

const WORN: Array[String] = [Gear.CELL]
const LIGHT := Rect2(-7.0, 2.6, 2.0, 2.0)
const BLINK := 2.2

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
	# Not queue_free: a derelict made this frame would copy it.
	piece.free()


static func blink(ship: Node, clock: float) -> void:
	var light := ship.get_node_or_null(NodePath("Body/%s/%s" % [ART, Gear.CELL])) as Node2D
	if light:
		light.visible = fmod(clock, BLINK) < BLINK * 0.5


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


static func _cell(part: Node2D) -> void:
	_rect(part, LIGHT, Colors.CELL)


static func _rect(part: Node2D, r: Rect2, color: Color) -> void:
	_poly(part, [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], color)


static func _poly(part: Node2D, points: Array[Vector2], color: Color) -> void:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array(points)
	p.color = color
	part.add_child(p)
