extends Node2D
class_name SonarGlow

const GLOW_TIME := 1.4
const LIT_GAIN := 1.2
const LINE_WIDTH := 2.2
const LINE_ALPHA := 0.95
const HALO_WIDTH := 7.0
const HALO_ALPHA := 0.2
const FOUND_DELAY := 0.22
const FOUND_LIFE := 1.6
const TRACE_TIME := 0.7
const TRACE_FADE := 0.9
const FILL_FADE := 0.6
const FILL_PEAK := 0.6
const FILL_ALPHA := 0.18
const RINGS_KEPT := 8
const NEVER := -1.0e9

var fill_polygons: Array[PackedVector2Array] = []
var traces := 0
var touch_color := Color.WHITE

var _surface: SonarSurface
var _t := 0.0
var _lit_at := PackedFloat32Array()
var _lit_a := PackedFloat32Array()
var _prev := PackedInt32Array()
var _rings: Array[int] = []
var _trace_at := -INF
var _trace_ring := 0
var _trace_from_d := INF
var _trace_off := PackedInt32Array()
var _trace_span := 1
var _chime_due := false
var _chime: FoundChime
var _showing := false

static func on(surface: SonarSurface) -> SonarGlow:
	var glow := SonarGlow.new()
	glow.name = "SonarGlow"
	surface.add_child(glow)
	glow._surface = surface
	surface.touched.connect(glow._on_touched)
	return glow

func _ready() -> void:
	_chime = FoundChime.new()
	_chime.name = "FoundChime"
	add_child(_chime)

func clear() -> void:
	_lit_at.fill(NEVER)
	_trace_at = -INF
	_chime_due = false
	_rings.clear()
	queue_redraw()

func is_lit() -> bool:
	for at in _lit_at:
		if _t - at < GLOW_TIME:
			return true
	return false

func is_tracing() -> bool:
	return _t - _trace_at <= FOUND_LIFE

func _process(delta: float) -> void:
	_t += delta
	if _chime_due and _t >= _trace_at:
		_chime_due = false
		_chime.chime()
	var live := is_lit() or is_tracing()
	if live or _showing:
		queue_redraw()
	_showing = live

func _on_touched(i: int, amplitude: float, origin: Vector2, ring: int) -> void:
	_fit()
	if i < 0 or i >= _lit_at.size():
		return
	_lit_at[i] = _t
	_lit_a[i] = minf(1.0, amplitude * LIT_GAIN)
	if not _surface.get_sonar_material().discoverable:
		return
	var d := origin.distance_to(_surface.global_samples()[i])
	if _rings.has(ring):
		if ring == _trace_ring and _t < _trace_at and d < _trace_from_d:
			_trace_from_d = d
			_trace_offsets(i)
		return
	_rings.append(ring)
	if _rings.size() > RINGS_KEPT:
		_rings.pop_front()
	_trace_ring = ring
	_trace_from_d = d
	_start_trace(i)

func trace_from(from: Vector2) -> void:
	_fit()
	var pts := _surface.global_samples()
	if pts.is_empty():
		return
	var best := 0
	for i in pts.size():
		if pts[i].distance_squared_to(from) < pts[best].distance_squared_to(from):
			best = i
	_start_trace(best)
	queue_redraw()

func _fit() -> void:
	var n := _surface.sample_count()
	if _lit_at.size() == n:
		return
	_lit_at.resize(n)
	_lit_at.fill(NEVER)
	_lit_a.resize(n)
	_lit_a.fill(0.0)
	_prev.resize(n)
	_prev.fill(-1)
	for k in n:
		var j := _surface.next_sample(k)
		if j >= 0:
			_prev[j] = k
	_trace_at = -INF

func _start_trace(from: int) -> void:
	traces += 1
	_trace_at = _t + FOUND_DELAY
	_chime_due = true
	_trace_offsets(from)

func _trace_offsets(from: int) -> void:
	var n := _lit_at.size()
	_trace_off.resize(n)
	_trace_off.fill(-1)
	_trace_off[from] = 0
	_trace_span = 1
	for way in 2:
		var k := from
		var steps := 0
		while true:
			k = _surface.next_sample(k) if way == 0 else _prev[k]
			steps += 1
			if k < 0 or k == from:
				break
			if _trace_off[k] < 0 or steps < _trace_off[k]:
				_trace_off[k] = steps
	for off in _trace_off:
		_trace_span = maxi(_trace_span, off)
	queue_redraw()

func _draw() -> void:
	if _surface == null or _lit_at.is_empty():
		return
	var t := _t - _trace_at
	if t >= TRACE_TIME and t <= FOUND_LIFE:
		var a := maxf(0.0, 1.0 - (t - TRACE_TIME) / FILL_FADE) * FILL_PEAK
		if a > 0.0:
			for poly in fill_polygons:
				draw_colored_polygon(poly, Color(Colors.PRIMARY, FILL_ALPHA * a))
	_surface.refresh()
	var pts := _surface.global_samples()
	if pts.size() != _lit_at.size():
		return
	draw_set_transform_matrix(get_global_transform().affine_inverse())
	for i in pts.size():
		var j := _surface.next_sample(i)
		if j < 0:
			continue
		var a := minf(_touch_alpha(i), _touch_alpha(j))
		if a > 0.01:
			_line(pts[i], pts[j], touch_color, a)
	if t >= 0.0 and t <= FOUND_LIFE:
		var head := t / TRACE_TIME * _trace_span
		for k in pts.size():
			var off := _trace_off[k]
			var j := _surface.next_sample(k)
			if off < 0 or j < 0 or off > head:
				continue
			var age := (head - off) / _trace_span * TRACE_TIME
			var a := maxf(0.0, 1.0 - age / TRACE_FADE) * (1.0 - t / FOUND_LIFE * 0.5)
			if a > 0.02:
				_line(pts[k], pts[j], Colors.PRIMARY, a)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _touch_alpha(i: int) -> float:
	return (1.0 - (_t - _lit_at[i]) / GLOW_TIME) * _lit_a[i]

func _line(from: Vector2, to: Vector2, color: Color, a: float) -> void:
	draw_line(from, to, Color(color, HALO_ALPHA * a), HALO_WIDTH, true)
	draw_line(from, to, Color(color, LINE_ALPHA * a), LINE_WIDTH, true)
