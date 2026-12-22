extends TallowArt
class_name MallowHull

const H := 172.0
const HIDDEN := -0.82

var turn := 0.0
# Drawing the half over Rook's face, where whatever is round the back must not show
var over := false
var middle := 0.0
var ground := 2000.0
var X: Vector3
var Y: Vector3
var W: Vector3
var O: Vector3
var U: Vector3
var side := 1.0
var B := H

func _lon() -> float:
	return MallowWreck.LON + turn

func _up(lat: float, lon: float) -> Vector3:
	return Vector3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat))

func _g(s: float, e: float, h := 0.0) -> Vector3:
	return _up(MallowWreck.LAT - s / ground, _lon() + e / (ground * cos(MallowWreck.LAT))) * (ground + h)

func _v(p: Vector3) -> Vector2:
	return Vector2(p.x, p.y)

func _seat(mid: float, along: float, sink: float, tilt: float) -> void:
	var lat := MallowWreck.LAT - along / ground
	U = _up(lat, _lon())
	var north := Vector3(sin(lat) * sin(_lon()), -cos(lat), sin(lat) * cos(_lon()))
	W = Vector3(cos(_lon()), 0, -sin(_lon()))
	var t := deg_to_rad(tilt)
	X = north * cos(t) - U * sin(t)
	Y = -U * cos(t) - north * sin(t)
	O = U * (ground + H - sink) - X * mid
	middle = mid
	side = 1.0 if W.z >= 0.0 else -1.0
	B = H - sink + 8.0

func _p(x: float, y: float, w: float) -> Vector3:
	return O + X * x + Y * y + W * w

func _sees_side(w: float) -> bool:
	return absf(W.z) > 0.02 and (not over or _p(middle, B, w).z > 0.0)

