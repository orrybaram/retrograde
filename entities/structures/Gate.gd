extends RigidBody2D
class_name Gate

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")
const MSG_IDENTIFIED = preload("res://entities/Robot/radio/messages/gate_identified.tres")

const RADIUS := 230.0
const SEGMENTS := 9
const MOUTH_ANGLE := deg_to_rad(50.0)
const RING_WIDTH := 60.0
const KEYSTONE := SEGMENTS / 2
const KEYSTONE_WIDE := 1.5
const KEYSTONE_PROUD := 13.0
const BLOCK_GAP := 8.0
const GLYPH_SPACING := 17.0
const GLYPH_HEIGHT := Vector2(10.0, 14.0)
const READ_TAIL := 0.26
const BERTH_HALF := 44.0
const DOCK_DISTANCE := 60.0
const POWER_UP_TIME := 1.6

const MODULE_COUNT := 5

@export var power_cost: int = 600

@export var is_core: bool = false

@export var broken := false

@export var orbital_distance: float = 10000.0
@export var period_days: int = 0
@export var retrograde: bool = false
@export_range(0, 360) var initial_angle_degrees: float = 0.0
var initial_angle: float:
	get: return deg_to_rad(initial_angle_degrees)
@export var enable_orbiting: bool = true

@export var geosync_with: NodePath

var parent_planet: Planet = null
var minimap_target: GateMinimapTarget = null

var _orbital_motion = null
var _blocks: Array[PackedVector2Array] = []
var _bounds: Array = []
var _script_lines: Array = []
var _sigil := PackedVector2Array()
var _clock := 0.0
var _redraw_in := 0.0
var _seen: VisibleOnScreenNotifier2D = null
const DORMANT_REDRAW := 0.1
var _glow := 0.0
var _ship: Node2D = null
var _holes: Dictionary = {}
var _holes_key := ""
var _cutters: Array[PackedVector2Array] = []
var _cut_blocks: Array = []
var _cut_channel: Array[PackedVector2Array] = []
var rock: GateRock = null

var orbital_angle: float:
	get:
		return _orbital_motion.orbital_angle if _orbital_motion else 0.0

func _ready() -> void:
	add_to_group("gates")
	add_to_group("dockable")

	var parent := get_parent()
	if parent is Planet:
		parent_planet = parent as Planet
		lock_rotation = true
		_setup_orbital_motion(parent_planet)

	_cut_the_stone()
	_place_the_berth()
	_seen = VisibleOnScreenNotifier2D.new()
	var reach := RADIUS + RING_WIDTH
	_seen.rect = Rect2(-reach, -reach, reach * 2.0, reach * 2.0)
	_seen.screen_entered.connect(queue_redraw)
	add_child(_seen)
	if broken:
		_make_holes()
		_place_the_rock()
		EventBus.planets_restored.connect(_check_stones)
		EventBus.planets_restored.connect(ensure_floater)
		EventBus.planets_restored.connect(ensure_stone_2)
		_check_stones.call_deferred()
		_recut_holes()

	if is_powered():
		_glow = 1.0

	_register_with_minimap.call_deferred()

func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.attach(self)
	_orbital_motion.read_exports(self)
	_orbital_motion.initialize(body)
	_orbital_motion.lock_to.call_deferred(geosync_with)

func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		minimap_target = GateMinimapTarget.new(self)
		minimap.register_target(minimap_target)

func _exit_tree() -> void:
	if minimap_target:
		var minimap := Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(minimap_target)
		minimap_target = null

func _place_the_berth() -> void:
	var berth := get_node_or_null("Berth") as CollisionShape2D
	if berth:
		berth.position = Vector2(0, RADIUS)


func readout_rows() -> Array[ReadoutRow]:
	return [ReadoutRow.make(Loc.t(&"READOUT_STATE"), Loc.t(&"READOUT_POWERED") if is_powered() else Loc.t(&"READOUT_DORMANT")),
		ReadoutRow.make(Loc.t(&"READOUT_MODULE"), Loc.t(&"READOUT_ONLINE") if is_powered() else Loc.t(&"READOUT_OFFLINE"))]

func readout_bounds() -> Rect2:
	var r := RADIUS * global_scale.x
	return Rect2(global_position - Vector2(r, r), Vector2(r, r) * 2.0)

