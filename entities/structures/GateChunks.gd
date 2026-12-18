extends RefCounted
# Must not name Gate, GateHole, ScrapBlock or ScrapArt (class cycle).
class_name GateChunks

const STONE_1 := 0
const STONE_2 := 1
const STONE_3 := 2
const FLOATER := 3
const COUNT := 4

const MID := [169.42, 305.27, 13.04, 217.25]

const HOME := [
	Vector2(-226.7, 42.93),
	Vector2(131.72, -186.39),
	Vector2(222.45, 51.54),
	Vector2(-182.76, -138.05),
]

const POLYGONS := [
	[
		Vector2(-24.23, 25.15), Vector2(-23.91, 19.69), Vector2(-25.65, 14.78), Vector2(-26.42, 9.63),
		Vector2(-28.73, 4.78), Vector2(-29.79, -0.33), Vector2(-30.58, -5.49), Vector2(-29.21, -10.92),
		Vector2(-31.88, -15.84), Vector2(-19.74, -15.16), Vector2(-7.72, -15.66), Vector2(3.83, -20.4),
		Vector2(16.01, -19.42), Vector2(27.79, -22.1), Vector2(28.24, -18.11), Vector2(28.79, -14.13),
		Vector2(29.41, -10.16), Vector2(30.1, -6.21), Vector2(30.87, -2.27), Vector2(31.73, 1.65),
		Vector2(32.67, 5.56), Vector2(33.68, 9.44), Vector2(21.6, 10.71), Vector2(10.95, 17.28),
		Vector2(-1.21, 18.33), Vector2(-12.3, 23.25),
	],
	[
		Vector2(-15.64, -46.26), Vector2(-6.84, -41.66), Vector2(1.35, -35.99),
		Vector2(10.2, -31.47), Vector2(17.03, -23.93), Vector2(26.41, -20.01),
		Vector2(34.17, -13.81), Vector2(41.7, -7.33), Vector2(48.97, -0.57), Vector2(43.77, 11.15),
		Vector2(28.8, 13.38), Vector2(24.56, 25.9), Vector2(16.81, 35.1), Vector2(7.27, 42.57),
		Vector2(1.68, 37.36), Vector2(-4.11, 32.39), Vector2(-10.08, 27.63), Vector2(-16.23, 23.1),
		Vector2(-22.55, 18.8), Vector2(-29.02, 14.76), Vector2(-35.65, 10.97), Vector2(-42.42, 7.43),
		Vector2(-35.4, -2.47), Vector2(-37.65, -16.9), Vector2(-30.08, -26.6),
		Vector2(-17.04, -33.51),
	],
	[
		Vector2(36.84, -32.25), Vector2(35.91, -22.33), Vector2(34.6, -12.45), Vector2(32.91, -2.62),
		Vector2(30.85, 7.13), Vector2(28.41, 16.79), Vector2(24.67, 26.06), Vector2(22.44, 35.81),
		Vector2(18.91, 45.13), Vector2(8.96, 37.66), Vector2(-4.03, 37.84), Vector2(-12.82, 27.4),
		Vector2(-28.17, 33.31), Vector2(-36.79, 22.82), Vector2(-34.07, 15.65),
		Vector2(-31.64, 8.38), Vector2(-29.48, 1.02), Vector2(-27.61, -6.41),
		Vector2(-26.02, -13.91), Vector2(-24.72, -21.47), Vector2(-23.71, -29.07),
		Vector2(-23, -36.7), Vector2(-10.79, -39.4), Vector2(0.6, -30.94), Vector2(13.13, -37.35),
		Vector2(24.63, -30.12),
	],
	[
		Vector2(-41.33, 6.2), Vector2(-37.33, -0.37), Vector2(-31.87, -5.96),
		Vector2(-28.77, -13.13), Vector2(-24.21, -19.32), Vector2(-19.47, -25.37),
		Vector2(-14.55, -31.27), Vector2(-9.46, -37.03), Vector2(-4.2, -42.63), Vector2(0.01, -29.6),
		Vector2(13.82, -26.74), Vector2(18.53, -14.29), Vector2(25.56, -4.19), Vector2(38.94, -0.94),
		Vector2(34.9, 3.37), Vector2(30.98, 7.8), Vector2(27.2, 12.34), Vector2(23.55, 17),
		Vector2(20.04, 21.76), Vector2(16.68, 26.62), Vector2(13.46, 31.57), Vector2(10.38, 36.62),
		Vector2(2.51, 26.45), Vector2(-13.36, 29.82), Vector2(-19.85, 17.02), Vector2(-32.13, 14.25),
	],
]

const SCRIPT_RADIUS := 216.0

static func exists(id: int) -> bool:
	return id >= 0 and id < COUNT

static func mid(id: int) -> float:
	return deg_to_rad(float(MID[id]))

static func home(id: int) -> Vector2:
	return HOME[id]

static func gate_polygon(id: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in POLYGONS[id]:
		out.append(HOME[id] + p)
	return out

static func seated(id: int) -> Transform2D:
	return Transform2D(mid(id) - PI, home(id))

static func outline(id: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var turn := PI - mid(id)
	for p: Vector2 in POLYGONS[id]:
		out.append(p.rotated(turn))
	return out

static func face_point(id: int, side: Vector2) -> Vector2:
	var poly := outline(id)
	var lo := poly[0]
	var hi := poly[0]
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	var from := (lo + hi) * 0.5
	var to := from + side * (hi - lo).length()
	var best := from
	for i in poly.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(from, to, poly[i], poly[(i + 1) % poly.size()])
		if hit != null and (hit as Vector2).distance_squared_to(from) > best.distance_squared_to(from):
			best = hit
	return best