func _shown(pts: Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Vector3 in in_front(pts, closed) if over else pts:
		out.append(_v(q))
	return out

static func in_front(pts: Array, closed: bool) -> Array:
	var out := []
	for i in pts.size():
		var a: Vector3 = pts[i]
		if a.z >= 0.0:
			out.append(a)
		if i == pts.size() - 1 and not closed:
			break
		var b: Vector3 = pts[(i + 1) % pts.size()]
		if (a.z >= 0.0) != (b.z >= 0.0):
			out.append(a.lerp(b, a.z / (a.z - b.z)))
	return out

func _line(a: Vector3, b: Vector3, color: Color, width: float) -> void:
	_strip([a, b], color, width)

func _strip(pts: Array, color: Color, width: float) -> void:
	var a := _shown(pts, false)
	if a.size() > 1:
		draw_polyline(a, color, width)

func _dot(p: Vector3, radius: float, color: Color) -> void:
	if not over or p.z >= 0.0:
		draw_circle(_v(p), radius, color)

func _on_side(w: float) -> void:
	_rng.seed = 77
	draw_set_transform_matrix(Transform2D(_v(X), _v(Y), _v(O + W * w)))

func _on_top(y: float) -> void:
	_rng.seed = 78
	draw_set_transform_matrix(Transform2D(_v(X), _v(W), _v(O + Y * y)))

func _flat() -> void:
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _poly(pts: Array, fill: Color, width := 2.0) -> void:
	var a := _shown(pts, true)
	var area := 0.0
	for i in a.size():
		area += a[i].cross(a[(i + 1) % a.size()])
	if absf(area) < 30.0:
		return
	_plate(Array(a), fill, width)

func _end(x: float, h: float, w: float, fill := DARK) -> void:
	var b := minf(h, B)
	_poly([_p(x, -h, -w), _p(x, -h, w), _p(x, b, w), _p(x, b, -w)], fill)
	if w < 100.0:
		return
	for k: float in [-0.6, 0.6]:
		_line(_p(x, -h + 4, k * w), _p(x, b, k * w), MID, 4.0)
	_line(_p(x, -h * 0.45, -w), _p(x, -h * 0.45, w), MID, 4.0)
	_poly([_p(x, -30, -34), _p(x, -30, 34), _p(x, b, 34), _p(x, b, -34)], Colors.SPACE, 1.5)

func _fill(pts: Array, color: Color) -> void:
	_poly2(Array(_shown(pts, true)), color)

func _skirt(x: float, len: float, h: float) -> void:
	if B < h and _sees_side(side * h):
		_fill([_p(x - 2, B, side * h), _p(x + len + 2, B, side * h), _p(x + len + 2, h + 3, side * h), _p(x - 2, h + 3, side * h)], Color(0.445, 0.415, 0.395))

func _ring3(x: float, h: float) -> void:
	_flat()
	var c := [_p(x, B, -h), _p(x, -h, -h), _p(x, -h, h), _p(x, B, h)]
	_strip(c, LIGHT, 17.0)
	_strip(c, MID, 13.0)
	for k: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
		_dot(_p(x, -h, k * h), 2.5, LIGHT)
		_dot(_p(x, minf(k * h, B), side * h), 2.5, LIGHT)

func _solid(x: float, len: float, h: float, art: Callable, top: Callable) -> void:
	_flat()
	_end(x + len if X.z > 0.0 else x, h, h)
	if _sees_side(side * h):
		_on_side(side * h)
		art.call()
		_flat()
		_skirt(x, len, h)
	if -Y.z > 0.02:
		_on_top(-h)
		top.call()
	_flat()

func _neck3(x: float, w: float, h: float) -> void:
	var f := func() -> void: _neck(x, w, h)
	_solid(x, w, h, f, f)

func _flange3(x: float, h: float) -> void:
	var f := func() -> void: _flange(x, h)
	_solid(x - 8, 16, h, f, f)

func _rib(x: float, w: float, share: float, back: bool) -> void:
	var top := -H + 2 * H * share
	var c := [_p(x, B, w), _p(x, minf(top + 96, B - 4), w)]
	if share < 0.1:
		for k in 7:
			var t := (k + 1) / 7.0
			c.append(_p(x + 30 * t * t, top + 96 - 116 * t + 8 * t * t, w * (1.0 - 0.62 * t * t)))
	else:
		c.append(_p(x + 7, top, w))
	if back:
		_strip(c, LIGHT.lerp(MID, 0.6), 9.0)
		_strip(c, DARK.lerp(MID, 0.45), 6.0)
		return
	_strip(c, LIGHT, 12.0)
	_strip(c, MID, 8.0)

func _shell3(x: float, w: float, cut: Array) -> void:
	var n := cut.size()
	var pitch := w / n
	_flat()
	_poly([_p(x, B, -H), _p(x + w, B, -H), _p(x + w, B, H), _p(x, B, H)], DARK, 1.5)
	for i in n:
		var fx: float = x + pitch * (i + 0.2)
		_line(_p(fx, B, -H), _p(fx, B, H), MID, 5.0)
	for i in n:
		_rib(x + pitch * (i + 0.2), -side * H, float(cut[i]) * 0.8, true)
	for y: float in [0.0, -0.5]:
		var from := 0
		while from < n and -H + 2 * H * float(cut[from]) > y * H:
			from += 1
		var to := n - 1
		while to > from and -H + 2 * H * float(cut[to]) > y * H:
			to -= 1
		if to <= from:
			continue
		# What is left of each deck: beams across, and a strip of floor down the far side
		var a := x + from * pitch
		var b := x + (to + 0.7) * pitch
		var in_w := -side * H * (0.42 - y * 0.6)
		_poly([_p(a, y * H, -side * H), _p(b, y * H, -side * H), _p(b - 30, y * H, in_w), _p(a + 18, y * H, in_w)], DARK.lerp(MID, 0.55), 1.5)
		_line(_p(a, y * H, side * H), _p(b, y * H, side * H), DARK, 7.0)
		_line(_p(a, y * H - 3, side * H), _p(b, y * H - 3, side * H), LIGHT, 1.5)
	for i in n:
		_rib(x + pitch * (i + 0.2), side * H, float(cut[i]), false)
	for w2: float in [-side * H, side * H]:
		_line(_p(x, B, w2), _p(x + w, B, w2), LIGHT, 10.0)
		_line(_p(x, B, w2), _p(x + w, B, w2), MID, 7.0)

func _half_side() -> void:
	_plate([Vector2(392, -H), Vector2(550, -H), Vector2(564, -H + 14), Vector2(564, H), Vector2(330, H), Vector2(330, 70), Vector2(366, 70), Vector2(366, -16), Vector2(414, -16), Vector2(414, -98), Vector2(392, -98)], MID)
	draw_rect(Rect2(333, H * 0.6, 228, 60), Color(Colors.SPACE, 0.22))
	for x: float in [430.0, 496.0]:
		_seam(x, -H + 3, x, H)
	_seam(368, 0, 562, 0)
	_seam(416, -86, 562, -86)
	_windows(Vector2(434, -122), 7)
	_windows(Vector2(434, -40), 7)
	_windows(Vector2(390, 40), 9)

func _half_top() -> void:
	_plate([Vector2(392, -H), Vector2(564, -H), Vector2(564, H), Vector2(392, H), Vector2(410, 96), Vector2(438, 60), Vector2(404, 10), Vector2(424, -50), Vector2(398, -90)], MID)
	for x: float in [462.0, 518.0]:
		_seam(x, -H + 3, x, H - 3)
	for y: float in [-86.0, 86.0]:
		_seam(424, y, 562, y)
	_box(Rect2(474, -34, 60, 68), DARK, 1.5)
	_seam(504, -32, 504, 32, MID, 3.0)

func _half_block() -> void:
	_shell3(236, 170, [0.0, 0.0, 0.0, 0.0])
	_flat()
	_end(564 if X.z > 0.0 else 400, H, H)
	if _sees_side(side * H):
		_on_side(side * H)
		_half_side()
		_flat()
		_skirt(330, 234, H)
	if -Y.z > 0.02:
		_on_top(-H)
		_half_top()
	_flat()

func _torn_side() -> void:
	_plate([Vector2(-180, 0), Vector2(-60, 0), Vector2(-60, 52), Vector2(-100, 52), Vector2(-100, 124), Vector2(-180, 124)], MID)
	_windows(Vector2(-168, 22), 6)

func _bow3() -> void:
	var b := 124.0
	_flat()
	if X.z > 0.0:
		for y: float in [26.0, -26.0]:
			for w: float in [-26.0, 26.0]:
				var end := 984.0 if y < 0.0 else 946.0
				_line(_p(856, y, w), _p(end, y, w), LIGHT, 5.0)
	if X.z > 0.0:
		_poly([_p(856, -70, -b), _p(856, -70, b), _p(856, 70, b), _p(856, 70, -b)], DARK.lerp(MID, 0.4))
		_poly([_p(857, -30, -30), _p(857, -30, 30), _p(857, 30, 30), _p(857, 30, -30)], MID)
	else:
		_end(640, b, b)
	if _sees_side(side * b):
		_on_side(side * b)
		_plate([Vector2(640, -124), Vector2(800, -124), Vector2(856, -70), Vector2(856, 70), Vector2(800, 124), Vector2(640, 124)], MID)
		draw_rect(Rect2(643, 74, 150, 48), Color(Colors.SPACE, 0.22))
		for x: float in [706.0, 772.0]:
			_seam(x, -121, x, 121)
		_seam(643, 0, 853, 0)
		_windows(Vector2(722, -78), 6)
		_windows(Vector2(664, -36), 5)
		_flat()
		_skirt(640, 216, b)
	if -Y.z > 0.02:
		_on_top(-b)
		_plate([Vector2(640, -b), Vector2(800, -b), Vector2(800, b), Vector2(640, b)], MID)
		_seam(706, -121, 706, 121)
		_seam(643, 0, 797, 0)
		_box(Rect2(660, -70, 34, 40), DARK, 1.5)
		_flat()
	# Sloped brow with the bridge windows across it
	if (X * 0.69 - Y * 0.72).z > 0.02:
		_poly([_p(800, -124, -b), _p(800, -124, b), _p(856, -70, b), _p(856, -70, -b)], MID)
		for i in 9:
			var w := -96.0 + i * 22
			_poly([_p(818, -107, w), _p(818, -107, w + 14), _p(836, -89, w + 14), _p(836, -89, w)], Colors.SPACE, 1.0)
	_line(_p(690, -124, 0), _p(690, -214, 0), LIGHT, 2.5)
	_line(_p(678, -180, 0), _p(702, -180, 0), LIGHT, 2.0)
	_line(_p(682, -198, 0), _p(698, -198, 0), LIGHT, 2.0)
	if X.z <= 0.0 or absf(W.z) > 0.5:
		for y: float in [-26.0, 26.0]:
			var end := 984.0 if y < 0.0 else 946.0
			_line(_p(856, y, side * 26), _p(end, y, side * 26), LIGHT, 5.0)
			_line(_p(856, y, side * 26), _p(end, y, side * 26), DARK, 2.0)
		for i in 4:
			var x := 878.0 + i * 24
			_line(_p(x, -26 if i % 2 else 26, side * 26), _p(x + 24, 26 if i % 2 else (-26 if i < 3 else 4), side * 26), MID, 3.0)

func _poly2(pts: Array, c: Color) -> void:
	var p := PackedVector2Array(pts)
	if p.size() < 3 or Geometry2D.triangulate_polygon(p).is_empty():
		return
	draw_colored_polygon(p, c)

func _heap(sgn: float) -> void:
	_flat()
	_rng.seed = 9 if sgn > 0 else 10
	var last: Array = []
	for i in 61:
		var s := lerpf(-900, 760, i / 60.0)
		var mound := sqrt(clampf(1.0 - absf(s + 60) / 850.0, 0.0, 1.0))
		var lump := 0.5 + 0.5 * sin(s * 0.013 + sgn * 1.7) * cos(s * 0.0047)
		var h := (18.0 + 60.0 * lump) * mound * _rng.randf_range(0.7, 1.2)
		var wide := (14.0 + 62.0 * lump) * mound * _rng.randf_range(0.8, 1.15) + 2.0
		var e := sgn * (182 + wide)
		var now := [_g(s, e - sgn * wide), _g(s, e, h), _g(s, e + sgn * wide)]
		if not last.is_empty():
			var lit := Color(0.50, 0.468, 0.446)
			var dim := Color(0.36, 0.336, 0.32)
			for k in 2:
				_fill([last[k], last[k + 1], now[k + 1], now[k]], lit if (k == 0) == (sgn > 0) else dim)
		last = now
	for i in 26:
		var p := _g(_rng.randf_range(-950, 800), sgn * _rng.randf_range(230, 400), 5)
		var z := _rng.randf_range(5, 14)
		if p.z > 0.0:
			var q := _v(p)
			draw_colored_polygon(PackedVector2Array([q + Vector2(-z, z * 0.5), q + Vector2(-z * 0.4, -z * 0.8), q + Vector2(z * 0.7, -z * 0.6), q + Vector2(z, z * 0.5)]), Color(0.37, 0.345, 0.328))

func _draw() -> void:
	var lon := _lon()
	if cos(lon) < HIDDEN:
		return
	_seat(400, 118, 52, 1.5)
	var toward := side
	_heap(-toward)
	var parts: Array[Callable] = [_stern_part, _mid_part, _bow_part]
	if cos(lon) < 0.0:
		parts.reverse()
	for p in parts:
		p.call()
	_heap(toward)
	_flat()

func _run(items: Array) -> void:
	if X.z < 0.0:
		items.reverse()
	for i: Callable in items:
		i.call()

func _stern_part() -> void:
	_seat(-30, -330, 58, -2.0)
	_run([func() -> void: _shell3(-424, 156, [0.8, 0.52, 0.2]), func() -> void: _ring3(-272, 184),
		func() -> void: _neck3(-264, 68, 140), func() -> void: _ring3(-188, 184),
		func() -> void:
			_shell3(-180, 324, [0.0, 0.0, 0.0, 0.38, 0.0, 0.0, 0.0, 0.0])
			if _sees_side(side * H):
				_on_side(side * H)
				_torn_side()
				_flat(),
		func() -> void: _ring3(152, 184)])

func _mid_part() -> void:
	_seat(400, 118, 52, 1.5)
	_run([func() -> void: _neck3(168, 52, 140), func() -> void: _ring3(228, 184), _half_block,
		func() -> void: _flange3(568, 184), func() -> void: _neck3(576, 56, 120)])

func _bow_part() -> void:
	_seat(740, 452, 84, 3.0)
	_run([func() -> void: _flange3(634, 132), _bow3])
