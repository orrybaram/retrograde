extends Node2D
class_name ScrapCutFx

## What a piece of scrap looks like from the first touch of the torch to the finished block.
## It takes over drawing the piece (ScrapNode hides its own polygons and keeps this as
## `cut_fx`) and plays the cut:
##
## - hold(): a seam glows across the piece behind the torch. It reaches the far side just as
##   the sweet zone opens, so a cut can be timed off the scrap itself; past the zone it runs
##   red. The part about to come away hinges open and creaks.
## - hit(): that part snaps off along the seam and drifts beside the piece, its edge still hot.
##   A late cut breaks it into dark crumbs.
## - build_into(): the last cut's halves and everything cut off before fly in and land one by
##   one as the logs of the block (ScrapArt.log_part), then two straps lock. `built` fires and
##   the block shows its own, identical, art.
##
## The pieces are worn looks only: nothing here is hit, saved or worth anything. It names
## neither ScrapNode nor ScrapBlock (they name it). Its own generator, never RNG.rng, and all
## of it runs on `delta`, so a hitstop freezes it with everything else.

## The straps are on: the block can show itself.
signal built

## How far over its line a seam leans, so cuts don't look sawn by a machine (rad).
const TILT := 0.22
## Splinters of polygon smaller than this (px²) are dropped.
const MIN_AREA := 1.5
## How wide the part about to come away hangs open as the seam comes through (rad).
const HINGE := 0.1
## Along the seam, when it creaks.
const CREAKS := [0.45, 0.72, 0.93]
const PART_SPEED := {HarvestTiming.Grade.GOOD: 24.0, HarvestTiming.Grade.PERFECT: 30.0}
const CRUMB_SPEED := 38.0
## The last cut, from the break (s): when the pieces turn back, when the first lands, the gap
## between landings (and for a block of many), then each strap.
const PULL_AT := 0.14
const LAND_AT := 0.3
const LAND_GAP := 0.09
const LAND_GAP_MANY := 0.065
const STRAP_WAIT := 0.14
const STRAP_GAP := 0.12
## How long all that takes at most: what the camera waits for (HarvestingState).
const BUILD_TIME := 1.1

## Each log's length as it was cut (px), the order they came off: the block keeps them.
var lengths: Array[float] = []
var grades: Array[int] = []

var _host: Node2D
var _torch := CutTorch.new()
var _rng := RandomNumberGenerator.new()
var _hits := 3
var _left := 3
## What is still whole, as layers {poly: PackedVector2Array, color: Color, base: bool} in the
## host's turn but this node's scale. `base` is the outline, the rest is detail on it.
var _body: Array[Dictionary] = []
var _cut := {}  # the next cut (_plan)
var _progress := 0.0
var _zone := Vector2(0.6, 0.8)
var _creaks := 0
var _to_ship := Vector2.ZERO  # which way the ship cutting it is, or zero
var _off := Vector2.ZERO  # the body's recoil
var _off_v := Vector2.ZERO
var _ang := 0.0
var _ang_v := 0.0
var _white := 0.0
var _edges: Array[Dictionary] = []  # hot edges on the body: {segs, t}
## Parts cut off: {layers, p, r, v, spin, id, segs, t, white, scale}
var _parts: Array[Dictionary] = []
var _chips: Array[Dictionary] = []
var _build := -1.0  # seconds into building the block, or -1
var _logs: Array[Dictionary] = []
var _landed := 0
var _straps := 0
var _done := false
var _squash := 0.0
var _block_scale := 1.0

func _init() -> void:
	z_index = 1
	add_child(_torch)

## Take over drawing `host`: `polygons` are its visible ones, the outline first. It takes
## `hits` more cuts to break.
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

## The torch is on it: `progress` through the sweep, its sweet zone, and the ship cutting.
func hold(ship: Node2D, timing: HarvestTiming) -> void:
	if _build >= 0.0 or _cut.is_empty():
		return
	_zone = Vector2(timing.zone_start, timing.zone_end)
	_progress = timing.progress
	_follow()
	_to_ship = (ship.global_position - global_position).normalized()
	# From the end of the seam nearer the ship
	if not _cut.has("flip"):
		var a: Vector2 = global_transform * (_body_xf() * _cut.a)
		var b: Vector2 = global_transform * (_body_xf() * _cut.b)
		_cut.flip = b.distance_squared_to(ship.global_position) < a.distance_squared_to(ship.global_position)
	var through := _through()
	if _creaks < CREAKS.size() and through > CREAKS[_creaks]:
		Sfx.play_at(&"creak", global_position, 0.3 + 0.2 * _creaks)
		_creaks += 1
		_ang_v += _rng.randf_range(-0.12, 0.12)
	_torch.aim(ship, global_position, global_transform * (_body_xf() * _on_seam(through)), _progress > _zone.y)

