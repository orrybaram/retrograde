extends Node2D
class_name ScrapCutFx

signal built

const TILT := 0.22
const MIN_AREA := 1.5
const HINGE := 0.1
const CREAKS := [0.45, 0.72, 0.93]
const PART_SPEED := {HarvestTiming.Grade.GOOD: 24.0, HarvestTiming.Grade.PERFECT: 30.0}
const CRUMB_SPEED := 38.0
const PULL_AT := 0.14
const LAND_AT := 0.3
const LAND_GAP := 0.09
const LAND_GAP_MANY := 0.065
const STRAP_WAIT := 0.14
const STRAP_GAP := 0.12
const BUILD_TIME := 1.1

var lengths: Array[float] = []
var grades: Array[int] = []

var _host: Node2D
var _dust := ScrapDust.new()
var _rng := RandomNumberGenerator.new()
var _hits := 3
var _left := 3
var _body: Array[Dictionary] = []
var _cut := {}
var _progress := 0.0
var _zone := Vector2(0.6, 0.8)
var _creaks := 0
var _to_ship := Vector2.ZERO
var _off := Vector2.ZERO
var _off_v := Vector2.ZERO
var _ang := 0.0
var _ang_v := 0.0
var _white := 0.0
var _edges: Array[Dictionary] = []
var _parts: Array[Dictionary] = []
var _build := -1.0
var _logs: Array[Dictionary] = []
var _landed := 0
var _straps := 0
var _done := false
var _squash := 0.0
var _block_scale := 1.0

func _init() -> void:
	z_index = 1
	add_child(_dust)

func take(host: Node2D, polygons: Array[Polygon2D], hits: int) -> void:
	_host = host
	_hits = hits
	_left = hits
	var to_body := Transform2D(host.global_rotation, host.global_position).affine_inverse()
	for i in polygons.size():
		var poly := polygons[i]
		var points := PackedVector2Array()
		for p in poly.polygon:
			points.append(to_body * (poly.global_transform * (p + poly.offset)))
		var tint := poly.color * poly.modulate * (poly.get_parent() as CanvasItem).modulate
		tint = Color(minf(tint.r, 1.0), minf(tint.g, 1.0), minf(tint.b, 1.0))
		_body.append({poly = points, color = tint, base = i == 0})
	_plan()
	_follow()

func hold(ship: Node2D, timing: HarvestTiming) -> void:
	if _build >= 0.0 or _cut.is_empty():
		return
	_zone = Vector2(timing.zone_start, timing.zone_end)
	_progress = timing.progress
	_follow()
	_to_ship = (ship.global_position - global_position).normalized()
	if not _cut.has("flip"):
		var a: Vector2 = global_transform * (_body_xf() * _cut.a)
		var b: Vector2 = global_transform * (_body_xf() * _cut.b)
		_cut.flip = b.distance_squared_to(ship.global_position) < a.distance_squared_to(ship.global_position)
	var through := _through()
	if _creaks < CREAKS.size() and through > CREAKS[_creaks]:
		Sfx.play_at(&"creak", global_position, 0.3 + 0.2 * _creaks)
		_creaks += 1
		_ang_v += _rng.randf_range(-0.12, 0.12)
	_dust.torch.aim(ship, global_position, global_transform * (_body_xf() * _on_seam(through)), _progress > _zone.y)

func cool(progress: float) -> void:
	_dust.torch.douse()
	_progress = progress

func hit(grade: HarvestTiming.Grade) -> void:
	if _cut.is_empty():
		return
	var late := grade == HarvestTiming.Grade.LATE or grade == HarvestTiming.Grade.OVERLOAD
	var perfect := grade == HarvestTiming.Grade.PERFECT
	var cut := _cut
	var last := _left <= 1
	_left -= 1
	_dust.torch.douse()
	_progress = 0.0
	_creaks = 0
	_white = 1.0
	var way: Vector2 = cut.normal.rotated(_body_angle())
	var middle: Vector2 = _body_xf() * ((cut.a + cut.b) * 0.5)
	var along: Vector2 = (cut.b - cut.a).normalized().rotated(_body_angle())
	if not late:
		Sfx.play_at(&"snap", global_position, _rng.randf_range(0.3, 0.7))
	_break_off(cut.part, way, grade, cut)
	if last:
		_break_off(cut.rest, -way, grade, cut)
		_body.clear()
		_cut = {}
	else:
		_body = cut.rest
		if not late:
			_edges.append({segs = cut.segs, t = 0.0})
		_off_v -= way * 26.0
		_ang_v += _rng.randf_range(-0.5, 0.5)
		_plan()
	for side: float in [-1.0, 1.0]:
		_dust.chip(middle, along * side, 9 if late else 5)
		_dust.torch.spray(middle, along * side, 12 if perfect else 6, 120.0)
	if perfect:
		_dust.gold(middle, 2)