func save_key() -> String:
	return parent_planet.save_key() if parent_planet else ""

func is_powered() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.POWERED_GATES, save_key())

func is_identified() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.IDENTIFIED_GATES, save_key())

func identify() -> bool:
	var gs := GameState.of(self)
	if gs == null or not gs.progress.mark(Progress.IDENTIFIED_GATES, save_key()):
		return false
	EventBus.radio_message_requested.emit(MSG_IDENTIFIED)
	EventBus.gate_identified.emit(self)
	return true

func identify_if_near(ship_position: Vector2) -> bool:
	if is_identified() or not Identifiable.in_range(ship_position, global_position):
		return false
	return identify()

func can_afford(gs: GameState) -> bool:
	return gs != null and gs.stores >= power_cost

func modules_ready(gs: GameState) -> bool:
	return gs != null and gs.titan_influence() >= MODULE_COUNT

func offers_transit() -> bool:
	return not is_core

func power(gs: GameState) -> bool:
	if is_core or broken:
		return false
	var key := save_key()
	if gs == null or key == "" or gs.progress.holds(Progress.POWERED_GATES, key) or not can_afford(gs):
		return false
	gs.stores -= power_cost
	gs.progress.mark(Progress.POWERED_GATES, key)
	_glow = 0.0
	return true


func _make_holes() -> void:
	for id in GateChunks.COUNT:
		var hole := GateHole.new()
		hole.name = "Hole%d" % id
		hole.chunk_id = id
		hole.transform = GateChunks.seated(id)
		add_child(hole)
		_holes[id] = hole

func is_chunk_fitted(id: int) -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.FITTED_STONES, str(id))

func fitted_count() -> int:
	var n := 0
	for id in GateChunks.COUNT:
		if is_chunk_fitted(id):
			n += 1
	return n

func unfitted_chunks() -> Array[int]:
	var out: Array[int] = []
	if not broken:
		return out
	for id in GateChunks.COUNT:
		if not is_chunk_fitted(id):
			out.append(id)
	return out

func chunk_pose(id: int) -> Transform2D:
	return global_transform * GateChunks.seated(id)

func hole_for(id: int) -> GateHole:
	return _holes.get(id) as GateHole

const LOOSE_GAP := 60.0
const LOOSE_TURN := 0.25
const FLOATER_SPIN := 0.04

func loose_pose(id: int) -> Transform2D:
	var seated := GateChunks.seated(id)
	var depth := Freight.bounds(GateChunks.outline(id)).size.x
	var out := Vector2.from_angle(GateChunks.mid(id))
	return Transform2D(seated.get_rotation() + LOOSE_TURN, seated.origin + out * (depth * 0.5 + LOOSE_GAP))

func find_chunk(id: int) -> ScrapBlock:
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == id and not block.is_queued_for_deletion():
			return block
	return null

func _world() -> Node:
	var ship := get_tree().get_first_node_in_group("ship")
	if ship:
		return ship.get_parent()
	return parent_planet.get_parent() if parent_planet and parent_planet.get_parent() else get_parent()

func spawn_loose_chunk(id: int) -> ScrapBlock:
	var block := ScrapBlock.make_chunk(id)
	_world().add_child(block)
	block.global_transform = global_transform * loose_pose(id)
	return block

func ensure_floater() -> void:
	if not broken or not is_inside_tree() or GameState.of(self) == null:
		return
	for id in GateChunks.COUNT:
		if is_chunk_fitted(id):
			var stale := find_chunk(id)
			while stale:
				var carrier := stale.get_parent()
				if carrier and carrier.has_method("discard_freight"):
					carrier.call("discard_freight")
				stale.remove_from_group("freight")
				stale.queue_free()
				stale = find_chunk(id)
	var floater_id := GateChunks.FLOATER
	if is_chunk_fitted(floater_id):
		return
	var piece := find_chunk(floater_id)
	var pose := loose_pose(floater_id)
	if piece == null:
		piece = spawn_loose_chunk(floater_id)
		piece.lodge_in(self, pose.origin)
	elif piece.lodged:
		piece.lodge_in(self, piece.lodged_offset)
	if piece.lodged:
		piece.lodged_spin = FLOATER_SPIN
		ChunkDust.shed(self, piece)

