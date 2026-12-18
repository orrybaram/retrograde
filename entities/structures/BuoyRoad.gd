extends Node2D
class_name BuoyRoad

const GROUP := &"buoy_road"
const SPACING := 520.0
const LANE_HALF := 85.0
const SIZE := 4.5
const SEEN_AT := 280.0
const RUN_SPEED := 5.0
const RUN_EVERY := 9
const DIM := 0.16
const TAIL := 0.55
const FROM_ROOK := [Vector2(2100.0, -250.0), Vector2(1300.0, -450.0), Vector2(300.0, -480.0), Vector2(-400.0, -500.0)]
const HEAD := Vector2(-800.0, -430.0)
const ROUND_THE_STERN := [Vector2(-1190.0, -120.0), Vector2(-1250.0, 330.0)]
const RING_ASIDE := 430.0
const RING_LEAD := 600.0
const BEND_AT := 0.4
const BEND := 2400.0
const VELD_SHORT := 1000.0
const ROCK_CLEAR := GateRock.RADIUS + 230.0
const DETOUR := 1.12
const LEG := 100
const ROUNDING := 3
const TRIM := 300.0

var pairs: Array[Transform2D] = []
var keys := PackedInt32Array()
var _laid_on := -1
var _clock := 0.0
var _marks: Array[BuoyMinimapTarget] = []


static func find(tree: SceneTree) -> BuoyRoad:
	return tree.get_first_node_in_group(GROUP) as BuoyRoad


func _ready() -> void:
	add_to_group(GROUP)
	z_index = -1


func _exit_tree() -> void:
	_drop_marks()


func _process(delta: float) -> void:
	if _laid_on != Calendar.day:
		lay()
	_clock += delta
	modulate.a = _layer_alpha()
	_note_seen()
	queue_redraw()


func lay() -> void:
	var station := get_tree().get_first_node_in_group(&"space_stations") as SpaceStation
	var gate := _ring()
	if station == null or station.parent_planet == null or gate == null or gate.rock == null:
		return
	_laid_on = Calendar.day
	var home := Transform2D(station.global_rotation, OrbitalMotion.body_position_on(station, Calendar.day))
	var ring := OrbitalMotion.body_position_on(gate, Calendar.day)
	var veld := OrbitalMotion.body_position_on(gate.parent_planet, Calendar.day)
	var rock := ring + gate.rock.position.rotated(gate.global_rotation)
	var by_ring := ring + aside(ring, veld) * RING_ASIDE
	_place_pairs(route(home, ring, veld, rock), [by_ring] if past_rook(home, ring) else [home * HEAD, by_ring])
	_drop_marks()
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		for i in pairs.size():
			var mark := BuoyMinimapTarget.new(self, i)
			_marks.append(mark)
			minimap.register_target(mark)


func _ring() -> Gate:
	for node in get_tree().get_nodes_in_group(&"gates"):
		if node is Gate and (node as Gate).broken:
			return node as Gate
	return null


func _drop_marks() -> void:
	var minimap := Minimap.get_instance(get_tree()) if is_inside_tree() else null
	if minimap:
		for mark in _marks:
			minimap.unregister_target(mark)
	_marks.clear()


# With the ring round on Rook's side the road starts at the bay instead, or it would loop round SRV-7
static func past_rook(home: Transform2D, ring: Vector2) -> bool:
	return absf((home.affine_inverse() * ring).angle()) < deg_to_rad(60.0)


# The side of the ring the road keeps to, and bends out on: the TALLOW lies off the other
static func aside(ring: Vector2, veld: Vector2) -> Vector2:
	return ring.direction_to(veld).rotated(PI / 2.0)


static func route(home: Transform2D, ring: Vector2, veld: Vector2, rock: Vector2) -> PackedVector2Array:
	var way := PackedVector2Array()
	for at: Vector2 in FROM_ROOK + [HEAD]:
		way.append(home * at)
	if past_rook(home, ring):
		way.reverse()
	elif (home.affine_inverse() * ring).y > 0.0:
		for at: Vector2 in ROUND_THE_STERN:
			way.append(home * at)
	var from := way[way.size() - 1]
	var onward := ring.direction_to(veld)
	var side := aside(ring, veld)
	var near_side := ring + side * RING_ASIDE - onward * RING_LEAD
	var far_side := ring + side * RING_ASIDE + onward * RING_LEAD
	var bend := ring.lerp(veld, BEND_AT) + side * BEND
	var stops := [from, near_side, far_side, bend, veld - onward * VELD_SHORT]
	for i in range(1, stops.size()):
		way.append_array(_around(stops[i - 1], stops[i], rock))
		way.append(stops[i])
	return _rounded(way)