func build_into(block: RigidBody2D, scale_by: float) -> void:
	_dust.let_go(block.get_parent(), block.linear_velocity)
	var to_block := block.global_transform.affine_inverse() * Transform2D(0.0, global_position)
	_host = null
	_block_scale = scale_by
	reparent(block, false)
	transform = Transform2D.IDENTITY
	var turn := to_block.get_rotation()
	for part in _parts:
		part.p = to_block * part.p
		part.v = part.v.rotated(turn)
		part.r += turn
	for i in lengths.size():
		_logs.append(ScrapArt.log_part(i, lengths.size(), lengths[i], grades[i], scale_by))
	_build = 0.0

func bounds() -> Rect2:
	var out := Rect2(global_position, Vector2.ZERO)
	var any := false
	var xf := global_transform * _body_xf()
	for layer in _body:
		for p: Vector2 in layer.poly:
			out = out.expand(xf * p) if any else Rect2(xf * p, Vector2.ZERO)
			any = true
	return out


func _plan() -> void:
	var outline := _outline(_body)
	var axis := _axis(outline)
	var side := -1.0 if (_hits - _left) % 2 else 1.0
	var lo := INF
	var hi := -INF
	for p in outline:
		lo = minf(lo, p.dot(axis))
		hi = maxf(hi, p.dot(axis))
	var share := 0.5 if _left <= 1 else 1.0 / (_left + 0.15)
	var at := lerpf(hi, lo, share) if side > 0.0 else lerpf(lo, hi, share)
	var centre := _centre(outline)
	var on := centre + axis * (at - centre.dot(axis))
	_cut = _split(_body, on, (axis * side).rotated(side * TILT))

func _split(layers: Array[Dictionary], on: Vector2, normal: Vector2) -> Dictionary:
	const FAR := 400.0
	var along := normal.orthogonal()
	var near_side := PackedVector2Array([on - along * FAR, on + along * FAR,
		on + along * FAR + normal * FAR, on - along * FAR + normal * FAR])
	var far_side := PackedVector2Array([on - along * FAR, on + along * FAR,
		on + along * FAR - normal * FAR, on - along * FAR - normal * FAR])
	var segs: Array[PackedVector2Array] = []
	var lo := INF
	var hi := -INF
	for layer in layers:
		if not layer.base:
			continue
		var line := PackedVector2Array([on - along * FAR, on + along * FAR])
		for seg in Geometry2D.intersect_polyline_with_polygon(line, layer.poly):
			segs.append(seg)
			for p in seg:
				lo = minf(lo, (p - on).dot(along))
				hi = maxf(hi, (p - on).dot(along))
	if segs.is_empty():
		lo = -4.0
		hi = 4.0
	return {part = _clip(layers, near_side), rest = _clip(layers, far_side), normal = normal,
		a = on + along * lo, b = on + along * hi, segs = segs}