func _place_the_rock() -> void:
	rock = GateRock.new()
	rock.name = "Rock"
	rock.chart_key = "asteroid_" + save_key()
	rock.position = GateRock.home()
	add_child(rock)
	var trail := StoneTrail.new()
	trail.name = "StoneTrail"
	trail.lay_toward(rock.position, GateRock.RADIUS)
	add_child(trail)

func ensure_stone_2() -> void:
	var id := GateChunks.STONE_2
	if not broken or rock == null or not is_inside_tree() or GameState.of(self) == null:
		return
	rock.clear_old_plating()
	if is_chunk_fitted(id):
		return
	var piece := find_chunk(id)
	if piece == null:
		piece = ScrapBlock.make_chunk(id)
		_world().add_child(piece)
		piece.buried = true
	if piece.is_buried():
		rock.bury(piece)

func chunk_home(id: int) -> void:
	var was_powered := is_powered()
	_check_stones()
	EventBus.stone_fitted.emit(id, is_powered() and not was_powered)

func _check_stones() -> void:
	var gs := GameState.of(self)
	if not broken or gs == null or save_key() == "":
		return
	_settle_old_save(gs)
	if fitted_count() < GateChunks.COUNT:
		return
	for id in _holes:
		if (_holes[id] as GateHole).is_seating():
			return
	if not gs.progress.mark(Progress.POWERED_GATES, save_key()):
		return
	_glow = 0.0
	for line in CrewLines.GATE_POWERED:
		RobotRadio.crew(line[0], line[1])

func _settle_old_save(gs: GameState) -> void:
	if gs.progress.holds(Progress.POWERED_GATES, save_key()):
		for id in GateChunks.COUNT:
			gs.progress.mark(Progress.FITTED_STONES, str(id))
		return
	if gs.progress.flagged(Progress.TALLOW_DONE) and not is_chunk_fitted(GateChunks.STONE_1) and find_chunk(GateChunks.STONE_1) == null:
		gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))

func _open_holes_key() -> String:
	var key := ""
	for id in GateChunks.COUNT:
		var hole := _holes.get(id) as GateHole
		if not is_chunk_fitted(id) or (hole and hole.is_seating()):
			key += str(id)
	return key

func _recut_holes() -> void:
	var key := _open_holes_key() if broken else ""
	if key == _holes_key and not _cut_blocks.is_empty():
		return
	_holes_key = key
	_cutters.clear()
	for c in key:
		_cutters.append(_cutter(int(c)))
	_cut_blocks.clear()
	for i in SEGMENTS:
		_cut_blocks.append(_cut_all([_blocks[i]]))
	_cut_channel.assign(_cut_all([_channel_polygon()]))
	for lines in _script_lines:
		for rune in lines:
			var pts: PackedVector2Array = rune["lines"]
			rune["cut"] = _in_hole((pts[0] + pts[1]) * 0.5)

