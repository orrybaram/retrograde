extends StaticBody2D
class_name GrateLock

signal heard
signal answered

const OPEN_DELAY := 0.9
const PANEL := Vector2(24, 32)
const PANEL_FILL := Color(0.165, 0.153, 0.129)
const PANEL_EDGE := Color(0.541, 0.502, 0.408)
const LEVER := Color(0.702, 0.659, 0.533)
const BEAT := 1.6
const BEACON_OFFSET := Vector2(0, -30)
const BEACON_RADIUS := 110.0
const BEACON_STRENGTH := 0.95
const HEARD_STRENGTH := 0.6

var door: Door = null
var rect := Rect2()
var glow: SonarGlow = null
var lamp: Material = null
var _panel: Node2D = null
var _t := 0.0
var _heard := false
var _open_in := -1.0
var linked := false
var _answer_in := -1.0

func _ready() -> void:
	add_to_group("sonar_listeners")
	add_to_group("grate_locks")
	_panel = Node2D.new()
	_panel.name = "Panel"
	_panel.material = lamp
	_panel.show_behind_parent = true
	_panel.draw.connect(_draw_panel)
	add_child(_panel)

func is_heard() -> bool:
	return _heard

func set_heard_quietly() -> void:
	_heard = true
	_redraw()

func sonar_point() -> Vector2:
	return to_global(rect.get_center())

func is_answering() -> bool:
	return _answer_in >= 0.0

func unlock() -> void:
	if _heard:
		return
	_heard = true
	_redraw()
	heard.emit()
	if door:
		door.open()

func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	if is_answering() or (_heard and not linked):
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship and boxed_in(ship):
		return
	if glow:
		glow.trace_from(ship.global_position if ship else sonar_point())
	Sfx.play(&"grate_unlock")
	if linked:
		_answer_in = OPEN_DELAY
		return
	_heard = true
	_open_in = OPEN_DELAY
	_redraw()
	heard.emit()

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _answer_in >= 0.0:
		_answer_in -= delta
		if _answer_in <= 0.0:
			_answer_in = -1.0
			answered.emit()
	if _open_in < 0.0:
		return
	_open_in -= delta
	if _open_in <= 0.0:
		_open_in = -1.0
		if door:
			door.open()

func _redraw() -> void:
	queue_redraw()
	if _panel:
		_panel.queue_redraw()

func beacon() -> float:
	if _heard:
		return 1.0
	return 0.25 + 0.75 * exp(-fmod(_t, BEAT) / BEAT * 7.0)

func beacon_color() -> Color:
	return Colors.SIGNAL_GREEN if _heard else Colors.RUST_RED

func beacon_light() -> Vector4:
	var at := to_global(rect.get_center() + BEACON_OFFSET)
	return Vector4(at.x, at.y, BEACON_RADIUS, HEARD_STRENGTH if _heard else BEACON_STRENGTH * beacon())

func _draw_panel() -> void:
	var c := rect.get_center()
	var box := Rect2(c - PANEL * 0.5, PANEL)
	_panel.draw_rect(box, PANEL_FILL)
	_panel.draw_rect(box, PANEL_EDGE, false, 2.0)
	_panel.draw_rect(Rect2(c.x - 2, box.position.y + 10, 4, 16), Colors.SPACE)
	var lever := Rect2(c.x - 6, box.position.y + (11.0 if _heard else 21.0), 12, 5)
	_panel.draw_rect(lever, LEVER)
	_panel.draw_rect(lever, Colors.CREAM_SOFT, false, 1.0)

func _draw() -> void:
	var c := rect.get_center()
	var box := Rect2(c - PANEL * 0.5, PANEL).grow(0.5)
	draw_rect(box, Color(Colors.HULL_LIGHT, 0.3), false, 1.0)
	var b := beacon()
	var col := beacon_color()
	var lamp_at := Vector2(c.x, box.position.y + 5.0)
	draw_circle(lamp_at, 9.0, Color(col, 0.18 * b))
	draw_rect(Rect2(lamp_at - Vector2(3, 2), Vector2(6, 4)), Color(col, b))

func boxed_in(ship: Node2D) -> bool:
	var space := get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(ship.global_position, sonar_point(), collision_layer)
	var skip: Array[RID] = [get_rid()]
	if ship is CollisionObject2D:
		skip.append((ship as CollisionObject2D).get_rid())
	for _i in 32:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return false
		if hit.collider is HoldCrate:
			return true
		skip.append(hit.rid)
	return false
