extends RefCounted
class_name BeltLayout

const INNER := 195_000.0
const OUTER := 211_000.0
const SEED := 7
const CHUNK := 1500.0
const LANE := Vector2(420.0, 980.0)
const SLIDE := Vector2(16.0, 42.0)
# Clear space kept between two rocks; the ship is 18 px wide.
const GAP := 68.0
const LANE_GAP := 40.0
const FILL := Vector2(0.045, 0.27)
const TRIES := 170
const SMALL_ONLY_AFTER := 90
const BIG := [0, 1, 2]
const MID := [3, 4, 5, 6, 7, 8]
const SMALL := [9, 10, 11, 12, 13, 14]
const KEPT_CHUNKS := 400

static var _arts: Array[AsteroidArt] = []

var lanes: Array[Dictionary] = []
var _chunks := {}


# Off the filesystem by number, so the bake stays the one list of rocks.
static func arts() -> Array[AsteroidArt]:
	if _arts.is_empty():
		for i in BIG.size() + MID.size() + SMALL.size():
			_arts.append(load("res://assets/asteroids/belt/rock_%02d.tres" % i) as AsteroidArt)
	return _arts


# 0 at Veld's side, 1 at Crom's
static func depth_at(from_sun: float) -> float:
	return inverse_lerp(OUTER, INNER, from_sun)


static func thickness(depth: float) -> float:
	return smoothstep(0.0, 0.42, depth) * (1.0 - smoothstep(0.58, 1.0, depth))


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var out := OUTER
	while out > INNER:
		var left := out - INNER
		var height := rng.randf_range(LANE.x, LANE.y)
		if left - height < LANE.x:
			height = left
		var mid := out - height * 0.5
		var count := int(TAU * mid / CHUNK)
		lanes.append({
			"top": out, "height": height, "mid": mid, "count": count, "step": TAU / count,
			"depth": depth_at(mid), "from": rng.randf() * TAU,
			"slide": rng.randf_range(SLIDE.x, SLIDE.y) * (1.0 if lanes.size() % 2 else -1.0),
		})
		out -= height


func chunk(lane_index: int, index: int) -> Array[Dictionary]:
	var key := Vector2i(lane_index, index)
	if _chunks.has(key):
		return _chunks[key]
	if _chunks.size() > KEPT_CHUNKS:
		_chunks.clear()
	var lane := lanes[lane_index]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, lane_index, index])
	var width: float = lane.step * lane.mid
	var want := lerpf(FILL.x, FILL.y, thickness(lane.depth)) * width * float(lane.height)
	var rocks: Array[Dictionary] = []
	var filled := 0.0
	for n in TRIES:
		if filled >= want:
			break
		var roll := rng.randf()
		var from: Array = SMALL
		if n <= SMALL_ONLY_AFTER:
			from = BIG if roll < 0.28 else (MID if roll < 0.68 else SMALL)
		var art: int = from[rng.randi() % from.size()]
		var r := arts()[art].reach()
		var x := rng.randf()
		var y := rng.randf()
		var turn := rng.randf() * TAU
		var spin := rng.randf_range(-1.0, 1.0) * (0.02 if r > 180.0 else (0.06 if r > 60.0 else 0.22))
		if r * 2.0 > float(lane.height) - LANE_GAP or r * 2.0 > width - GAP:
			continue
		# Near the target a big rock only sometimes goes in, or one giant would fill a sparse edge
		var area := PI * r * r * 0.8
		if filled + area > want and rng.randf() * area > want - filled:
			continue
		var at := Vector2(
			lerpf(r + GAP * 0.5, width - r - GAP * 0.5, x),
			lerpf(r + LANE_GAP * 0.5, lane.height - r - LANE_GAP * 0.5, y))
		if rocks.any(func(o: Dictionary) -> bool: return at.distance_to(o.at) < r + o.reach + GAP):
			continue
		rocks.append({"key": Vector3i(lane_index, index, n), "art": art, "reach": r, "at": at, "turn": turn, "spin": spin})
		filled += area
	_chunks[key] = rocks
	return rocks


func pose(rock: Dictionary, clock: float) -> Transform2D:
	var lane := lanes[rock.key.x]
	var at: Vector2 = rock.at
	var angle: float = lane.from + (rock.key.y + at.x / (lane.step * lane.mid)) * lane.step + lane.slide / lane.mid * clock
	var out: float = lane.top - at.y
	# Not Vector2.from_angle: it rounds the angle, and this far out rocks would move in 0.1 px jumps
	return Transform2D(wrapf(rock.turn + rock.spin * clock, -PI, PI), Vector2(cos(angle) * out, sin(angle) * out))


# Every rock whose edge comes within `reach` of a point measured from the Sun
func near(at: Vector2, reach: float, clock: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var from_sun := at.length()
	for i in lanes.size():
		var lane := lanes[i]
		if from_sun - reach > lane.top or from_sun + reach < lane.top - lane.height:
			continue
		var along: float = at.angle() - lane.from - lane.slide / lane.mid * clock
		var half := reach / (from_sun - reach)
		for c in range(floori((along - half) / lane.step), floori((along + half) / lane.step) + 1):
			for rock in chunk(i, posmod(c, lane.count)):
				if pose(rock, clock).origin.distance_to(at) < reach + rock.reach:
					out.append(rock)
	return out