static func _around(from: Vector2, to: Vector2, rock: Vector2) -> PackedVector2Array:
	var near := Geometry2D.get_closest_point_to_segment(rock, from, to)
	if near.distance_to(rock) >= ROCK_CLEAR or near == from or near == to:
		return PackedVector2Array()
	var out := from.direction_to(to).orthogonal()
	if out.dot(near - rock) < 0.0:
		out = -out
	return PackedVector2Array([rock + out * ROCK_CLEAR * DETOUR])


static func _rounded(way: PackedVector2Array) -> PackedVector2Array:
	for n in ROUNDING:
		var next := PackedVector2Array([way[0]])
		for i in way.size() - 1:
			var trim := way[i].direction_to(way[i + 1]) * minf(way[i].distance_to(way[i + 1]) * 0.25, TRIM)
			next.append(way[i] + trim)
			next.append(way[i + 1] - trim)
		next.append(way[way.size() - 1])
		way = next
	return way


func _place_pairs(way: PackedVector2Array, through: Array) -> void:
	var curve := Curve2D.new()
	for at in way:
		curve.add_point(at - way[0])
	var length := curve.get_baked_length()
	var stops := [0.0]
	for at: Vector2 in through:
		stops.append(curve.get_closest_offset(at - way[0]))
	stops.append(length)
	pairs.clear()
	keys.clear()
	for leg in stops.size() - 1:
		var run: float = stops[leg + 1] - stops[leg]
		var count := maxi(ceili(run / SPACING), 1)
		for i in count + (1 if leg == stops.size() - 2 else 0):
			var along: float = stops[leg] + run * i / count
			var back := curve.sample_baked(maxf(along - 20.0, 0.0))
			var ahead := curve.sample_baked(minf(along + 20.0, length))
			pairs.append(Transform2D(back.angle_to_point(ahead), way[0] + curve.sample_baked(along)))
			keys.append(leg * LEG + i)


static func glow(i: int, clock: float) -> float:
	return maxf(DIM, 1.0 - fposmod(clock * RUN_SPEED - i, RUN_EVERY) * TAIL)


func nearest(at: Vector2) -> int:
	var best := -1
	var reach := SEEN_AT
	for i in pairs.size():
		var away := pairs[i].origin.distance_to(at)
		if away <= reach:
			reach = away
			best = i
	return best


func _layer_alpha() -> float:
	var depth := 0.0
	for node in get_tree().get_nodes_in_group(&"planet_descents"):
		depth = maxf(depth, (node as PlanetDescent).depth)
	return 1.0 if depth <= 0.0 else pow(1.0 - depth, PlanetDescent.DEEP_FADE)


func is_seen(i: int) -> bool:
	var gs := GameState.of(self)
	return gs != null and i < keys.size() and gs.progress.holds(Progress.BUOYS_SEEN, str(keys[i]))


func _note_seen() -> void:
	var gs := GameState.of(self)
	var ship := get_tree().get_first_node_in_group(&"ship") as Node2D
	if gs == null or ship == null or modulate.a < 0.5 or (ship.has_method("is_aboard") and ship.call("is_aboard")):
		return
	var i := nearest(ship.global_position)
	if i >= 0:
		gs.progress.mark(Progress.BUOYS_SEEN, str(keys[i]))


func _draw() -> void:
	for i in pairs.size():
		var lit := glow(i, _clock)
		var across := pairs[i].y * LANE_HALF
		_lamp(pairs[i].origin - across, _square(), Colors.RUST_RED, lit)
		_lamp(pairs[i].origin + across, _triangle(), Colors.SIGNAL_GREEN, lit)


func _lamp(at: Vector2, shape: PackedVector2Array, color: Color, lit: float) -> void:
	# This far from the origin a shape this small loses its corners if drawn in world coordinates
	draw_set_transform(at)
	draw_circle(Vector2.ZERO, SIZE * 4.0, Color(color, 0.07 * lit))
	draw_circle(Vector2.ZERO, SIZE * 2.2, Color(color, 0.16 * lit))
	draw_colored_polygon(shape, Color(color, lerpf(0.3, 1.0, lit)))


static func _square() -> PackedVector2Array:
	return PackedVector2Array([Vector2(-SIZE, -SIZE), Vector2(SIZE, -SIZE), Vector2(SIZE, SIZE), Vector2(-SIZE, SIZE)])


static func _triangle() -> PackedVector2Array:
	return PackedVector2Array([Vector2(0.0, -SIZE * 1.25), Vector2(SIZE * 1.25, SIZE), Vector2(-SIZE * 1.25, SIZE)])