## The torch is off and the seam is cooling: `progress` is what is left of it.
func cool(progress: float) -> void:
	_torch.douse()
	_progress = progress

## A cut landed. The last one leaves two halves for build_into() to take.
func hit(grade: HarvestTiming.Grade) -> void:
	if _cut.is_empty():
		return
	var late := grade == HarvestTiming.Grade.LATE or grade == HarvestTiming.Grade.OVERLOAD
	var perfect := grade == HarvestTiming.Grade.PERFECT
	var cut := _cut
	var last := _left <= 1
	_left -= 1
	_torch.douse()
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
		_chip(middle, along * side, 9 if late else 5)
		_torch.spray(middle, along * side, 12 if perfect else 6, 120.0)
	if perfect:
		for i in 2:
			_chips.append({p = middle, v = Vector2.from_angle(_rng.randf() * TAU) * 26.0, r = 0.0, spin = 0.0,
				size = 2.4, color = Colors.PRIMARY, t = 0.0, life = INF})

## The last cut is in: fly every piece into `block` (a Node2D lying where the scrap did) and
## build it there, `scale_by` times plain size. Emits `built` once the straps are on.
func build_into(block: Node2D, scale_by: float) -> void:
	var to_block := block.global_transform.affine_inverse() * Transform2D(0.0, global_position)
	_host = null
	_block_scale = scale_by
	reparent(block, false)
	transform = Transform2D.IDENTITY
	var turn := to_block.get_rotation()
	for list: Array[Dictionary] in [_parts, _chips]:
		for piece in list:
			piece.p = to_block * piece.p
			piece.v = piece.v.rotated(turn)
			piece.r += turn
	for i in lengths.size():
		_logs.append(ScrapArt.log_part(i, lengths.size(), lengths[i], grades[i], scale_by))
	_build = 0.0

## What the lock brackets close around: the piece still whole, in world space.
func bounds() -> Rect2:
	var out := Rect2(global_position, Vector2.ZERO)
	var any := false
	var xf := global_transform * _body_xf()
	for layer in _body:
		for p: Vector2 in layer.poly:
			out = out.expand(xf * p) if any else Rect2(xf * p, Vector2.ZERO)
			any = true
	return out


# --- Cutting it up -----------------------------------------------------------

## Work out the next cut: the part it takes off one end (the ends take turns; the last cut
## halves what is left), and the seam between.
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

## `layers` parted along the line through `on`: what is on `normal`'s side, the rest, and the
## seam (its ends, and the stretches of it, as pairs, that are metal).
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
			# A sliver can't be filled, and drawing one is an error
			if absf(_area(poly)) >= MIN_AREA and not Geometry2D.triangulate_polygon(poly).is_empty():
				out.append({poly = poly, color = layer.color, base = layer.base})
	return out

## One part comes away along `way`: whole, or in crumbs off a late cut.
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
	# Not into the ship's nose: off to the side it was leaning to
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

func _chip(at: Vector2, way: Vector2, count: int, speed := 46.0) -> void:
	var tones := [Colors.CREAM_SOFT, Colors.HULL_LIGHT, Colors.HULL_MID]
	for i in count:
		_chips.append({p = at, v = way.rotated(_rng.randf_range(-1.1, 1.1)) * speed * _rng.randf_range(0.35, 1.0),
			r = _rng.randf() * TAU, spin = _rng.randf_range(-7.0, 7.0), size = _rng.randf_range(1.2, 2.8),
			color = tones[i % tones.size()], t = 0.0, life = _rng.randf_range(1.4, 3.0)})


# --- Running -----------------------------------------------------------------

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
	for chip in _chips:
		chip.t += delta
		chip.p += chip.v * delta
		chip.r += chip.spin * delta
		chip.v *= exp(-1.9 * delta)
	_chips = _chips.filter(func(c: Dictionary) -> bool: return c.t < c.life)
	_squash *= exp(-11.0 * delta)
	if _build >= 0.0:
		_step_build(delta)
	queue_redraw()

func _land_time(i: int) -> float:
	return LAND_AT + i * (LAND_GAP_MANY if _logs.size() > 4 else LAND_GAP)

