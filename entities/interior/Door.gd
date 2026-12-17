extends StaticBody2D
class_name Door

signal opened

const SLIDE_TIME := 0.6
const LEAF := Color(0.118, 0.110, 0.090)
const FRAME := Color(0.788, 0.745, 0.612)
const STRIPE_WIDTH := 6.0
const STRIPE_STEP := 14.0
const PAINT_GLOW := 0.22
const FRAME_GLOW := 0.35

var key := ""
var number := 0
var rect := Rect2()
var collision: CollisionPolygon2D = null
var slide := 0.0
var _open := false
var _opening := false
var _tween: Tween = null
var _paint: Node2D = null

func is_open() -> bool:
	return _open

func is_opening() -> bool:
	return _opening

func open(animate := true) -> void:
	if _opening:
		return
	_opening = true
	if not animate or not is_inside_tree():
		_set_slide(1.0)
		_clear()
		return
	Sfx.play(&"door")
	_tween = create_tween()
	_tween.tween_method(_set_slide, 0.0, 1.0, SLIDE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_clear)

func _set_slide(v: float) -> void:
	slide = v
	queue_redraw()
	if _paint:
		_paint.queue_redraw()

func _clear() -> void:
	_open = true
	if collision:
		collision.disabled = true
	opened.emit()

func _ready() -> void:
	_paint = Node2D.new()
	_paint.name = "Paint"
	_paint.draw.connect(_draw_paint)
	add_child(_paint)

func leaf() -> Rect2:
	return Rect2(rect.position, Vector2(rect.size.x, rect.size.y * (1.0 - slide)))

func _draw() -> void:
	if slide >= 1.0:
		return
	var r := leaf()
	draw_rect(r, LEAF)
	_stripes(self, r, Colors.MUSTARD, STRIPE_WIDTH)
	draw_rect(r.grow(-1.5), FRAME, false, 3.0)
	draw_line(Vector2(r.position.x, r.end.y), r.end, Colors.MUSTARD, 2.0)

func _draw_paint() -> void:
	if slide >= 1.0:
		return
	var r := leaf()
	_stripes(_paint, r, Color(Colors.MUSTARD, PAINT_GLOW), STRIPE_WIDTH)
	_paint.draw_rect(r.grow(-1.5), Color(Colors.MUSTARD, FRAME_GLOW), false, 1.5)

static func _stripes(ci: CanvasItem, r: Rect2, color: Color, width: float) -> void:
	var k := -r.size.x
	while k < r.size.y:
		var a := Vector2(r.position.x, r.position.y + k + r.size.x)
		var b := Vector2(r.end.x, r.position.y + k)
		var t0 := clampf((a.y - r.end.y) / (a.y - b.y), 0.0, 1.0)
		var t1 := clampf((a.y - r.position.y) / (a.y - b.y), 0.0, 1.0)
		if t1 > t0:
			ci.draw_line(a.lerp(b, t0), a.lerp(b, t1), color, width)
		k += STRIPE_STEP
