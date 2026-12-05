extends Node2D
class_name Conduit

## A cable inside a derelict's walls from a lock (GrateLock) to its door, so the player can
## see which switch works which door. Place it in the interior's scene with `points`, a path
## in the interior's space from the lock to the door; it shows only where the path runs
## through bulkhead (or the lock), so a run past a grate or the breach drops out of sight.
##
## The cable itself is lit by the interior's lamp (its Cable child; Interior attaches it); over the
## dark it carries a faint luminous line, brighter once the lock is heard. When the lock hears a
## ring a pulse runs down it to the door in GrateLock.OPEN_DELAY, as the door starts to open.

## Which door's lock it runs from (the door's digit).
@export var door := 1
@export var points := PackedVector2Array()

const CABLE := Color(0.227, 0.212, 0.176)  # #3A362D
const CABLE_WIDTH := 3.0
## Its luminous line over the dark, before and after the lock is heard (0 to 1).
const GLOW := 0.07
const HEARD_GLOW := 0.16
const PULSE := Color(1.0, 0.886, 0.627)
const PULSE_TAIL := 14
const PULSE_GAP := 0.012
## How far apart (px) the path is tested for wall.
const STEP := 1.5

## Whether a point (the interior's space) is in wall or the lock (attach).
var in_wall := func(_p: Vector2) -> bool: return true
var lock: GrateLock = null
## The visible runs: each a pair of points along the path that lie in wall.
var runs: Array[PackedVector2Array] = []
var _cable: Node2D = null
## Seconds since the lock was heard (-1: no pulse running).
var _pulse := -1.0

## The interior, once its locks are built, hands over its lamp, door `door`'s lock, and its
## wall test: then the cable is laid.
func attach(to_lock: GrateLock, lamp: Material, wall_test: Callable) -> void:
	lock = to_lock
	in_wall = wall_test
	if _cable == null:
		_cable = Node2D.new()
		_cable.name = "Cable"
		_cable.show_behind_parent = true
		_cable.draw.connect(_draw_cable)
		add_child(_cable)
	_cable.material = lamp
	if lock and not lock.heard.is_connected(_on_heard):
		lock.heard.connect(_on_heard)
	_find_runs()
	_cable.queue_redraw()
	queue_redraw()

func _on_heard() -> void:
	_pulse = 0.0

## The stretches of the path that run through wall or the lock, where the cable shows: a
## straight run each, broken at every corner and wherever the path leaves the wall.
func _find_runs() -> void:
	runs.clear()
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var steps := maxi(1, ceili(a.distance_to(b) / STEP))
		var start := Vector2.INF
		var last := Vector2.INF
		for k in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			if in_wall.call(p):
				if start == Vector2.INF:
					start = p
				last = p
			elif start != Vector2.INF:
				runs.append(PackedVector2Array([start, last]))
				start = Vector2.INF
		if start != Vector2.INF:
			runs.append(PackedVector2Array([start, last]))

## The path's length, and the point `s` px along it.
func length() -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total

func point_at(s: float) -> Vector2:
	for i in range(1, points.size()):
		var l := points[i - 1].distance_to(points[i])
		if s <= l:
			return points[i - 1].lerp(points[i], s / l)
		s -= l
	return points[points.size() - 1] if not points.is_empty() else Vector2.ZERO

func is_pulsing() -> bool:
	return _pulse >= 0.0

func _process(delta: float) -> void:
	if _pulse < 0.0:
		return
	_pulse += delta
	if _pulse / GrateLock.OPEN_DELAY > 1.0 + PULSE_TAIL * PULSE_GAP:
		_pulse = -1.0
	queue_redraw()

func _draw_cable() -> void:
	for r in runs:
		_cable.draw_line(r[0], r[1], CABLE, CABLE_WIDTH)

func _draw() -> void:
	var heard := lock != null and lock.is_heard()
	var line := Color(Colors.MUSTARD, HEARD_GLOW if heard else GLOW)
	for r in runs:
		draw_line(r[0], r[1], line, 1.5)
	if _pulse < 0.0:
		return
	var f := _pulse / GrateLock.OPEN_DELAY
	var total := length()
	for k in PULSE_TAIL:
		var s := (f - k * PULSE_GAP) * total
		if s < 0.0 or s > total:
			continue
		var p := point_at(s)
		if in_wall.call(p):
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(PULSE, 1.0 - float(k) / PULSE_TAIL))
