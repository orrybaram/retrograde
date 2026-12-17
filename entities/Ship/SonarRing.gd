extends RefCounted
class_name SonarRing

const RAYS := 360
const STEP := 4.0
const CELL := 8.0
const TOL := 6.0
const FIND := 0.3
const SEE := 0.12
const NEIGHBOUR_GAP := 30.0
const LOOK_AHEAD := 64.0
const WAVELENGTH := 45.0
const DIFFUSE_FROM := 40.0
const MAX_SUBSTEPS := 30
const SUBSTEP_RATE := 0.4
const MAX_RATE := 0.45
const BOUNCE_KEEP := 0.6
const BOUNCE_REACH := 160.0
const BOUNCE_MIN := 0.05
const BOUNCE_ALPHA := 0.5
const BOUNCE_COLOR := Colors.CREAM

var age := 0.0
var lifetime := 1.0
var radius := 280.0
var start_radius := 6.0
var alpha := 0.22
var width := 1.0
var color := Color.WHITE
var origin := Vector2.ZERO
var strength := 1.0
var marks: Array[int] = []
var sweep := true
var lines := 1
const LINE_GAP := 8.0
const LINE_FADE := 0.14

static var _DIR := PackedVector2Array()
static var _DIR_SUB: Array[PackedVector2Array] = []
static var _LEFT := PackedInt32Array()
static var _RIGHT := PackedInt32Array()

var _dir := PackedVector2Array()
var _dist := PackedFloat32Array()
var _over := PackedFloat32Array()
var _cost := PackedFloat32Array()
var _e := PackedFloat32Array()
var _amp := PackedFloat32Array()
var _alive := PackedByteArray()
var _solid := PackedInt64Array()
var _inside := PackedByteArray()
var _hist := PackedFloat32Array()
var _cells := 0
var _prev_e := 0.0
var _max_dist := 0.0
var _min_dist := 0.0
var _alive_count := 0
var _coherent := true
var _ignore := {}
var _cand: Array[SonarSurface] = []
var _cand_id := PackedInt64Array()
var _cand_c := PackedVector2Array()
var _cand_r2 := PackedFloat32Array()
var _cand_cost := PackedFloat32Array()
var _cand_solid := PackedByteArray()
var _cand_echo := PackedByteArray()
var _bucket: Array = []
var _bucket_used := PackedInt32Array()
var _all := PackedInt32Array()
var _pending: Array[Dictionary] = []
var _far: Array[Dictionary] = []
var _lit := {}
var _bounce_at := PackedVector2Array()
var _bounce_dir := PackedVector2Array()
var _bounce_amp := PackedFloat32Array()
var _bounce_went := PackedFloat32Array()
var _bounce_ray := PackedInt32Array()

func _init(at: Vector2, ring_strength: float, reach: float, life: float, start: float) -> void:
	origin = at
	strength = ring_strength
	radius = maxf(reach, start + 1.0)
	lifetime = maxf(life, 0.001)
	start_radius = start
	_cells = int(radius / CELL) + 3
	if _DIR.is_empty():
		_build_dirs()
	_dir = _DIR
	_dist.resize(RAYS)
	_over.resize(RAYS)
	_cost.resize(RAYS)
	_cost.fill(1.0)
	_e.resize(RAYS)
	_amp.resize(RAYS)
	_alive.resize(RAYS)
	_solid.resize(RAYS)
	_inside.resize(RAYS)
	_bucket.resize(RAYS)
	_amp.fill(1.0)
	_alive.fill(1)
	for i in RAYS:
		_bucket[i] = PackedInt32Array()
	_hist.resize(RAYS * _cells)
	_hist.fill(-1.0)
	_alive_count = RAYS

static func _build_dirs() -> void:
	_DIR.resize(RAYS)
	for i in RAYS:
		_DIR[i] = Vector2.from_angle(TAU * i / RAYS)
	_LEFT.resize(RAYS)
	_RIGHT.resize(RAYS)
	for i in RAYS:
		_LEFT[i] = (i + RAYS - 1) % RAYS
		_RIGHT[i] = (i + 1) % RAYS
	_DIR_SUB.clear()
	for f in [1.0 / 3.0, 0.5, 2.0 / 3.0]:
		var dirs := PackedVector2Array()
		dirs.resize(RAYS)
		for i in RAYS:
			dirs[i] = Vector2.from_angle(TAU * (i + f) / RAYS)
		_DIR_SUB.append(dirs)

