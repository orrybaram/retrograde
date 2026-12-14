extends TerminalDrawing
class_name ShipSchematic

## SHIP's drawing of the ship from above: the hull plain, fitted Components bright, and a
## blinking ghost of a Component about to be fitted. A place with nothing in it is never drawn.
## Components are drawn from the same outlines the hull wears (Components.fitted_outline), so
## the drawing cannot disagree with the ship.

const BLINK := 1.1
## Room round the ship, in its own units.
const ROOM := 5.0

var ship_shown: Ship = null
## The Components drawn as fitted.
var fitted := PackedStringArray()
## A Component shown as a ghost in its place, about to be fitted; "" for none.
var ghost := ""
## A fitted Component drawn dim, about to come off (stowed, or swapped out by `ghost`).
var leaving := ""
var _ghost_lit := true

func _init() -> void:
	super()
	custom_minimum_size = Vector2(0, 190)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_process(false)

func show_ship(on: Ship, ids: PackedStringArray, ghost_id := "", leaving_id := "") -> void:
	ship_shown = on
	fitted = ids
	ghost = ghost_id
	leaving = leaving_id
	set_process(ghost != "")
	redraw()

func _process(_delta: float) -> void:
	var lit := fmod(Time.get_ticks_msec() / 1000.0, BLINK) < BLINK / 2.0
	if lit != _ghost_lit:
		_ghost_lit = lit
		redraw()

func _lines(c: CanvasItem) -> void:
	grid(c)
	var hull := _hull()
	if hull.is_empty():
		return
	var shapes: Array[PackedVector2Array] = [hull]
	for id in fitted:
		shapes.append(Components.fitted_outline(id))
	if ghost != "":
		shapes.append(Components.fitted_outline(ghost))
	var bounds := Freight.bounds(hull)
	for s in shapes:
		if not s.is_empty():
			bounds = bounds.merge(Freight.bounds(s))
	bounds = bounds.grow(ROOM)
	var by := minf(size.x / bounds.size.x, size.y / bounds.size.y)
	var to_screen := Transform2D(0.0, Vector2(by, by), 0.0, size / 2.0 - bounds.get_center() * by)

	path(c, to_screen * hull, Colors.TERM, true)
	for id in fitted:
		_part(c, to_screen, id, Colors.TERM_DIM if id == leaving else Colors.TERM_HIGH)
	if ghost != "" and _ghost_lit:
		_part(c, to_screen, ghost, Colors.TERM)

func _hull() -> PackedVector2Array:
	if not is_instance_valid(ship_shown):
		return PackedVector2Array()
	var body := ship_shown.get_node_or_null("Body/Polygon2D") as Polygon2D
	return body.transform * body.polygon if body else PackedVector2Array()

func _part(c: CanvasItem, to_screen: Transform2D, id: String, color: Color) -> void:
	var outline := Components.fitted_outline(id)
	if outline.is_empty():
		return
	path(c, to_screen * outline, color, true)
	for band in Components.fitted_bands(id):
		# A band is drawn as one line down its long side's middle
		var r := band as Rect2
		var mid := r.get_center()
		var along := Vector2(r.size.x / 2.0, 0) if r.size.x >= r.size.y else Vector2(0, r.size.y / 2.0)
		path(c, to_screen * PackedVector2Array([mid - along, mid + along]), color, false, THIN)
	for fixture in Components.fitted_fixtures(id):
		path(c, to_screen * box(fixture as Rect2), color, true, THIN)
