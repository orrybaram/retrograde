extends Node2D
class_name OreDeposit

const REACH := 150.0
const HITS := 3
const RICH_HITS := 5
const DEPTH_MIN := 22.0
const DEPTH_MAX := 110.0
const CLUSTER := 70.0
const CHUNK_MIN := 8.0
const CHUNK_MAX := 17.0
const CHUNK_COUNT := Vector2i(2, 4)
const RICH_CHUNK_COUNT := Vector2i(4, 6)
const CHUNK_VERTS := 9
const CHUNK_JAG := 0.38
const CHUNK_SKEW := 0.55
const CLEAVES := 2
const CROWN := 0.4
const FLECKS := Vector2i(1, 3)
const FLECK_RADIUS := 1.2
const CRUST_BLEND := 0.55
const CRUST_SHADE := 0.55
const CRUST_RIM_SHADE := 0.25
const CRUST_FACET_TINT := 0.1
const FILL_ALPHA := 0.88
const CROWN_ALPHA := 0.5
const EDGE_ALPHA := 0.9
const FACET_ALPHA := 0.45
const FLECK_ALPHA := 0.6
const LINE_WIDTH := 1.5
const REVEAL_TIME := 0.9
const CRUMBLE_TIME := 0.45
const CRUMBLE_SHRINK := 0.65
const SHARDS := Vector2i(6, 10)
const SHARD_VERTS := 4
const SHARD_SIZE := Vector2(1.6, 4.2)
const SHARD_SPEED := Vector2(45.0, 130.0)
const SHARD_SPIN := 7.0
const SHARD_LIFE := Vector2(0.45, 0.85)
const SHARD_GRAVITY := 190.0
const PUFFS := 4
const PUFF_LIFE := Vector2(0.35, 0.6)
const PUFF_GROW := Vector2(14.0, 30.0)
const PUFF_ALPHA := 0.3
const PING_RADIUS := 170.0
const REGROW_DAYS := 1
const RICH_REGROW_DAYS := 2

signal harvest_hit(grade: HarvestTiming.Grade, drops: Array[String], final: bool)

@export_range(0.0, 360.0) var angle_degrees: float = 0.0
@export var rich: bool = false
@export var ore_index: int = 0

var planet: Planet = null
var minimap_target: OreMinimapTarget = null
var timing: HarvestTiming = null
var hits_left := HITS
var rng: RandomNumberGenerator = null

var _chunks: Array[Dictionary] = []
var _revealed := false
var _reveal_time := 0.0
var _harvesting := false
var _dug := 0.0
var _dug_shown := 0.0
var _tracking: OreTrackingTarget = null
var _gs: GameState = null
var _was_spent := false
var _shards: Array[Dictionary] = []
var _puffs: Array[Dictionary] = []
var _shattered := 0
var _debris_rng := RandomNumberGenerator.new()
var _crust := Color(0, 0, 0, 0)
var _rock := Colors.ORE_ROCK
var _rock_edge := Colors.ORE_ROCK_EDGE
var _rock_facet := Colors.ORE_ROCK_FACET

func _ready() -> void:
	add_to_group("ore_deposits")
	if not rng:
		rng = RNG.rng
	planet = get_parent() as Planet
	z_index = 1
	if planet:
		var normal_angle := deg_to_rad(angle_degrees)
		position = Vector2.from_angle(normal_angle) * surface_radius()
		rotation = normal_angle
		_chunks = shape_chunks(rich, hash(ore_id()))
		_debris_rng.seed = hash(ore_id() + "#debris")
	EventBus.planet_scanned.connect(_on_planet_scanned)
	EventBus.planets_restored.connect(refresh)
	EventBus.ship_respawned.connect(refresh)
	refresh()
	_register_with_minimap.call_deferred()

func _exit_tree() -> void:
	if minimap_target:
		var minimap := Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(minimap_target)
		minimap_target = null