func front_dist(i: int) -> float:
	return maxf(_dist[i] - _over[i], 0.0)

func front(at: float) -> float:
	var t := clampf(at / lifetime, 0.0, 1.0)
	return start_radius + (radius - start_radius) * (1.0 - (1.0 - t) * (1.0 - t))

func is_done() -> bool:
	return age >= lifetime

func ignore_own_body(surfaces: Array[SonarSurface], emitter: Node) -> void:
	for s in surfaces:
		var body := s.get_parent()
		if s.contains(origin) or (emitter and body and body.is_ancestor_of(emitter)):
			_ignore[s.get_instance_id()] = true

func listen(nodes: Array) -> void:
	for node in nodes:
		if not node.has_method("sonar_point") or not node.has_method("on_sonar_touched"):
			continue
		var d0 := origin.distance_to(node.sonar_point())
		var clarity := -1.0
		var far := false
		if node.has_method("answer_clarity"):
			clarity = node.answer_clarity(d0, radius)
			if clarity <= 0.0:
				continue
			far = d0 > radius
		elif d0 > radius:
			continue
		var entry := {"id": node.get_instance_id(), "d0": d0, "clarity": clarity,
			"far": far, "depth": -1.0}
		if far:
			_far.append(entry)
		else:
			_pending.append(entry)
	_pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d0 < b.d0)

func advance(surfaces: Array[SonarSurface]) -> void:
	var big_e := front(age)
	if big_e <= _prev_e or _alive_count == 0:
		return
	_gather(surfaces, big_e)
	if _cand.is_empty() and _coherent:
		_glide_all(big_e)
		return
	_coherent = false
	var max_d := 0.0
	var min_d := INF
	for i in RAYS:
		if _alive[i] == 1 and _e[i] < big_e:
			var bucket: PackedInt32Array = _bucket[i]
			if bucket.is_empty() and _all.is_empty():
				_glide(i, big_e)
			else:
				_march(i, big_e, bucket)
		if _alive[i] == 1:
			min_d = minf(min_d, _dist[i])
			_over[i] = clampf((_e[i] - big_e) / _cost[i], 0.0, STEP)
		else:
			_over[i] = clampf((_e[i] - radius) / _cost[i], 0.0, STEP)
		max_d = maxf(max_d, _dist[i])
	_max_dist = max_d
	_min_dist = min_d if min_d < INF else max_d
	for i in _bucket_used:
		_bucket[i] = PackedInt32Array()
	_bucket_used.clear()
	var d_e := big_e - _prev_e
	_prev_e = big_e
	_diffuse(d_e)
	_move_bounces(d_e)

func _gather(surfaces: Array[SonarSurface], big_e: float) -> void:
	_cand.clear()
	_cand_id.clear()
	_cand_c.clear()
	_cand_r2.clear()
	_cand_cost.clear()
	_cand_solid.clear()
	_cand_echo.clear()
	_all.clear()
	var dtheta := TAU / RAYS
	for s in surfaces:
		var sid := s.get_instance_id()
		if _ignore.has(sid) or not s.blocks():
			continue
		var r := s.bound_radius
		var dc := origin.distance_to(s.center)
		if dc + r < _min_dist - STEP or dc - r > big_e + STEP:
			continue
		var m := s.get_sonar_material()
		var k := _cand.size()
		_cand.append(s)
		_cand_id.append(sid)
		_cand_c.append(s.center)
		_cand_r2.append(r * r)
		_cand_cost.append(m.cost())
		_cand_solid.append(1 if m.is_solid() else 0)
		_cand_echo.append(1 if m.echo else 0)
		if dc <= r + STEP:
			_all.append(k)
			continue
		var half := asin(clampf(r / dc, 0.0, 1.0))
		var ang := (s.center - origin).angle()
		var lo := floori((ang - half) / dtheta)
		var hi := ceili((ang + half) / dtheta)
		if hi - lo >= RAYS:
			_all.append(k)
			continue
		for j in range(lo, hi + 1):
			var i := posmod(j, RAYS)
			var bucket: PackedInt32Array = _bucket[i]
			if bucket.is_empty():
				_bucket_used.append(i)
			bucket.append(k)
			_bucket[i] = bucket

