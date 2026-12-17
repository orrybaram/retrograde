extends Node2D
class_name Observatory

const GROUP := &"observatory"
const CENTRE := Vector2(55, 0)
const RADIUS := 48.0
const RIM_FROM := 0.45
const RIM_TO := PI - 0.2
const SHARDS: Array[float] = [4.0, 15.0, 6.0, 20.0, 9.0, 13.0, 5.0, 22.0, 8.0, 12.0, 3.0]
const FRAME_AFT := 14.0
const FRAME_FORE := 96.0
const FRAME_HALF := 26.0
const FRAME_RAIL := 4.0
const FRAME_BAYS := 4

var smashed := false
var built := false
var up := PackedStringArray()
var _halves: Node2D


static func find(tree: SceneTree) -> Observatory:
	return tree.get_first_node_in_group(GROUP) as Observatory


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(StormDamage.GROUP)
	_halves = Node2D.new()
	_halves.name = "Halves"
	_halves.position = CENTRE
	_halves.draw.connect(_draw_halves)
	add_child(_halves)
	EventBus.planets_restored.connect(refresh)
	EventBus.station_goods_bought.connect(_on_goods_bought)
	refresh()


func refresh() -> void:
	smashed = StormDamage.shows(get_tree())
	built = StationGoods.owns(_progress(), StationGoods.OBSERVATORY)
	($Glass as CanvasItem).visible = built and not smashed
	var progress := _progress()
	up = progress.list(Progress.GLOBE_PARTS_UP) if progress and not built else PackedStringArray()
	($Interior as CanvasItem).visible = built or GlobeParts.GALLERY in up
	_halves.queue_redraw()
	var station := owner
	if station:
		var hull := station.get_node_or_null("GlobeCollision") as CollisionPolygon2D
		if hull:
			hull.set_deferred("disabled", not built)
		var sonar := station.get_node_or_null("GlobeSonar") as CanvasItem
		if sonar:
			sonar.visible = built
		var lights := station.get_node_or_null("Lights") as CanvasItem
		if lights:
			lights.queue_redraw()
	queue_redraw()


func _on_goods_bought(id: String) -> void:
	if id == StationGoods.OBSERVATORY:
		refresh()


func _progress() -> Progress:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null
	return gs.progress if gs else null


func _draw() -> void:
	if not built:
		_draw_frame()
		return
	if not smashed:
		return
	for rx in [17.0, 33.0, RADIUS]:
		var frame := PackedVector2Array()
		for i in 25:
			var a := PI * 0.5 + PI * i / 24.0
			frame.append(CENTRE + Vector2(cos(a) * rx, sin(a) * RADIUS))
		draw_polyline(frame, Color(Colors.HULL_LIGHT, 0.6), 1.2)
	var n := SHARDS.size()
	for i in n:
		var a := lerpf(RIM_FROM, RIM_TO, float(i) / n)
		var b := lerpf(RIM_FROM, RIM_TO, float(i + 1) / n)
		var rim := [CENTRE + Vector2.from_angle(a) * RADIUS, CENTRE + Vector2.from_angle(b) * RADIUS]
		var tip := CENTRE + Vector2.from_angle((a + b) * 0.5) * (RADIUS - SHARDS[i])
		draw_colored_polygon(PackedVector2Array([rim[0], rim[1], tip]), Color(Colors.BLUE_DARK, 0.6))
		draw_polyline(PackedVector2Array([rim[0], tip, rim[1]]), Color(Colors.HULL_LIGHT, 0.8), 1.0)


func _draw_halves() -> void:
	for id in [GlobeParts.AFT, GlobeParts.FORE]:
		if id in up:
			GlobeParts.draw(_halves, id, false)


func _draw_frame() -> void:
	var length := FRAME_FORE - FRAME_AFT
	var inner := FRAME_HALF - FRAME_RAIL
	var bay := length / FRAME_BAYS
	for i in FRAME_BAYS:
		var x0 := FRAME_AFT + i * bay
		var x1 := x0 + bay
		draw_line(Vector2(x0, -inner), Vector2(x1, inner), Colors.HULL_MID, 1.5)
		draw_line(Vector2(x0, inner), Vector2(x1, -inner), Colors.HULL_MID, 1.5)
		if i > 0:
			draw_line(Vector2(x0, -inner), Vector2(x0, inner), Colors.HULL_MID, 2.0)
	for side in [-1.0, 1.0]:
		var top := -FRAME_HALF if side < 0 else inner
		var rail := Rect2(FRAME_AFT, top, length, FRAME_RAIL)
		draw_rect(rail, Colors.HULL_MID)
		draw_rect(rail, Colors.HULL_LIGHT, false, 1.0)