static func shape_chunks(is_rich: bool, seed_value: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var span := RICH_CHUNK_COUNT if is_rich else CHUNK_COUNT
	var centre := Vector2(-(DEPTH_MIN + DEPTH_MAX) / 2.0, 0.0)
	var chunks: Array[Dictionary] = []
	for i in rng.randi_range(span.x, span.y):
		var at := centre + Vector2.from_angle(rng.randf() * TAU) * (sqrt(rng.randf()) * CLUSTER)
		var jag := PackedFloat32Array()
		for v in CHUNK_VERTS:
			jag.append(rng.randf_range(1.0 - CHUNK_JAG, 1.0 + CHUNK_JAG))
		var flecks: Array[Vector2] = []
		for f in rng.randi_range(FLECKS.x, FLECKS.y):
			flecks.append(Vector2.from_angle(rng.randf() * TAU) * (sqrt(rng.randf()) * 0.55))
		chunks.append({
			"pos": Vector2(-clampf(-at.x, DEPTH_MIN, DEPTH_MAX), at.y),
			"size": rng.randf_range(CHUNK_MIN, CHUNK_MAX) * (1.15 if is_rich else 1.0),
			"turn": rng.randf() * TAU,
			"jag": jag,
			"cleave": rng.randi_range(0, CHUNK_VERTS - 1),
			"flecks": flecks,
		})
	chunks.sort_custom(func(a, b): return a["pos"].x > b["pos"].x)
	return chunks

func ore_id() -> String:
	return "%s#%d" % [planet.save_key(), ore_index]

func surface_radius() -> float:
	return planet.radius * planet.collision_radius_ratio

func normal() -> Vector2:
	return Vector2.from_angle(global_rotation)

func reach_angle() -> float:
	return REACH / surface_radius()

func velocity() -> Vector2:
	return planet.linear_velocity if planet else Vector2.ZERO

func is_revealed() -> bool:
	return _revealed

func regrow_days() -> int:
	return RICH_REGROW_DAYS if rich else REGROW_DAYS

func regrow_left() -> int:
	var gs := _game_state()
	return gs.ore_regrow_left(ore_id()) if gs else 0

func is_spent() -> bool:
	return regrow_left() > 0

func max_hits() -> int:
	return RICH_HITS if rich else HITS

func harvest_timing() -> HarvestTiming:
	return timing

func is_harvesting() -> bool:
	return _harvesting

func harvest_spent() -> bool:
	return is_spent()

func tick_harvest(delta: float, holding: bool) -> void:
	if is_spent():
		_harvesting = false
		return
	if holding:
		if not timing:
			timing = HarvestTiming.new(null, rich)
		_harvesting = true
		if timing.hold(delta) == HarvestTiming.Grade.OVERLOAD:
			_hit(HarvestTiming.Grade.OVERLOAD)
		return
	if not _harvesting:
		if timing:
			timing.decay(delta)
		return
	_harvesting = false
	var grade := timing.release()
	if grade != HarvestTiming.Grade.EARLY:
		_hit(grade)

func abort_harvest() -> void:
	_harvesting = false

func drops_for_hit(grade: HarvestTiming.Grade, final: bool) -> Array[String]:
	return GemData.ore_drops(grade, final, rich, rng if rng else RNG.rng)

func _hit(grade: HarvestTiming.Grade) -> void:
	_harvesting = false
	hits_left -= 1
	var final := hits_left <= 0
	var drops := drops_for_hit(grade, final)
	timing = null if final else HarvestTiming.new(null, rich)
	if final:
		spend()
	_sync_dug()
	harvest_hit.emit(grade, drops, final)

func harvest_share() -> float:
	if is_spent():
		return 1.0
	var progress := timing.progress if _harvesting and timing else 0.0
	return clampf((float(max_hits() - hits_left) + progress) / float(max_hits()), 0.0, 1.0)

func _sync_dug() -> void:
	set_dug(harvest_share())

func _reset_harvest() -> void:
	timing = null
	_harvesting = false
	hits_left = max_hits()

func remaining() -> float:
	return 1.0 - _dug_shown

func debris_count() -> int:
	return _shards.size() + _puffs.size()

func set_dug(share: float) -> void:
	var dug := maxf(_dug, clampf(share, 0.0, 1.0))
	if dug != _dug:
		_dug = dug
		queue_redraw()

func spend() -> void:
	var gs := _game_state()
	if not gs:
		return
	gs.spend_ore(ore_id(), regrow_days())
	_was_spent = true
	timing = null
	_harvesting = false
	set_dug(1.0)

func tracking_target() -> OreTrackingTarget:
	if not _tracking:
		_tracking = OreTrackingTarget.new(self)
	return _tracking

func refresh() -> void:
	_set_revealed(planet != null and planet.is_scanned(), false)

func _game_state() -> GameState:
	if not is_instance_valid(_gs) and is_inside_tree():
		_gs = get_tree().get_first_node_in_group("game_state") as GameState
	return _gs if is_instance_valid(_gs) else null

func _on_planet_scanned(scanned: Planet) -> void:
	if scanned == planet:
		_set_revealed(true, true)

func _set_revealed(value: bool, animate: bool) -> void:
	_revealed = value
	_was_spent = is_spent()
	_dug = 1.0 if _was_spent else 0.0
	_dug_shown = _dug
	_shattered = _chunks.size() if _was_spent else 0
	_reset_harvest()
	_shards.clear()
	_puffs.clear()
	_reveal_time = 0.0 if animate else REVEAL_TIME
	_update_visibility()
	queue_redraw()

func _update_visibility() -> void:
	visible = _revealed and (_dug_shown < 1.0 or not _shards.is_empty() or not _puffs.is_empty())

func _process(delta: float) -> void:
	if not _revealed:
		return
	var spent := is_spent()
	if _was_spent and not spent:
		_reveal_time = 0.0
		_dug = 0.0
		_dug_shown = 0.0
		_shattered = 0
		_reset_harvest()
	elif spent:
		_dug = 1.0
	else:
		_sync_dug()
	_was_spent = spent
	_reveal_time += delta
	_dug_shown = move_toward(_dug_shown, _dug, delta / CRUMBLE_TIME)
	_shatter_broken_chunks()
	_advance_debris(delta)
	_update_visibility()
	queue_redraw()

func _shatter_broken_chunks() -> void:
	var step := 1.0 / float(maxi(_chunks.size(), 1))
	while _shattered < _chunks.size() and _dug_shown > float(_shattered) * step:
		_shatter(_chunks[_shattered])
		_shattered += 1

func _shatter(chunk: Dictionary) -> void:
	var rng := _debris_rng
	var at: Vector2 = chunk["pos"]
	var size: float = chunk["size"]
	for i in rng.randi_range(SHARDS.x, SHARDS.y):
		var jag := PackedFloat32Array()
		for v in SHARD_VERTS:
			jag.append(rng.randf_range(1.0 - CHUNK_JAG, 1.0 + CHUNK_JAG))
		var out := Vector2(rng.randf_range(0.4, 1.0), rng.randf_range(-0.75, 0.75)).normalized()
		_shards.append({
			"pos": at + Vector2.from_angle(rng.randf() * TAU) * size * 0.5,
			"vel": out * rng.randf_range(SHARD_SPEED.x, SHARD_SPEED.y),
			"turn": rng.randf() * TAU,
			"spin": rng.randf_range(-SHARD_SPIN, SHARD_SPIN),
			"size": rng.randf_range(SHARD_SIZE.x, SHARD_SIZE.y) * (0.6 + size / CHUNK_MAX),
			"jag": jag,
			"life": rng.randf_range(SHARD_LIFE.x, SHARD_LIFE.y),
			"age": 0.0,
		})
	for i in PUFFS:
		_puffs.append({
			"pos": at + Vector2.from_angle(rng.randf() * TAU) * size * 0.4,
			"radius": size * rng.randf_range(0.3, 0.6),
			"grow": rng.randf_range(PUFF_GROW.x, PUFF_GROW.y),
			"life": rng.randf_range(PUFF_LIFE.x, PUFF_LIFE.y),
			"age": 0.0,
		})

func _advance_debris(delta: float) -> void:
	for i in range(_shards.size() - 1, -1, -1):
		var shard: Dictionary = _shards[i]
		shard["age"] = shard["age"] + delta
		if shard["age"] >= shard["life"]:
			_shards.remove_at(i)
			continue
		shard["vel"] = (shard["vel"] as Vector2) - Vector2(SHARD_GRAVITY * delta, 0.0)
		shard["pos"] = (shard["pos"] as Vector2) + (shard["vel"] as Vector2) * delta
		shard["turn"] = shard["turn"] + shard["spin"] * delta
	for i in range(_puffs.size() - 1, -1, -1):
		var puff: Dictionary = _puffs[i]
		puff["age"] = puff["age"] + delta
		if puff["age"] >= puff["life"]:
			_puffs.remove_at(i)
		else:
			puff["radius"] = puff["radius"] + puff["grow"] * delta

static func crust_tone(rock: Color, crust: Color, shade: float) -> Color:
	var target := crust.darkened(shade) if shade >= 0.0 else crust.lightened(-shade)
	return Colors.mix(rock, target, CRUST_BLEND)

func _match_crust() -> void:
	var crust := planet.color if planet else Colors.PLANET_DEFAULT
	if crust == _crust:
		return
	_crust = crust
	_rock = crust_tone(Colors.ORE_ROCK, crust, CRUST_SHADE)
	_rock_edge = crust_tone(Colors.ORE_ROCK_EDGE, crust, CRUST_RIM_SHADE)
	_rock_facet = crust_tone(Colors.ORE_ROCK_FACET, crust, -CRUST_FACET_TINT)

func _draw() -> void:
	_match_crust()
	var t := clampf(_reveal_time / REVEAL_TIME, 0.0, 1.0)
	var grow := ease(t, 0.4)
	var step := 1.0 / float(maxi(_chunks.size(), 1))
	for puff in _puffs:
		var fade: float = 1.0 - puff["age"] / puff["life"]
		draw_circle(puff["pos"], puff["radius"], Color(_rock_edge, PUFF_ALPHA * fade * fade))
	for i in _chunks.size():
		var crumble := clampf((_dug_shown - float(i) * step) / step, 0.0, 1.0)
		if crumble >= 1.0:
			continue
		_draw_chunk(_chunks[i], grow * (1.0 - crumble * CRUMBLE_SHRINK), (1.0 - crumble) * t)
	for shard in _shards:
		_draw_shard(shard)
	if _reveal_time < REVEAL_TIME:
		draw_arc(Vector2.ZERO, PING_RADIUS * t, 0.0, TAU, 48, Color(Colors.PRIMARY, 1.0 - t), 2.0)

func _draw_shard(shard: Dictionary) -> void:
	var fade: float = 1.0 - shard["age"] / shard["life"]
	var points := rock_points(shard["pos"], shard["size"] * (0.45 + 0.55 * fade), shard["turn"], shard["jag"])
	draw_colored_polygon(points, Color(_rock, FILL_ALPHA * fade))
	points.append(points[0])
	draw_polyline(points, Color(_rock_facet, EDGE_ALPHA * fade), 1.0)

func _draw_chunk(chunk: Dictionary, scale: float, alpha: float) -> void:
	var at: Vector2 = chunk["pos"]
	var size: float = chunk["size"] * scale
	var jag: PackedFloat32Array = chunk["jag"]
	var turn: float = chunk["turn"]
	var points := rock_points(at, size, turn, jag)
	draw_colored_polygon(points, Color(_rock, FILL_ALPHA * alpha))
	var crown := rock_points(at + Vector2(size * CROWN * 0.5, 0.0), size * (1.0 - CROWN), turn, jag)
	draw_colored_polygon(crown, Color(_rock_edge, CROWN_ALPHA * alpha))
	var rim := points.duplicate()
	rim.append(rim[0])
	draw_polyline(rim, Color(_rock_edge, EDGE_ALPHA * alpha), LINE_WIDTH)
	var count := points.size()
	var cleave: int = chunk["cleave"]
	for c in CLEAVES:
		var from := (cleave + c * 2) % count
		draw_line(
			points[from],
			points[(from + count / 2) % count],
			Color(_rock_facet, FACET_ALPHA * alpha),
			1.0)
	for fleck in chunk["flecks"]:
		draw_circle(at + fleck * size, FLECK_RADIUS * scale, Color(Colors.ORE_FLECK, FLECK_ALPHA * alpha))

static func rock_points(at: Vector2, size: float, turn := 0.0, jag := PackedFloat32Array()) -> PackedVector2Array:
	var count := maxi(jag.size(), 3)
	var points := PackedVector2Array()
	for i in count:
		var wobble := (jag[i] if i < jag.size() else 1.0)
		var angle := turn + TAU * i / float(count) + (wobble - 1.0) * CHUNK_SKEW
		points.append(at + Vector2.from_angle(angle) * size * wobble)
	return points

func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		minimap_target = OreMinimapTarget.new(self)
		minimap.register_target(minimap_target)