func _step_build(delta: float) -> void:
	_build += delta
	if _done:
		if _chips.is_empty():
			queue_free()
		return
	var all_in := _land_time(_logs.size() - 1)
	if _build >= PULL_AT:
		for part in _parts:
			_pull(part, _logs[part.id].at, _land_time(part.id))
		for chip in _chips:
			if chip.life == INF:
				_pull(chip, Vector2.ZERO, all_in)
	while _landed < _logs.size() and _build >= _land_time(_landed):
		_land()
	while _straps < 2 and _build >= all_in + STRAP_WAIT + _straps * STRAP_GAP:
		_straps += 1
		_squash = 0.4
		Sfx.play_at(&"strap", global_position, 0.5 if _straps == 1 else 0.58)
		var x: float = ScrapArt.STRAPS[_straps - 1] * _block_scale
		for side: float in [-1.0, 1.0]:
			_torch.aim_at_rest(global_position)
			_torch.spray(Vector2(x, 12.0 * side * _block_scale).rotated(global_rotation), Vector2(0, side).rotated(global_rotation), 4, 60.0)
	if _straps == 2 and _build >= all_in + STRAP_WAIT + STRAP_GAP * 2.0:
		_done = true
		built.emit()

## Haul `piece` to `to` (the block's space), there at `when`: slow off the mark, then a rush.
func _pull(piece: Dictionary, to: Vector2, when: float) -> void:
	if not piece.has("from"):
		piece.from = piece.p
		piece.from_r = piece.r
		# Round to lie along the block, the short way
		piece.turn = wrapf(-piece.axis.angle() - piece.r, -PI * 0.5, PI * 0.5) if piece.has("axis") else 0.0
		piece.v = Vector2.ZERO
		piece.spin = 0.0
	var k := pow(clampf((_build - PULL_AT) / (when - PULL_AT), 0.0, 1.0), 3.0)
	piece.p = piece.from.lerp(to, k)
	piece.r = piece.from_r + piece.turn * k
	if piece.has("span"):
		# Plating off a ring can be several times the block's size
		piece.scale = lerpf(1.0, minf(1.0, ScrapArt.LOG_MAX * _block_scale / maxf(piece.span, 1.0)), k)

func _land() -> void:
	var i := _landed
	_landed += 1
	_parts = _parts.filter(func(p: Dictionary) -> bool: return p.id != i)
	_squash = 0.5
	var last := _landed == _logs.size()
	Sfx.play_at(&"strap", global_position, 0.07 + 0.055 * i)
	Sfx.play_at(&"press", global_position, 1.0 if last else 0.4 + 0.1 * i)
	if last:
		_chips = _chips.filter(func(c: Dictionary) -> bool: return c.life != INF)
	var at: Vector2 = _logs[i].at
	_chip(at, Vector2(0, -1.0 if at.y < 0.0 else 1.0), 3)


# --- Drawing -----------------------------------------------------------------

## A cut face `t` seconds old: white hot, through yellow and orange, to nothing.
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
	for chip in _chips:
		var s: float = chip.size
		if chip.life == INF:
			draw_colored_polygon(PackedVector2Array([chip.p + Vector2(0, -s), chip.p + Vector2(s, 0), chip.p + Vector2(0, s), chip.p + Vector2(-s, 0)]), chip.color)
			continue
		var fade := clampf((chip.life - chip.t) / (chip.life * 0.4), 0.0, 1.0)
		draw_colored_polygon(Transform2D(chip.r, chip.p) * PackedVector2Array([Vector2(0, -s), Vector2(s, s * 0.6), Vector2(-s * 0.8, s * 0.7)]), Color(chip.color, fade))

func _draw_body() -> void:
	var xf := _body_xf()
	var over := _progress > _zone.y
	# Frozen on a hit, or held too long, it trembles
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
		# It hangs from the end the torch hasn't reached, swinging clear of the rest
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


# --- Sums --------------------------------------------------------------------

func _follow() -> void:
	global_transform = Transform2D(0.0, _host.global_position)

func _body_angle() -> float:
	return (_host.global_rotation if _host and is_instance_valid(_host) else 0.0) + _ang

func _body_xf() -> Transform2D:
	return Transform2D(_body_angle(), _off)

## How far across the seam is (0..1): all the way as the sweet zone opens.
func _through() -> float:
	return clampf(_progress / _zone.x, 0.0, 1.0)

## The point `t` (0..1) along the seam from where the torch starts.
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

## The way a shape is longest.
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