func _glide_all(big_e: float) -> void:
	var e0 := _e[0]
	var d0 := _dist[0]
	var n := ceili((big_e - e0) / STEP)
	var d1 := d0 + n * STEP
	var e1 := e0 + n * STEP
	var c_lo := int((d0 + STEP) / CELL)
	var c_hi := mini(int(d1 / CELL), _cells - 1)
	if c_hi >= c_lo:
		for i in RAYS:
			var base := i * _cells
			for c in range(c_lo, c_hi + 1):
				if _hist[base + c] < 0.0:
					_hist[base + c] = 1.0
	_dist.fill(d1)
	_e.fill(e1)
	_max_dist = d1
	_min_dist = d1
	if e1 >= radius:
		_alive.fill(0)
		_alive_count = 0
		_over.fill(clampf(e1 - radius, 0.0, STEP))
	else:
		_over.fill(clampf(e1 - big_e, 0.0, STEP))
	_prev_e = big_e

func _glide(i: int, big_e: float) -> void:
	var n := ceili((big_e - _e[i]) / STEP)
	var d0 := _dist[i]
	var d1 := d0 + n * STEP
	var a := _amp[i]
	var base := i * _cells
	for c in range(int((d0 + STEP) / CELL), mini(int(d1 / CELL), _cells - 1) + 1):
		if _hist[base + c] < 0.0:
			_hist[base + c] = a
	_dist[i] = d1
	_e[i] += n * STEP
	_cost[i] = 1.0
	_solid[i] = 0
	_inside[i] = 0
	if _e[i] >= radius:
		_alive[i] = 0
		_alive_count -= 1

func _march(i: int, big_e: float, bucket: PackedInt32Array) -> void:
	var dir := _dir[i]
	var d := _dist[i]
	var e := _e[i]
	var a := _amp[i]
	var in_solid := _solid[i]
	var inside := 0
	var base := i * _cells
	var last_cell := _cells - 1
	var guard := 4096
	var last_cost := _cost[i]
	while e < big_e and guard > 0:
		guard -= 1
		var mid := origin + dir * (d + STEP * 0.5)
		var hit := -1
		for k in bucket:
			if mid.distance_squared_to(_cand_c[k]) <= _cand_r2[k] and _cand[k].contains(mid):
				hit = k
				break
		if hit < 0:
			for k in _all:
				if mid.distance_squared_to(_cand_c[k]) <= _cand_r2[k] and _cand[k].contains(mid):
					hit = k
					break
		var cost := 1.0
		inside = 0
		if hit >= 0 and _cand_solid[hit] == 1:
			var sid := _cand_id[hit]
			if in_solid != sid:
				var cell := mini(int(d / CELL), last_cell)
				if _hist[base + cell] < a:
					_hist[base + cell] = a
				_on_hit(i, hit, origin + dir * d, a)
			in_solid = sid
			a = 0.0
		else:
			in_solid = 0
			if hit >= 0:
				cost = _cand_cost[hit]
				inside = 1
		e += STEP * cost
		d += STEP
		last_cost = cost
		var c := mini(int(d / CELL), last_cell)
		if _hist[base + c] < 0.0:
			_hist[base + c] = a
		if e >= radius:
			_alive[i] = 0
			_alive_count -= 1
			break
	_dist[i] = d
	_e[i] = e
	_cost[i] = last_cost
	_amp[i] = a
	_solid[i] = in_solid
	_inside[i] = inside