static func _clip(layers: Array[Dictionary], half: PackedVector2Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for layer in layers:
		for poly in Geometry2D.intersect_polygons(layer.poly, half):
			# Drawing a degenerate polygon is an error.
			if absf(_area(poly)) >= MIN_AREA and not Geometry2D.triangulate_polygon(poly).is_empty():
				out.append({poly = poly, color = layer.color, base = layer.base})
	return out

func _break_off(layers: Array[Dictionary], way: Vector2, grade: HarvestTiming.Grade, cut: Dictionary) -> void:
	var late := grade == HarvestTiming.Grade.LATE or grade == HarvestTiming.Grade.OVERLOAD
	var id := lengths.size()
	var outline := _outline(layers)
	var axis := _axis(outline)
	lengths.append(_length(outline, axis))
	grades.append(grade)
	if outline.is_empty():
		return
	var pieces: Array = [layers]
	if late:
		pieces = []
		var rest := layers
		for i in 2:
			var centre := _centre(_outline(rest))
			var reach := _length(_outline(rest), axis)
			var two := _split(rest, centre + axis * reach * (0.5 - 1.0 / (3 - i)), -axis.rotated(_rng.randf_range(-0.4, 0.4)))
			if not two.part.is_empty():
				pieces.append(two.part)
			if two.rest.is_empty():
				rest = [] as Array[Dictionary]
				break
			rest = two.rest
		if not rest.is_empty():
			pieces.append(rest)
	if way.dot(_to_ship) > 0.3:
		var aside := _to_ship.orthogonal()
		way = (aside * (1.0 if aside.dot(way) >= 0.0 else -1.0) - _to_ship * 0.15).normalized()
	var xf := _body_xf()
	for piece: Array[Dictionary] in pieces:
		var centre := _centre(_outline(piece))
		var own: Array[Dictionary] = []
		for layer in piece:
			own.append({poly = Transform2D(0.0, -centre) * layer.poly, base = layer.base,
				color = layer.color.darkened(0.35) if late else layer.color})
		var segs: Array[PackedVector2Array] = []
		if not late:
			for seg: PackedVector2Array in cut.segs:
				segs.append(Transform2D(0.0, -centre) * seg)
		var speed: float = CRUMB_SPEED * _rng.randf_range(0.6, 1.1) if late else PART_SPEED[grade]
		_parts.append({layers = own, p = xf * centre, r = _body_angle(), id = id, segs = segs, t = 0.0, white = 1.0,
			v = way.rotated(_rng.randf_range(-0.7, 0.7) if late else _rng.randf_range(-0.12, 0.12)) * speed,
			spin = _rng.randf_range(0.5, 1.1) * (1.0 if _rng.randf() < 0.5 else -1.0) * (2.5 if late else 1.0),
			scale = 1.0, axis = _axis(_outline(own)), span = lengths[id]})


func _process(delta: float) -> void:
	if _host and is_instance_valid(_host):
		_follow()
	_white = maxf(_white - delta * 14.0, 0.0)
	_off_v += (-34.0 * _off - 9.0 * _off_v) * delta
	_off += _off_v * delta
	_ang += _ang_v * delta
	_ang_v *= exp(-3.0 * delta)
	for edge in _edges:
		edge.t += delta
	for part in _parts:
		part.t += delta
		part.white = maxf(part.white - delta * 14.0, 0.0)
		part.p += part.v * delta
		part.r += part.spin * delta
		part.v *= exp(-2.1 * delta)
		part.spin *= exp(-0.7 * delta)
	_squash *= exp(-11.0 * delta)
	if _build >= 0.0:
		_step_build(delta)
	queue_redraw()

func _land_time(i: int) -> float:
	return LAND_AT + i * (LAND_GAP_MANY if _logs.size() > 4 else LAND_GAP)

func _step_build(delta: float) -> void:
	_build += delta
	if _done:
		return
	var all_in := _land_time(_logs.size() - 1)
	if _build >= PULL_AT:
		for part in _parts:
			_pull(part, _logs[part.id].at, _land_time(part.id))
		if is_instance_valid(_dust):
			_dust.draw_in(global_position, _pulled(all_in))
	while _landed < _logs.size() and _build >= _land_time(_landed):
		_land()
	while _straps < 2 and _build >= all_in + STRAP_WAIT + _straps * STRAP_GAP:
		_straps += 1
		_squash = 0.4
		Sfx.play_at(&"strap", global_position, 0.5 if _straps == 1 else 0.58)
		var x: float = ScrapArt.STRAPS[_straps - 1] * _block_scale
		for side: float in [-1.0, 1.0]:
			if is_instance_valid(_dust):
				_dust.spark(to_global(Vector2(x, 12.0 * side * _block_scale)), Vector2(0, side).rotated(global_rotation), 4, 60.0)
	if _straps == 2 and _build >= all_in + STRAP_WAIT + STRAP_GAP * 2.0:
		_done = true
		built.emit()
		queue_free()

func _pulled(when: float) -> float:
	return pow(clampf((_build - PULL_AT) / (when - PULL_AT), 0.0, 1.0), 3.0)

func _pull(piece: Dictionary, to: Vector2, when: float) -> void:
	if not piece.has("from"):
		piece.from = piece.p
		piece.from_r = piece.r
		piece.turn = wrapf(-piece.axis.angle() - piece.r, -PI * 0.5, PI * 0.5)
		piece.v = Vector2.ZERO
		piece.spin = 0.0
	var k := _pulled(when)
	piece.p = piece.from.lerp(to, k)
	piece.r = piece.from_r + piece.turn * k
	piece.scale = lerpf(1.0, minf(1.0, ScrapArt.LOG_MAX * _block_scale / maxf(piece.span, 1.0)), k)

func _land() -> void:
	var i := _landed
	_landed += 1
	_parts = _parts.filter(func(p: Dictionary) -> bool: return p.id != i)
	_squash = 0.5
	var last := _landed == _logs.size()
	Sfx.play_at(&"strap", global_position, 0.07 + 0.055 * i)
	Sfx.play_at(&"press", global_position, 1.0 if last else 0.4 + 0.1 * i)
	if not is_instance_valid(_dust):
		return
	if last:
		_dust.spend_gold()
	var at: Vector2 = _logs[i].at
	_dust.chip(_dust.to_local(to_global(at)), Vector2(0, -1.0 if at.y < 0.0 else 1.0).rotated(global_rotation), 3)


static func heat(t: float) -> Color:
	var left := clampf(1.0 - t / ScrapArt.COOL_TIME, 0.0, 1.0)
	var tone := Colors.CREAM if t < 0.12 else (Colors.YELLOW if t < 0.6 else (Colors.ORANGE if t < 1.5 else Colors.RUST_RED))
	return Color(tone, minf(left * 1.4, 1.0))

func _draw() -> void:
	for part in _parts:
		var xf := Transform2D(part.r, Vector2.ONE * part.scale, 0.0, part.p)
		_draw_layers(part.layers, xf, part.white > 0.3)
		_draw_segs(part.segs, xf, heat(part.t), part.t)
	if not _body.is_empty():
		_draw_body()
	if _build >= 0.0 and _landed > 0 and not _done:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 + _squash * 0.22, 1.0 - _squash * 0.3))
		ScrapArt.draw_logs(self, _logs.slice(0, _landed), _straps, _block_scale, 0.0)
		draw_set_transform(Vector2.ZERO)