func _cutter(id: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in GateChunks.gate_polygon(id):
		var r := p.length()
		var at := p
		if r >= RADIUS + RING_WIDTH / 2.0 - 4.0:
			at = p.normalized() * (r + 30.0)
		elif r <= RADIUS - RING_WIDTH / 2.0 + 4.0:
			at = p.normalized() * (r - 30.0)
		out.append(at)
	return out

func _cut_all(polys: Array) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	pieces.assign(polys)
	for cutter in _cutters:
		var next: Array[PackedVector2Array] = []
		for piece in pieces:
			for left in Geometry2D.clip_polygons(piece, cutter):
				if not Geometry2D.is_polygon_clockwise(left) and Polygons.unsigned_area(left) >= MIN_PIECE_AREA:
					next.append(left)
		pieces = next
	return pieces

const MIN_PIECE_AREA := 60.0

func _in_hole(at: Vector2) -> bool:
	for cutter in _cutters:
		if Geometry2D.is_point_in_polygon(at, cutter):
			return true
	return false

func _channel_polygon() -> PackedVector2Array:
	var half := (RING_WIDTH - 16.0) / 2.0
	var pts := PackedVector2Array()
	var steps := 160
	for s in steps + 1:
		pts.append(_polar(_arc_start() + _arc_span() * s / steps, RADIUS + half))
	for s in range(steps, -1, -1):
		pts.append(_polar(_arc_start() + _arc_span() * s / steps, RADIUS - half))
	return pts


func get_dock_position() -> Vector2:
	return to_global(Vector2(0, RADIUS))

func get_dock_rotation() -> float:
	return global_rotation

func get_dock_distance() -> float:
	return DOCK_DISTANCE

func get_dock_velocity() -> Vector2:
	return linear_velocity

func accepts_docking() -> bool:
	return true

func get_dock_transform() -> Transform2D:
	return Transform2D(global_rotation, get_dock_position())


func _process(delta: float) -> void:
	_clock += delta
	if is_powered():
		_glow = minf(_glow + delta / POWER_UP_TIME, 1.0)
	else:
		_glow = 0.0
	_watch_for_the_ship()
	if broken:
		_recut_holes()
	_redraw_in -= delta
	if _seen.is_on_screen() and (_glow > 0.0 or _redraw_in <= 0.0):
		_redraw_in = DORMANT_REDRAW
		queue_redraw()

func _watch_for_the_ship() -> void:
	if is_identified():
		return
	if not is_instance_valid(_ship):
		_ship = get_tree().get_first_node_in_group("ship") as Node2D
	if is_instance_valid(_ship):
		identify_if_near(_ship.global_position)

func _draw() -> void:
	var stone := _stone()
	var channel := Colors.SPACE_BG.lerp(Colors.TITAN, _glow * 0.6)
	if _cutters.is_empty():
		draw_arc(Vector2.ZERO, RADIUS, _arc_start(), _arc_start() + _arc_span(), 160,
			channel, RING_WIDTH - 16.0, true)
	else:
		for piece in _cut_channel:
			draw_colored_polygon(piece, channel)

	for i in SEGMENTS:
		_draw_block(i, stone)
	if broken:
		_draw_fitted(stone)
	for i in SEGMENTS:
		_draw_script(i)

	_draw_halo()
	_draw_sigil(stone)
	_draw_berth(stone)


# Never draw from the RNG autoload here.
func _cut_the_stone() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash("gate:" + save_key())

	var gap := BLOCK_GAP / RADIUS
	var total := float(SEGMENTS - 1) + KEYSTONE_WIDE
	var cursor := _arc_start()
	for i in SEGMENTS:
		var arc: float = _arc_span() * (KEYSTONE_WIDE if i == KEYSTONE else 1.0) / total
		var from := cursor
		var to := cursor + arc - gap
		cursor += arc
		_bounds.append({"from": from, "to": to, "mid": (from + to) / 2.0})
		_blocks.append(_cut_block(r, from, to, i == KEYSTONE))
		_script_lines.append(_carve_script(r, from, to, i == KEYSTONE))

	var mid: float = _bounds[KEYSTONE]["mid"]
	var strokes := _rune(r, 28.0)
	strokes.append(PackedVector2Array([Vector2(-10, 15), Vector2(10, 15)]))
	strokes.append(PackedVector2Array([Vector2(-7, -16), Vector2(7, -16)]))
	_sigil = _lay_flat(strokes, mid, RADIUS + 3.0)

func _cut_block(r: RandomNumberGenerator, from: float, to: float, key: bool) -> PackedVector2Array:
	var proud: float = KEYSTONE_PROUD if key else 0.0
	var outer := RADIUS + RING_WIDTH / 2.0 + proud
	var inner := RADIUS - RING_WIDTH / 2.0 - proud * 0.35
	var out_wander := _wander(r, 6.0)
	var in_wander := _wander(r, 4.0)
	var pts := PackedVector2Array()
	var steps := 10
	for s in steps + 1:
		var t := float(s) / steps
		pts.append(_polar(lerpf(from, to, t), outer + _wander_at(out_wander, t)))
	for s in range(steps, -1, -1):
		var t := float(s) / steps
		pts.append(_polar(lerpf(from, to, t), inner + _wander_at(in_wander, t)))
	return pts

func _carve_script(r: RandomNumberGenerator, from: float, to: float, key: bool) -> Array:
	var band := RADIUS - RING_WIDTH / 2.0 + 16.0
	var count := int((to - from) * RADIUS / GLYPH_SPACING)
	var out: Array = []
	for g in count:
		var a: float = lerpf(from, to, (float(g) + 0.5) / count)
		var height := r.randf_range(GLYPH_HEIGHT.x, GLYPH_HEIGHT.y) * (1.15 if key else 1.0)
		out.append({
			"t": (a - _arc_start()) / _arc_span(),
			"key": key,
			"lines": _lay_flat(_rune(r, height), a, band),
		})
	return out

func _rune(r: RandomNumberGenerator, height: float) -> Array:
	var strokes: Array = []
	strokes.append(PackedVector2Array([Vector2(0, -height / 2.0), Vector2(0, height / 2.0)]))
	for i in r.randi_range(1, 3):
		var y := r.randf_range(-height / 2.0 + 1.0, height / 2.0 - 1.0)
		var w := height * r.randf_range(0.28, 0.5) * (1.0 if r.randf() < 0.5 else -1.0)
		strokes.append(PackedVector2Array([Vector2(0, y), Vector2(w, y + r.randf_range(-2.5, 2.5))]))
	if r.randf() < 0.4:
		strokes.append(PackedVector2Array([
			Vector2(-height * 0.3, -height / 2.0 - 1.5),
			Vector2(height * 0.3, -height / 2.0 - 1.5)]))
	return strokes

func _lay_flat(strokes: Array, angle: float, radius: float) -> PackedVector2Array:
	var at := _polar(angle, radius)
	var out := PackedVector2Array()
	for stroke in strokes:
		out.append(at + (stroke[0] as Vector2).rotated(angle + PI / 2.0))
		out.append(at + (stroke[1] as Vector2).rotated(angle + PI / 2.0))
	return out

func _wander(r: RandomNumberGenerator, amplitude: float) -> Array:
	var out: Array = []
	for i in 3:
		out.append({
			"a": amplitude * r.randf_range(0.35, 1.0) / (i + 1.0),
			"f": (i + 1) * r.randf_range(1.6, 3.4),
			"p": r.randf() * TAU,
		})
	return out

func _wander_at(w: Array, t: float) -> float:
	var v := 0.0
	for h in w:
		v += h["a"] * sin(h["f"] * t * TAU + h["p"])
	return v

static func _polar(angle: float, radius: float) -> Vector2:
	return Vector2(cos(angle), sin(angle)) * radius

func _arc_span() -> float:
	return TAU - MOUTH_ANGLE

func _arc_start() -> float:
	return PI / 2.0 + MOUTH_ANGLE / 2.0

func _stone() -> Color:
	return Colors.HULL_MID.darkened(0.18).lerp(
		Colors.HULL_MID.darkened(0.12).lerp(Colors.TITAN, 0.18), _glow)


func _draw_block(i: int, stone: Color) -> void:
	var b: Dictionary = _bounds[i]
	var from: float = b["from"]
	var to: float = b["to"]
	var key := i == KEYSTONE
	var proud: float = KEYSTONE_PROUD if key else 0.0

	if _cutters.is_empty():
		draw_colored_polygon(_blocks[i], stone.lightened(0.07) if key else stone)
		draw_polyline(_blocks[i], stone.darkened(0.55), 2.4, true)
	else:
		for piece: PackedVector2Array in _cut_blocks[i]:
			draw_colored_polygon(piece, stone.lightened(0.07) if key else stone)
			var edge := piece.duplicate()
			edge.append(piece[0])
			draw_polyline(edge, stone.darkened(0.55), 2.4, true)
	_draw_arc_cut(RADIUS + RING_WIDTH / 2.0 + proud - 4.0, from, to, stone.darkened(0.42), 8.0)
	_draw_arc_cut(RADIUS - RING_WIDTH / 2.0 + 5.0, from, to, stone.lightened(0.14 if key else 0.1), 3.5)
	for a in [from, to]:
		if _in_hole(_polar(a, RADIUS)):
			continue
		draw_line(_polar(a, RADIUS - RING_WIDTH / 2.0 - proud * 0.35),
			_polar(a, RADIUS + RING_WIDTH / 2.0 + proud), stone.darkened(0.5), 3.5)

func _draw_arc_cut(radius: float, from: float, to: float, color: Color, width: float) -> void:
	if _cutters.is_empty():
		draw_arc(Vector2.ZERO, radius, from, to, 48, color, width, true)
		return
	var run := PackedVector2Array()
	for s in 49:
		var at := _polar(lerpf(from, to, s / 48.0), radius)
		if _in_hole(at):
			if run.size() >= 2:
				draw_polyline(run, color, width, true)
			run.clear()
		else:
			run.append(at)
	if run.size() >= 2:
		draw_polyline(run, color, width, true)

func _draw_fitted(stone: Color) -> void:
	for id in GateChunks.COUNT:
		if str(id) in _holes_key or not is_chunk_fitted(id):
			continue
		var poly := GateChunks.gate_polygon(id)
		draw_colored_polygon(poly, stone)
		var crack := poly.duplicate()
		crack.append(poly[0])
		draw_polyline(crack, Color(stone.darkened(0.6), 0.5).lerp(Color(Colors.TITAN, 0.5), _glow), 1.2, true)

func _draw_script(i: int) -> void:
	var head := fmod(_clock * 0.16, 1.0)
	for rune in _script_lines[i]:
		if rune.get("cut", false):
			continue
		var behind: float = fposmod(head - rune["t"], 1.0)
		var read: float = clampf(1.0 - behind / READ_TAIL, 0.0, 1.0)
		var carve := Color(Colors.PRIMARY, 0.1 if rune["key"] else 0.07)
		var color := carve.lerp(Color(Colors.TITAN, 0.3 + 0.7 * read), _glow)
		var width := 1.3 + _glow * read * 1.2
		var lines: PackedVector2Array = rune["lines"]
		var j := 0
		while j + 1 < lines.size():
			draw_line(lines[j], lines[j + 1], color, width)
			j += 2

func _draw_sigil(stone: Color) -> void:
	var mid: float = _bounds[KEYSTONE]["mid"]
	var at := _polar(mid, RADIUS + 3.0)
	var breath := 0.75 + 0.25 * sin(_clock * 1.2)
	if _glow > 0.0:
		draw_circle(at, 28.0, Color(Colors.TITAN, _glow * 0.16 * breath))
		draw_circle(at, 15.0, Color(Colors.TITAN, _glow * 0.2 * breath))
	var color := Color(Colors.PRIMARY, 0.16 * breath).lerp(
		Color(Colors.TITAN, 0.55 + 0.45 * breath), _glow)
	var j := 0
	while j + 1 < _sigil.size():
		draw_line(_sigil[j], _sigil[j + 1], color, 2.2 + _glow * 1.0)
		j += 2
	var b: Dictionary = _bounds[KEYSTONE]
	var inset := 9.0 / RADIUS
	for edge in [b["from"] + inset, b["to"] - inset]:
		draw_line(_polar(edge, RADIUS - 20.0), _polar(edge, RADIUS + 26.0),
			stone.darkened(0.45), 2.0)

func _draw_halo() -> void:
	if _glow <= 0.0:
		return
	for i in 3:
		draw_arc(Vector2.ZERO, RADIUS + RING_WIDTH / 2.0 + i * 7.0,
			_arc_start(), _arc_start() + _arc_span(), 128,
			Color(Colors.TITAN, _glow * 0.22 / (i + 1.0)), 5.0, true)

func _draw_berth(stone: Color) -> void:
	for horn in [_bounds[0]["from"], _bounds[SEGMENTS - 1]["to"]]:
		var side := signf(cos(horn))
		var brace := PackedVector2Array([
			Vector2(side * (BERTH_HALF - 4), RADIUS - 6),
			_polar(horn, RADIUS - 6.0),
			_polar(horn, RADIUS + 18.0),
			Vector2(side * (BERTH_HALF - 4), RADIUS + 12),
		])
		draw_colored_polygon(brace, stone.darkened(0.3))
		draw_polyline(brace, stone.darkened(0.55), 2.0, true)
	var slab := PackedVector2Array([
		Vector2(-BERTH_HALF - 10, RADIUS - 8), Vector2(BERTH_HALF + 9, RADIUS - 9),
		Vector2(BERTH_HALF + 12, RADIUS + 8), Vector2(-BERTH_HALF - 13, RADIUS + 7),
	])
	draw_colored_polygon(slab, stone.lightened(0.05))
	draw_polyline(slab, stone.darkened(0.55), 2.4, true)
	draw_line(Vector2(-BERTH_HALF, RADIUS - 4), Vector2(BERTH_HALF, RADIUS - 4),
		Color(Colors.PRIMARY, 0.12).lerp(Color(Colors.TITAN, 0.8), _glow), 2.0)