func _on_hit(i: int, k: int, at: Vector2, amp_there: float) -> void:
	if _cand_echo[k] == 0 or amp_there <= BOUNCE_MIN:
		return
	var n := _cand[k].normal_at(at, origin)
	var d := _dir[i]
	_bounce_at.append(at)
	_bounce_dir.append(d - 2.0 * d.dot(n) * n)
	_bounce_amp.append(amp_there * BOUNCE_KEEP)
	_bounce_went.append(0.0)
	_bounce_ray.append(i)

func _move_bounces(d_e: float) -> void:
	if _bounce_at.is_empty():
		return
	var keep := 0
	for j in _bounce_at.size():
		var went := _bounce_went[j] + d_e
		if went >= BOUNCE_REACH:
			continue
		_bounce_at[keep] = _bounce_at[j] + _bounce_dir[j] * d_e
		_bounce_dir[keep] = _bounce_dir[j]
		_bounce_amp[keep] = _bounce_amp[j]
		_bounce_went[keep] = went
		_bounce_ray[keep] = _bounce_ray[j]
		keep += 1
	_bounce_at.resize(keep)
	_bounce_dir.resize(keep)
	_bounce_amp.resize(keep)
	_bounce_went.resize(keep)
	_bounce_ray.resize(keep)

func bounce_count() -> int:
	return _bounce_at.size()

func _diffuse(d_e: float) -> void:
	if d_e <= 0.0:
		return
	var dtheta := TAU / RAYS
	var rate := WAVELENGTH / TAU * d_e / (dtheta * dtheta)
	var left := _LEFT
	var right := _RIGHT
	var amp := _amp
	var dist := _dist
	var solid := _solid
	var inside := _inside
	var ks := PackedFloat32Array()
	ks.resize(RAYS)
	var lopen := PackedByteArray()
	lopen.resize(RAYS)
	var ropen := PackedByteArray()
	ropen.resize(RAYS)
	var av := PackedFloat32Array()
	av.resize(RAYS)
	var k_max := 0.0
	var steps := PackedInt32Array()
	for i in RAYS:
		var l := left[i]
		var r := right[i]
		var k := 0.0
		var lo := 0
		var ro := 0
		var ai := amp[i]
		if solid[i] == 0 and inside[i] == 0:
			var d := dist[i]
			if d >= DIFFUSE_FROM:
				k = rate / (d * d)
			if solid[l] == 0 and inside[l] == 0 and absf(dist[l] - d) < NEIGHBOUR_GAP:
				lo = 1
				if absf(amp[l] - ai) > 1e-4:
					steps.append(i)
			if solid[r] == 0 and inside[r] == 0 and absf(dist[r] - d) < NEIGHBOUR_GAP:
				ro = 1
				if lo == 0 or absf(amp[l] - ai) <= 1e-4:
					if absf(amp[r] - ai) > 1e-4:
						steps.append(i)
		ks[i] = k
		lopen[i] = lo
		ropen[i] = ro
		av[i] = ai
		k_max = maxf(k_max, k)
	if k_max <= 0.0 or steps.is_empty():
		return
	var n := mini(MAX_SUBSTEPS, maxi(1, ceili(k_max / SUBSTEP_RATE)))
	var active := PackedByteArray()
	active.resize(RAYS)
	active.fill(0)
	for i in steps:
		for j in range(i - n, i + n + 1):
			active[posmod(j, RAYS)] = 1
	var bv := av.duplicate()
	var work := PackedInt32Array()
	for i in RAYS:
		if active[i] == 1 and ks[i] > 0.0:
			ks[i] = minf(MAX_RATE, ks[i] / n)
			work.append(i)
	if work.is_empty():
		return
	for it in n:
		for i in work:
			var ai := av[i]
			var al := av[left[i]] if lopen[i] == 1 else ai
			var ar := av[right[i]] if ropen[i] == 1 else ai
			bv[i] = ai + ks[i] * (al + ar - 2.0 * ai)
		for i in work:
			av[i] = bv[i]
	for i in work:
		_amp[i] = clampf(av[i], 0.0, 1.0)

