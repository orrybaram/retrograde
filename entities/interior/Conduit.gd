extends Node2D
class_name Conduit

@export var door := 1
@export var points := PackedVector2Array()

const CABLE := Color(0.227, 0.212, 0.176)
const CABLE_WIDTH := 3.0
const GLOW := 0.07
const LIVE_GLOW := 0.16
const PULSE := Color(1.0, 0.886, 0.627)
const PULSE_TAIL := 14
const PULSE_GAP := 0.012
const STEP := 1.5

var in_wall := func(_p: Vector2) -> bool: return true
var port: DataPort = null
var runs: Array[PackedVector2Array] = []
var _cable: Node2D = null
var _pulse := -1.0

func attach(to_port: DataPort, lamp: Material, wall_test: Callable) -> void:
	port = to_port
	in_wall = wall_test
	if _cable == null:
		_cable = Node2D.new()
		_cable.name = "Cable"
		_cable.show_behind_parent = true
		_cable.draw.connect(_draw_cable)
		add_child(_cable)
	_cable.material = lamp
	if port and not port.unlocked.is_connected(_on_unlocked):
		port.unlocked.connect(_on_unlocked)
	_find_runs()
	_cable.queue_redraw()
	queue_redraw()

func _on_unlocked() -> void:
	_pulse = 0.0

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
	if _pulse / DataPort.OPEN_DELAY > 1.0 + PULSE_TAIL * PULSE_GAP:
		_pulse = -1.0
	queue_redraw()

func _draw_cable() -> void:
	for r in runs:
		_cable.draw_line(r[0], r[1], CABLE, CABLE_WIDTH)

func _draw() -> void:
	var live := port != null and port.is_unlocked()
	var line := Color(Colors.MUSTARD, LIVE_GLOW if live else GLOW)
	for r in runs:
		draw_line(r[0], r[1], line, 1.5)
	if _pulse < 0.0:
		return
	var f := _pulse / DataPort.OPEN_DELAY
	var total := length()
	for k in PULSE_TAIL:
		var s := (f - k * PULSE_GAP) * total
		if s < 0.0 or s > total:
			continue
		var p := point_at(s)
		if in_wall.call(p):
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(PULSE, 1.0 - float(k) / PULSE_TAIL))
