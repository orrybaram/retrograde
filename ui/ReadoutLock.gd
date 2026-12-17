extends Control
class_name ReadoutLock

const CLOSE_TIME := 0.18
const SNAP_GROW := 0.6
const PAD := 7.0
const ARM := 7.0
const SMALL_PAD := 4.0
const SMALL_ARM := 4.0
const SMALL_SIZE := 40.0
const WIDTH := 1.5

var _locks := {}


func _ready() -> void:
	add_to_group("readout_lock")
	add_to_group("screen_effects")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func hold(thing: Node2D, on: bool) -> void:
	var id := thing.get_instance_id()
	if on == _locks.has(id):
		return
	if on:
		_locks[id] = {"thing": thing, "age": 0.0}
	else:
		_locks.erase(id)
	queue_redraw()


func is_locked(thing: Node) -> bool:
	return _locks.has(thing.get_instance_id())


func clear_now() -> void:
	_locks.clear()
	queue_redraw()


func _process(dt: float) -> void:
	if _locks.is_empty():
		return
	for id in _locks.keys():
		if not is_instance_id_valid(id):
			_locks.erase(id)
			continue
		_locks[id].age += dt
	queue_redraw()


static func closing(age: float) -> float:
	return clampf(age / CLOSE_TIME, 0.0, 1.0)


static func bracket_box(rect: Rect2, close: float) -> Rect2:
	var pad := SMALL_PAD if rect.size.length() < SMALL_SIZE else PAD
	var grow := rect.size * SNAP_GROW * (1.0 - close) * 0.5
	return rect.grow_individual(grow.x + pad, grow.y + pad, grow.x + pad, grow.y + pad)


func _draw() -> void:
	var world_to_me := get_global_transform_with_canvas().affine_inverse() * get_viewport().get_canvas_transform()
	for id in _locks:
		var lock: Dictionary = _locks[id]
		if not is_instance_valid(lock.thing):
			continue
		var r := lock.thing as Readout
		var close := closing(lock.age)
		var rect := _screen_rect(world_to_me, lock.thing.world_bounds())
		var color: Color = Colors.TITAN if r and r.undecipherable else Colors.TERM
		_draw_brackets(bracket_box(rect, close), rect.size.length() < SMALL_SIZE, Color(color, 0.45 + 0.55 * close))


static func _screen_rect(xform: Transform2D, world: Rect2) -> Rect2:
	var out := Rect2(xform * world.position, Vector2.ZERO)
	for corner in [Vector2(world.end.x, world.position.y), world.end, Vector2(world.position.x, world.end.y)]:
		out = out.expand(xform * corner)
	return out


func _draw_brackets(box: Rect2, small: bool, color: Color) -> void:
	var arm := SMALL_ARM if small else ARM
	var a := box.position
	var b := box.end
	for corner: Array in [[a, Vector2(1, 1)], [Vector2(b.x, a.y), Vector2(-1, 1)], [b, Vector2(-1, -1)], [Vector2(a.x, b.y), Vector2(1, -1)]]:
		var at: Vector2 = corner[0]
		var dir: Vector2 = corner[1]
		draw_polyline(PackedVector2Array([at + Vector2(0, dir.y * arm), at, at + Vector2(dir.x * arm, 0)]), color, WIDTH, true)