func _draw_body() -> void:
	var xf := _body_xf()
	var over := _progress > _zone.y
	if over or _white > 0.9:
		xf.origin += Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2) if over else 0.0)
	var white := _white > 0.35
	if _progress <= 0.0 or _cut.is_empty():
		_draw_layers(_body, xf, white)
	else:
		var through := _through()
		var open := pow(clampf((through - 0.35) / 0.65, 0.0, 1.0), 2.0) * HINGE * (1.5 if over else 1.0)
		var from := _on_seam(0.0)
		var to := _on_seam(1.0)
		var swing := signf((from - to).rotated(PI * 0.5).dot(_cut.normal))
		_draw_layers(_cut.rest, xf, white)
		_draw_layers(_cut.part, xf * Transform2D(0.0, to) * Transform2D(open * swing, Vector2.ZERO) * Transform2D(0.0, -to), white)
		var tone := Colors.RUST_RED if over else (Colors.CREAM if _progress >= _zone.x else Colors.ORANGE)
		for seg: PackedVector2Array in _cut.segs:
			var u := _along(seg[0])
			var v := _along(seg[seg.size() - 1])
			var start := minf(u, v)
			var end := minf(maxf(u, v), through)
			if end <= start:
				continue
			draw_line(xf * _on_seam(start), xf * _on_seam(end), tone, 2.6)
			if tone == Colors.ORANGE and end > through - 0.35:
				draw_line(xf * _on_seam(maxf(start, through - 0.35)), xf * _on_seam(end), Colors.YELLOW, 1.4)
	for edge in _edges:
		_draw_segs(edge.segs, xf, heat(edge.t), edge.t)

func _draw_layers(layers: Array, xf: Transform2D, white: bool) -> void:
	for layer: Dictionary in layers:
		draw_colored_polygon(xf * layer.poly, Colors.CREAM if white and layer.base else layer.color)

func _draw_segs(segs: Array, xf: Transform2D, color: Color, t: float) -> void:
	if color.a <= 0.0:
		return
	for seg: PackedVector2Array in segs:
		draw_line(xf * seg[0], xf * seg[seg.size() - 1], color, 2.6 if t < 0.6 else 1.4)


func _follow() -> void:
	global_transform = Transform2D(0.0, _host.global_position)

func _body_angle() -> float:
	return (_host.global_rotation if _host and is_instance_valid(_host) else 0.0) + _ang

func _body_xf() -> Transform2D:
	return Transform2D(_body_angle(), _off)

func _through() -> float:
	return clampf(_progress / _zone.x, 0.0, 1.0)

func _on_seam(t: float) -> Vector2:
	return _cut.a.lerp(_cut.b, 1.0 - t if _cut.get("flip", false) else t)

func _along(p: Vector2) -> float:
	var from := _on_seam(0.0)
	var way := _on_seam(1.0) - from
	return (p - from).dot(way) / maxf(way.length_squared(), 0.001)

static func _outline(layers: Array[Dictionary]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for layer in layers:
		if layer.base:
			out.append_array(layer.poly)
	return out

static func _axis(points: PackedVector2Array) -> Vector2:
	var best := 0.0
	var out := Vector2.RIGHT
	for a in points:
		for b in points:
			if a.x <= b.x and a.distance_squared_to(b) > best:
				best = a.distance_squared_to(b)
				out = (b - a).normalized()
	return out

static func _length(points: PackedVector2Array, axis: Vector2) -> float:
	var lo := INF
	var hi := -INF
	for p in points:
		lo = minf(lo, p.dot(axis))
		hi = maxf(hi, p.dot(axis))
	return maxf(hi - lo, 0.0)

static func _centre(points: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in points:
		sum += p
	return sum / maxf(points.size(), 1.0)

static func _area(points: PackedVector2Array) -> float:
	var sum := 0.0
	for i in points.size():
		sum += points[i].cross(points[(i + 1) % points.size()])
	return sum * 0.5