func amp_at(angle: float, d: float, tol := TOL) -> float:
	var f := fposmod(angle, TAU) / TAU * RAYS
	var i0 := int(f) % RAYS
	var i1 := (i0 + 1) % RAYS
	var w := f - floorf(f)
	var a := _ray_amp_at(i0, d, tol)
	var b := _ray_amp_at(i1, d, tol)
	if a < 0.0 or b < 0.0:
		return -1.0
	return lerpf(a, b, w)

func amp_at_point(p: Vector2, tol := TOL) -> float:
	return amp_at((p - origin).angle(), origin.distance_to(p), tol)

func _ray_amp_at(i: int, d: float, tol: float) -> float:
	if _dist[i] < d - tol:
		return -1.0 if _alive[i] == 1 else 0.0
	var best := 0.0
	var base := i * _cells
	for c in range(maxi(floori((d - tol) / CELL), 0), mini(floori((d + 2.0) / CELL), _cells - 1) + 1):
		best = maxf(best, _hist[base + c])
	return best

func amp_toward(p: Vector2) -> float:
	var f := fposmod((p - origin).angle(), TAU) / TAU * RAYS
	var i0 := int(f) % RAYS
	var i1 := (i0 + 1) % RAYS
	return lerpf(_carried(i0), _carried(i1), f - floorf(f))

func _carried(i: int) -> float:
	return 0.0 if _inside[i] == 1 else _amp[i]

func hear(surfaces: Array[SonarSurface]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var finishing := is_done() or _alive_count == 0
	if not _pending.is_empty():
		var left: Array[Dictionary] = []
		for idx in _pending.size():
			var entry: Dictionary = _pending[idx]
			if not finishing and entry.d0 > _max_dist + LOOK_AHEAD:
				left.append_array(_pending.slice(idx))
				break
			var node := instance_from_id(entry.id)
			if node == null or not is_instance_valid(node):
				continue
			var p: Vector2 = node.sonar_point()
			if entry.depth < 0.0:
				entry.depth = _depth_inside(p, surfaces)
			var a := amp_at((p - origin).angle(), maxf(origin.distance_to(p) - entry.depth, 0.0))
			if a < 0.0:
				left.append(entry)
				continue
			if a >= FIND:
				out.append(entry)
		_pending = left
	if is_done():
		for entry in _far:
			var node := instance_from_id(entry.id)
			if node and is_instance_valid(node) and amp_toward(node.sonar_point()) >= FIND:
				out.append(entry)
		_far.clear()
	_touch_reactive(surfaces)
	return out

func _depth_inside(p: Vector2, surfaces: Array[SonarSurface]) -> float:
	for s in surfaces:
		if _ignore.has(s.get_instance_id()) or not s.get_sonar_material().is_solid():
			continue
		if p.distance_squared_to(s.center) > s.bound_radius * s.bound_radius:
			continue
		if s.contains(p):
			return p.distance_to(s.entry_point(origin, p))
	return 0.0

func _touch_reactive(surfaces: Array[SonarSurface]) -> void:
	if not sweep:
		return
	for s in surfaces:
		if not s.get_sonar_material().reactive or s.sample_count() == 0:
			continue
		if origin.distance_to(s.center) - s.bound_radius > _max_dist + TOL:
			continue
		var sid := s.get_instance_id()
		var lit: PackedByteArray = _lit.get(sid, PackedByteArray())
		var pts := s.global_samples()
		if lit.size() != s.sample_count():
			var fresh := lit.is_empty()
			lit.resize(s.sample_count())
			for i in pts.size():
				lit[i] = 0 if fresh or origin.distance_to(pts[i]) > _min_dist - TOL else 1
		for i in pts.size():
			if lit[i] == 1:
				continue
			var a := amp_at_point(pts[i])
			if a < 0.0:
				continue
			lit[i] = 1
			if a >= SEE and s.faces(i, origin):
				s.touch(i, minf(a, 1.0), origin, get_instance_id())
		_lit[sid] = lit

func draw(ci: CanvasItem) -> void:
	var t := clampf(age / lifetime, 0.0, 1.0)
	var base := alpha * (1.0 - t)
	if base <= 0.001:
		return
	for n in lines:
		_draw_line(ci, base * (1.0 - n * LINE_FADE), n * LINE_GAP)
	_draw_bounces(ci, base)

func _draw_line(ci: CanvasItem, base: float, lag: float) -> void:
	var fd := PackedFloat32Array()
	fd.resize(RAYS)
	var amp := PackedFloat32Array()
	amp.resize(RAYS)
	var uniform := true
	var d0 := maxf(_dist[0] - _over[0] - lag, 0.0)
	var a0 := _line_amp(0, d0, lag)
	for i in RAYS:
		var d := maxf(_dist[i] - _over[i] - lag, 0.0)
		var a := _line_amp(i, d, lag)
		fd[i] = d
		amp[i] = a
		if uniform and (absf(d - d0) > 0.05 or absf(a - a0) > 0.002):
			uniform = false
	if uniform:
		if d0 >= 4.0 and a0 >= 0.02:
			var c := color
			c.a = base * a0
			ci.draw_arc(origin, d0, 0.0, TAU, clampi(ceili(TAU * d0 / 8.0), 32, 1024), c, width, true)
		return
	var dtheta := TAU / RAYS
	var ok := PackedByteArray()
	ok.resize(RAYS)
	var start := 0
	var broken := false
	for i in RAYS:
		var j := (i + 1) % RAYS
		var good := fd[i] >= 4.0 and fd[j] >= 4.0 and absf(fd[i] - fd[j]) <= NEIGHBOUR_GAP \
			and (amp[i] + amp[j]) * 0.5 >= 0.02
		ok[i] = 1 if good else 0
		if not good and not broken:
			broken = true
			start = j
	var sub1 := _DIR_SUB[0]
	var sub2 := _DIR_SUB[1]
	var sub3 := _DIR_SUB[2]
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var c := color
	for n in RAYS:
		var i := (start + n) % RAYS
		if ok[i] == 0:
			_flush(ci, pts, cols)
			pts.clear()
			cols.clear()
			continue
		var j := (i + 1) % RAYS
		var di := fd[i]
		var dj := fd[j]
		var ai := base * amp[i]
		var aj := base * amp[j]
		if pts.is_empty():
			pts.append(origin + _DIR[i] * di)
			c.a = ai
			cols.append(c)
		var chord := maxf(di, dj) * dtheta
		if chord > 32.0:
			pts.append(origin + sub1[i] * lerpf(di, dj, 1.0 / 3.0))
			c.a = lerpf(ai, aj, 1.0 / 3.0)
			cols.append(c)
			pts.append(origin + sub3[i] * lerpf(di, dj, 2.0 / 3.0))
			c.a = lerpf(ai, aj, 2.0 / 3.0)
			cols.append(c)
		elif chord > 16.0:
			pts.append(origin + sub2[i] * (di + dj) * 0.5)
			c.a = (ai + aj) * 0.5
			cols.append(c)
		pts.append(origin + _DIR[j] * dj)
		c.a = aj
		cols.append(c)
	_flush(ci, pts, cols)

func _line_amp(i: int, d: float, lag: float) -> float:
	if lag <= 0.0:
		return _amp[i] * (0.45 if _inside[i] == 1 else 1.0)
	return maxf(_hist[i * _cells + clampi(int(d / CELL), 0, _cells - 1)], 0.0)

func _draw_bounces(ci: CanvasItem, base: float) -> void:
	var count := _bounce_at.size()
	for j in count:
		var c := BOUNCE_COLOR
		c.a = BOUNCE_ALPHA * base * _bounce_amp[j] * (1.0 - _bounce_went[j] / BOUNCE_REACH)
		if c.a <= 0.002:
			continue
		var at := _bounce_at[j]
		if j + 1 < count and _bounce_ray[j + 1] == _bounce_ray[j] + 1 \
				and at.distance_to(_bounce_at[j + 1]) < NEIGHBOUR_GAP:
			ci.draw_line(at, _bounce_at[j + 1], c, width, true)
		else:
			ci.draw_rect(Rect2(at - Vector2.ONE, Vector2(2, 2)), c)

func _flush(ci: CanvasItem, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	if pts.size() >= 2:
		ci.draw_polyline_colors(pts, cols, width, true)
