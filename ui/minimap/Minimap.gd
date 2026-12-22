extends Control
class_name Minimap

const INTERIOR_RANGE := 260.0
const INTERIOR_LINE_PX := 1.5
const SWEEP_PERIOD := 5.0
const SWEEP_CLOCKWISE := true
const AFTERGLOW := 3.0
const AFTERGLOW_FLOOR := 0.11
const BEAM_TRAIL_DEG := 90.0
const BEAM_ALPHA := 0.42
const BEAM_WIDTH_PX := 1.7
const BEAM_DIE_TIME := 0.6
const HIT_FLASH := 0.74
const HIT_FLASH_TIME := 0.2
const ECHO_MIN_PX := 2.2
const HOME_MIN_PX := 4.5
const ECHO_SCALE := 1.0
const ECHO_SMEAR := 1.0
const ECHO_JITTER_PX := 3.0
const GRAIN := 1.0
const GRAIN_DOTS := 260
const PING_DURATION := 2.0
const PING_RINGS := 1
const PING_REACH_PX := 10.0
const PING_ALPHA := 0.8
const PING_LINE_PX := 1.0
const CHART_GLASS_ALPHA := 0.85
const CHART_NIGHT_ALPHA := 0.35
const CHART_NIGHT_MIN_PX := 4.0
const CHART_LINE_ALPHA := 0.7
const CHART_GATE_ALPHA := 0.6
const CHART_HOME_ALPHA := 0.75
const STATION_LINE_PX := 1.0
const BROKEN_PX := 3.0
const BROKEN_ALPHA_MIN := 0.55
const BROKEN_PULSE_PERIOD := 1.6
const CRESCENT_DEG := 120.0
const CRESCENT_WIDTH_PX := 1.0
const CRESCENT_ALPHA := 0.35

@export var display_radius: float = 70.0

const DEFAULT_WORLD_RANGE := 1500.0
@export var world_range: float = DEFAULT_WORLD_RANGE

@export var ring_color: Color = Colors.SCOPE_RING
@export var border_color: Color = Colors.SCOPE_RIM
@export var ship_color: Color = Colors.SCOPE_HOME
@export var nav_color: Color = Colors.NAV
@export var void_color: Color = Colors.DANGER
const VOID_HATCH_SPACING := 13.0

const SHIP_SIZE := 7.0
const NAV_SIZE := 9.0
const NAV_POINTER_SIZE := 4.0
const EDGE_INSET := 11.0
const NAV_MARGIN := 4.0

@export var rotate_with_ship: bool = false

@export var ring_count: int = 4

var targets: Array[MinimapTarget] = []
var ship: Ship = null

var _echoes: Array[Dictionary] = []
var _last_beam := 0.0
var _sweeping := true
var _beam_light := 1.0
var _kept := {}
var _known := {}
var _undiscovered := {}
var _rng := RandomNumberGenerator.new()
var _disc := ShaderMaterial.new()

func _ready() -> void:
	add_to_group("minimap")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(display_radius * 2 + 20, display_radius * 2 + 20)
	_rng.seed = 7
	_last_beam = beam_angle(now())
	_disc.shader = preload("res://ui/minimap/ScopeDisc.gdshader")
	_disc.set_shader_parameter("inner", display_radius - 0.25)
	_disc.set_shader_parameter("outer", display_radius + 1.5)
	material = _disc
	resized.connect(_fit_disc)
	_fit_disc()

func _fit_disc() -> void:
	_disc.set_shader_parameter("center", size / 2.0)

func set_sweeping(on: bool) -> void:
	if on == _sweeping:
		return
	_sweeping = on
	_kept.clear()
	if on:
		_last_beam = beam_angle(now())
		return
	if not is_instance_valid(ship):
		return
	var ship_rotation := ship.rotation if rotate_with_ship else 0.0
	for target in targets:
		if target and target.is_charted() and target.is_minimap_visible() \
				and _reaches_disc(size / 2.0, target, ship_rotation):
			_kept[target.get_instance_id()] = true

func is_sweeping() -> bool:
	return _sweeping

func _process(delta: float) -> void:
	_beam_light = move_toward(_beam_light, 1.0 if _sweeping else 0.0, delta / BEAM_DIE_TIME)
	if not ship or not is_instance_valid(ship):
		ship = get_tree().get_first_node_in_group("ship") as Ship
	note_discoveries()
	if ship and is_instance_valid(ship):
		if _sweeping and Sightings.live(get_tree()) and not Sightings.revealing(get_tree()) and not Sightings.aboard(get_tree()):
			pinpoint(Sightings.world_rect_of(get_viewport()))
		_sweep()
	queue_redraw()


static func beam_angle(time: float) -> float:
	var a := fmod(time / SWEEP_PERIOD * TAU, TAU)
	return a if SWEEP_CLOCKWISE else fmod(TAU - a, TAU)

static func beam_crossed(from: float, to: float, bearing: float) -> bool:
	var span := fposmod(to - from, TAU) if SWEEP_CLOCKWISE else fposmod(from - to, TAU)
	var off := fposmod(bearing - from, TAU) if SWEEP_CLOCKWISE else fposmod(from - bearing, TAU)
	return span < PI and off <= span

static func glow(age: float) -> float:
	var k := maxf(0.0, 1.0 - age / AFTERGLOW)
	return AFTERGLOW_FLOOR + (1.0 - AFTERGLOW_FLOOR) * k * k

func echo_radius(target: MinimapTarget) -> float:
	var r := target.echo_world_radius() / world_range * display_radius
	if target.is_body():
		return maxf(r, ECHO_MIN_PX)
	return maxf(r * ECHO_SCALE, ECHO_MIN_PX)

func _sweep() -> void:
	var t := now()
	if not _sweeping:
		_drop_old_echoes(t)
		return
	var beam := beam_angle(t)
	var center := size / 2.0
	var ship_rotation := ship.rotation if rotate_with_ship else 0.0
	for target in targets:
		if not target or not target.is_minimap_visible() or target.hidden_by_layer():
			continue
		var id := target.get_instance_id()
		var charted := target.is_charted()
		if charted and not (target.is_body() or _undiscovered.has(id)):
			continue
		var world := target.get_minimap_position()
		var at = _to_minimap(center, world, ship_rotation, false)
		if charted and target.is_body():
			at = _body_return_point(center, world, echo_radius(target), ship_rotation)
		if at == null:
			continue
		var bearing := fposmod(((at as Vector2) - center).angle(), TAU)
		if not beam_crossed(_last_beam, beam, bearing):
			continue
		var jitter := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * ECHO_JITTER_PX
		_echoes.append({
			"target": target, "world": world, "jitter": jitter, "time": t,
			"radius": echo_radius(target), "ping": target.is_ping(), "body": target.is_body(),
			"charted": charted, "strength": target.echo_strength(), "discovered": _undiscovered.erase(id),
			"outline": target.echo_outline(), "color": target.echo_color(),
		})
	_sweep_interior(center, beam, t, ship_rotation)
	_drop_old_echoes(t)
	_last_beam = beam

func _drop_old_echoes(t: float) -> void:
	var keep := SWEEP_PERIOD * 1.05 + AFTERGLOW
	_echoes = _echoes.filter(func(e: Dictionary) -> bool: return t - e["time"] <= keep)

func _sweep_interior(center: Vector2, beam: float, t: float, ship_rotation: float) -> void:
	var inside := _interior()
	if inside == null:
		return
	var edges: PackedVector2Array = inside.call("sweep_edges")
	var reach := INTERIOR_RANGE * 1.2
	for k in range(0, edges.size() - 1, 2):
		var world := (edges[k] + edges[k + 1]) * 0.5
		if world.distance_squared_to(ship.global_position) > reach * reach:
			continue
		var at := _interior_to_scope(center, world, ship_rotation)
		var bearing := fposmod((at - center).angle(), TAU)
		if not beam_crossed(_last_beam, beam, bearing):
			continue
		_echoes.append({
			"target": null, "world": world, "jitter": Vector2.ZERO, "time": t, "radius": 0.0,
			"ping": false, "body": false, "charted": false, "strength": 1.0, "discovered": false,
			"interior": true, "outline": PackedVector2Array(),
			"edge": PackedVector2Array([edges[k], edges[k + 1]]),
		})

func note_discoveries() -> void:
	for target in targets:
		if not target:
			continue
		var id := target.get_instance_id()
		if target.hidden_by_layer():
			_known[id] = true
			continue
		if not target.is_minimap_visible():
			continue
		if not _known.has(id):
			_known[id] = true
			_undiscovered[id] = true


func search_areas() -> Array[Dictionary]:
	return search_areas_of(targets, _progress())

static func search_areas_of(list: Array[MinimapTarget], progress: Progress) -> Array[Dictionary]:
	var areas: Array[Dictionary] = []
	for target in list:
		if not has_open_area(target, progress):
			continue
		areas.append({
			"center": target.search_center(), "radius": target.search_radius(),
			"key": target.search_key(), "target": target,
		})
	return areas

static func has_open_area(target: MinimapTarget, progress: Progress) -> bool:
	if target == null or target.search_radius() <= 0.0 or not target.is_minimap_visible():
		return false
	var key := target.search_key()
	return key != "" and not (progress and progress.holds(Progress.PINPOINTED, key))

static func awaits_sight(target: MinimapTarget, progress: Progress) -> bool:
	return target != null and target.charts_on_sight() and target.in_play() \
		and target.search_key() != "" and not progress.holds(Progress.PINPOINTED, target.search_key())

func pinpoint(view: Rect2) -> void:
	var progress := _progress()
	if progress == null:
		return
	for target in targets:
		if target and target.hidden_by_layer():
			continue
		if (has_open_area(target, progress) or awaits_sight(target, progress)) and Sightings.disc_in_rect(
				target.get_minimap_position(), target.echo_world_radius(), view):
			progress.mark(Progress.PINPOINTED, target.search_key())

func located() -> Array[Dictionary]:
	return located_of(targets, _progress())

static func located_of(list: Array[MinimapTarget], progress: Progress) -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if progress == null:
		return marks
	for target in list:
		if target == null or (target.search_radius() <= 0.0 and not target.charts_on_sight()):
			continue
		var key := target.search_key()
		if key == "" or not progress.holds(Progress.PINPOINTED, key) or not target.in_play():
			continue
		marks.append({
			"position": target.get_minimap_position(), "label": target.chart_label(),
			"node": target.get_minimap_node(), "key": key,
			"outline": target.chart_outline(), "radius": target.echo_world_radius(),
		})
	return marks

func _progress() -> Progress:
	if not is_inside_tree():
		return null
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs.progress if gs else null

func is_undiscovered(target: MinimapTarget) -> bool:
	return _undiscovered.has(target.get_instance_id())

func echoes() -> Array[Dictionary]:
	return _echoes


func _draw() -> void:
	var center := size / 2.0
	for i in range(1, ring_count + 1):
		draw_arc(center, display_radius * float(i) / ring_count, 0, TAU, 64, ring_color, 1.0, true)
	if not ship or not is_instance_valid(ship):
		draw_arc(center, display_radius, 0, TAU, 96, border_color, 1.5, true)
		return
	var ship_rotation := ship.rotation if rotate_with_ship else 0.0
	var inside := _interior() != null
	if not inside:
		_draw_void(center, ship_rotation)
		_draw_chart(center, ship_rotation)
	var t := now()
	var beam := beam_angle(t) if _sweeping else _last_beam
	if _beam_light > 0.0:
		_draw_trail(center, beam)
	for e in _echoes:
		if e.get("interior", false) == inside:
			_draw_echo(center, e, t - e["time"], ship_rotation)
	_draw_grain(center)
	draw_line(center, center + Vector2.from_angle(beam) * display_radius, Color(Colors.SCOPE_BEAM, BEAM_ALPHA * _beam_light), BEAM_WIDTH_PX, true)
	if not inside:
		_draw_nav_target(center, ship_rotation)
	draw_arc(center, display_radius, 0, TAU, 96, border_color, 1.5, true)
	draw_chevron(self, center, SHIP_SIZE, -PI / 2 if rotate_with_ship else ship.rotation, ship_color)

func _interior() -> Node2D:
	if not is_inside_tree():
		return null
	var inside := get_tree().get_first_node_in_group("interiors") as Node2D
	return inside if inside and inside.is_visible_in_tree() else null

func _interior_to_scope(center: Vector2, world_pos: Vector2, ship_rotation: float) -> Vector2:
	var relative := world_pos - ship.global_position
	if rotate_with_ship:
		relative = relative.rotated(-ship_rotation - PI / 2)
	return center + relative / INTERIOR_RANGE * display_radius

func _draw_trail(center: Vector2, beam: float) -> void:
	var trail := deg_to_rad(BEAM_TRAIL_DEG)
	var steps := maxi(4, int(BEAM_TRAIL_DEG / 3.0))
	var back := -1.0 if SWEEP_CLOCKWISE else 1.0
	for i in steps:
		var f0 := float(i) / steps
		var f1 := float(i + 1) / steps
		var a0 := beam + back * f0 * trail
		var a1 := beam + back * f1 * trail
		var wedge := PackedVector2Array([center,
			center + Vector2.from_angle(a0) * display_radius,
			center + Vector2.from_angle(a1) * display_radius])
		draw_colored_polygon(wedge, Color(Colors.SCOPE_BEAM, 0.14 * BEAM_ALPHA * _beam_light * (1.0 - f0)))

func _draw_echo(center: Vector2, e: Dictionary, age: float, ship_rotation: float) -> void:
	if e["charted"]:
		_draw_charted_return(center, e, age, ship_rotation)
		return
	if e.has("edge"):
		_draw_wall_edge(center, e["edge"], age, ship_rotation)
		return
	var at = _interior_to_scope(center, e["world"], ship_rotation) if e.get("interior", false) \
		else _to_minimap(center, e["world"], ship_rotation, false)
	if at == null:
		return
	var pos: Vector2 = at + e["jitter"]
	var a := glow(age) * float(e["strength"])
	var r: float = e["radius"]
	var tint: Color = e.get("color", Colors.SCOPE_ECHO)
	if e["ping"]:
		_draw_ping(pos, age, a, tint)
		return
	if e["discovered"]:
		_draw_rings(pos, age, tint)
	var outline: PackedVector2Array = e["outline"]
	if not outline.is_empty():
		_draw_shaped_echo(center, outline, age, a, float(e["strength"]), ship_rotation)
		return
	var rel := pos - center
	var d := maxf(rel.length(), 0.001)
	var th := rel.angle()
	var half := minf(0.9, r * ECHO_SMEAR / d)
	draw_arc(center, d, th - half, th + half, 6, Color(tint, 0.22 * a), r * 2.6)
	draw_arc(center, d, th - half * 0.7, th + half * 0.7, 6, Color(tint, 0.95 * a), r * 1.3)
	if age < HIT_FLASH_TIME:
		draw_circle(pos, r * 0.9, Color(Colors.SCOPE_FLASH, HIT_FLASH * float(e["strength"]) * (1.0 - age / HIT_FLASH_TIME)))

func _draw_wall_edge(center: Vector2, edge: PackedVector2Array, age: float, ship_rotation: float) -> void:
	var a := _interior_to_scope(center, edge[0], ship_rotation)
	var b := _interior_to_scope(center, edge[1], ship_rotation)
	var g := glow(age)
	draw_line(a, b, Color(Colors.SCOPE_ECHO, 0.25 * g), INTERIOR_LINE_PX * 2.5)
	draw_line(a, b, Color(Colors.SCOPE_ECHO, 0.95 * g), INTERIOR_LINE_PX)
	if age < HIT_FLASH_TIME:
		draw_line(a, b, Color(Colors.SCOPE_FLASH, HIT_FLASH * (1.0 - age / HIT_FLASH_TIME)), INTERIOR_LINE_PX)

func _draw_shaped_echo(center: Vector2, outline: PackedVector2Array, age: float, a: float, strength: float, ship_rotation: float) -> void:
	var points := PackedVector2Array()
	for p in outline:
		points.append(_to_minimap_unclamped(center, p, ship_rotation))
	if Geometry2D.triangulate_polygon(points).is_empty():
		return
	draw_colored_polygon(points, Color(Colors.SCOPE_ECHO, 0.35 * a))
	var edge := points.duplicate()
	edge.append(points[0])
	draw_polyline(edge, Color(Colors.SCOPE_ECHO, 0.95 * a), 1.0, true)
	if age < HIT_FLASH_TIME:
		draw_colored_polygon(points, Color(Colors.SCOPE_FLASH, HIT_FLASH * strength * (1.0 - age / HIT_FLASH_TIME)))

func _draw_charted_return(center: Vector2, e: Dictionary, age: float, ship_rotation: float) -> void:
	var target: MinimapTarget = e["target"]
	if not target or not target.is_minimap_visible():
		return
	var pos := _to_minimap_unclamped(center, target.get_minimap_position(), ship_rotation)
	if e["discovered"]:
		_draw_rings(pos, age)
	if not e["body"]:
		return
	var r := echo_radius(target)
	var a := glow(age)
	a = maxf(0.0, a - AFTERGLOW_FLOOR) / (1.0 - AFTERGLOW_FLOOR)
	if a <= 0.0:
		return
	var toward := (center - pos).angle()
	var half := deg_to_rad(CRESCENT_DEG) * 0.5
	draw_arc(pos, r, toward - half, toward + half, 48, Color(target.echo_color(), CRESCENT_ALPHA * a), CRESCENT_WIDTH_PX, true)

func _body_return_point(center: Vector2, world: Vector2, r: float, ship_rotation: float) -> Variant:
	var pos := _to_minimap_unclamped(center, world, ship_rotation)
	var d := (pos - center).length()
	if d <= r or d - r > display_radius:
		return null
	return center + (pos - center) / d * (d - r)


func _reaches_disc(center: Vector2, target: MinimapTarget, ship_rotation: float) -> bool:
	var pos := _to_minimap_unclamped(center, target.get_minimap_position(), ship_rotation)
	return (pos - center).length() - maxf(echo_radius(target), HOME_MIN_PX) <= display_radius

func _draw_chart(center: Vector2, ship_rotation: float) -> void:
	for target in targets:
		if not target or not target.is_charted() or not target.is_minimap_visible():
			continue
		if not _sweeping and not _kept.has(target.get_instance_id()):
			continue
		if not _reaches_disc(center, target, ship_rotation):
			continue
		var pos := _to_minimap_unclamped(center, target.get_minimap_position(), ship_rotation)
		var r := echo_radius(target)
		if target.is_body():
			_draw_world(pos, r, target.echo_color(), _to_minimap_unclamped(center, VoidZone.sun_position(), ship_rotation))
		elif r >= HOME_MIN_PX and not target.chart_outline().is_empty():
			_draw_outline(center, target, ship_rotation)
		elif target.echo_is_diamond():
			var h := maxf(r, HOME_MIN_PX)
			var points := PackedVector2Array([pos + Vector2(0, -h), pos + Vector2(h, 0), pos + Vector2(0, h), pos + Vector2(-h, 0)])
			var halo := PackedVector2Array()
			for p in points:
				halo.append(pos + (p - pos) * 1.6)
			draw_colored_polygon(halo, Color(target.echo_color(), 0.18 * CHART_HOME_ALPHA))
			draw_colored_polygon(points, Color(target.echo_color(), CHART_HOME_ALPHA))
		else:
			draw_arc(pos, r, 0, TAU, 16, Color(target.echo_color(), CHART_GATE_ALPHA), 1.0, true)

func _draw_world(pos: Vector2, r: float, color: Color, sun: Vector2) -> void:
	var rim := TerminalDrawing.circle(pos, r)
	rim.resize(rim.size() - 1)
	draw_colored_polygon(rim, Color(Colors.TERM_GLASS, CHART_GLASS_ALPHA))
	if r > CHART_NIGHT_MIN_PX and pos.distance_to(sun) > r:
		TerminalDrawing.dotted(self, TerminalDrawing.night(pos, r, sun), Color(color, CHART_NIGHT_ALPHA))
	draw_arc(pos, r, 0, TAU, 48, Color(color, CHART_LINE_ALPHA), 1.0, true)

func _draw_outline(center: Vector2, target: MinimapTarget, ship_rotation: float) -> void:
	var line := Color(target.echo_color(), CHART_HOME_ALPHA)
	for contour in target.chart_outline():
		var points := PackedVector2Array()
		for p in contour:
			points.append(_to_minimap_unclamped(center, p, ship_rotation))
		if points.size() > 2:
			points.append(points[0])
			draw_polyline(points, line, STATION_LINE_PX, true)
	var pulse := 0.5 + 0.5 * sin(now() * TAU / BROKEN_PULSE_PERIOD)
	var red := Color(Colors.DANGER, lerpf(BROKEN_ALPHA_MIN, 1.0, pulse))
	for p in target.broken_points():
		var at := _to_minimap_unclamped(center, p, ship_rotation)
		draw_rect(Rect2(at - Vector2.ONE * BROKEN_PX / 2.0, Vector2.ONE * BROKEN_PX), red)

func _draw_ping(pos: Vector2, age: float, a: float, tint := Colors.SCOPE_ECHO) -> void:
	_draw_rings(pos, age, tint)
	draw_circle(pos, 0.8, Color(tint, PING_ALPHA * 0.7 * a))

func _draw_rings(pos: Vector2, age: float, tint := Colors.SCOPE_ECHO) -> void:
	for i in PING_RINGS:
		var f := (age - i * PING_DURATION * 0.25) / PING_DURATION
		if f < 0.0 or f > 1.0:
			continue
		draw_arc(pos, 0.5 + f * PING_REACH_PX, 0, TAU, 24, Color(tint, PING_ALPHA * (1.0 - f)), PING_LINE_PX, true)

func _draw_grain(center: Vector2) -> void:
	if GRAIN <= 0.0:
		return
	for i in int(GRAIN_DOTS * GRAIN):
		var at := center + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * display_radius
		var s := 0.35 + _rng.randf() * 0.4
		draw_rect(Rect2(at, Vector2(s, s)), Color(Colors.SCOPE_FLASH, 0.05 + _rng.randf() * 0.12 * GRAIN))

func _draw_void(center: Vector2, ship_rotation: float) -> void:
	var sun := _to_minimap_unclamped(center, VoidZone.sun_position(), ship_rotation)
	var px_per_unit := display_radius / world_range
	var edge := VoidZone.EDGE_RADIUS * px_per_unit
	var deep := VoidZone.DEEP_RADIUS * px_per_unit
	var alarm := VoidZone.shroud
	var spacing := VOID_HATCH_SPACING
	var band := void_hatching(center, display_radius, sun, edge, spacing, 0.0)
	if not band.is_empty():
		draw_multiline(band, Color(void_color, 0.11 + 0.07 * alarm), 1.0)
	var deeper := void_hatching(center, display_radius, sun, deep, spacing, spacing / 2.0)
	if not deeper.is_empty():
		draw_multiline(deeper, Color(void_color, 0.09 + 0.07 * alarm), 1.0)
	var boundary := Color(void_color, lerpf(0.3, 0.75, alarm * (0.6 + 0.4 * sin(now() * 4.0))))
	_draw_void_boundary(center, sun, edge, boundary)
	_draw_void_boundary(center, sun, deep, Color(void_color, boundary.a * 0.4))

static func void_hatching(center: Vector2, disc: float, sun: Vector2, radius: float, spacing: float, phase: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if center.distance_to(sun) + disc <= radius:
		return points
	var direction := Vector2.from_angle(PI / 4.0)
	var normal := direction.orthogonal()
	var offset := -disc + phase
	while offset <= disc:
		var half := sqrt(maxf(disc * disc - offset * offset, 0.0))
		if half > 0.5:
			var start := center + normal * offset - direction * half
			_append_outside_circle(points, start, direction, half * 2.0, sun, radius)
		offset += spacing
	return points

static func _append_outside_circle(points: PackedVector2Array, start: Vector2, direction: Vector2, length: float, center: Vector2, radius: float) -> void:
	var to_center := start - center
	var b := to_center.dot(direction)
	var discriminant := b * b - (to_center.length_squared() - radius * radius)
	if discriminant <= 0.0:
		if to_center.length() > radius:
			points.append(start)
			points.append(start + direction * length)
		return
	var root := sqrt(discriminant)
	var t_in := clampf(-b - root, 0.0, length)
	var t_out := clampf(-b + root, 0.0, length)
	if t_in > 0.5:
		points.append(start)
		points.append(start + direction * t_in)
	if t_out < length - 0.5:
		points.append(start + direction * t_out)
		points.append(start + direction * length)

func _draw_void_boundary(center: Vector2, sun: Vector2, radius: float, color: Color) -> void:
	var d := center.distance_to(sun)
	if d <= 0.0 or absf(d - radius) >= display_radius:
		return
	var cos_half := clampf((d * d + radius * radius - display_radius * display_radius) / (2.0 * d * radius), -1.0, 1.0)
	var half := acos(cos_half)
	var mid := (center - sun).angle()
	var points := PackedVector2Array()
	for i in 25:
		points.append(sun + Vector2.from_angle(mid - half + 2.0 * half * i / 24.0) * radius)
	draw_polyline(points, color, 1.0, true)

func _to_minimap_unclamped(center: Vector2, world_pos: Vector2, ship_rotation: float) -> Vector2:
	var relative_pos := world_pos - ship.global_position
	if rotate_with_ship:
		relative_pos = relative_pos.rotated(-ship_rotation - PI / 2)
	return center + relative_pos / world_range * display_radius

func _to_minimap(center: Vector2, world_pos: Vector2, ship_rotation: float, pin: bool) -> Variant:
	var relative_pos := world_pos - ship.global_position
	if rotate_with_ship:
		relative_pos = relative_pos.rotated(-ship_rotation - PI / 2)
	var minimap_pos := relative_pos / world_range * display_radius
	if minimap_pos.length() > display_radius - EDGE_INSET:
		if not pin:
			if minimap_pos.length() > display_radius:
				return null
			return center + minimap_pos
		minimap_pos = minimap_pos.normalized() * (display_radius - EDGE_INSET)
	return center + minimap_pos

func _draw_nav_target(center: Vector2, ship_rotation: float) -> void:
	var target := NavSystem.get_target()
	if not target:
		return
	var in_range = _to_minimap(center, target.get_position(), ship_rotation, false)
	if in_range == null or ((in_range as Vector2) - center).length() > display_radius - EDGE_INSET:
		var pinned: Vector2 = _to_minimap(center, target.get_position(), ship_rotation, true)
		draw_pointer(self, pinned, NAV_POINTER_SIZE, (pinned - center).angle(), nav_color)
		return
	var pos: Vector2 = in_range
	var marker_size := _nav_marker_size(target)
	var points := PackedVector2Array([
		pos + Vector2(0, -marker_size), pos + Vector2(marker_size, 0),
		pos + Vector2(0, marker_size), pos + Vector2(-marker_size, 0), pos + Vector2(0, -marker_size),
	])
	draw_polyline(points, nav_color, 1.5)
	draw_circle(pos, 1.2, nav_color)

func _nav_marker_size(target: TrackingTarget) -> float:
	var node := (target as NodeTrackingTarget).node if target is NodeTrackingTarget else null
	if node == null:
		return NAV_SIZE
	for t in targets:
		if t and t.is_minimap_visible() and t.get_minimap_node() == node:
			return maxf(NAV_SIZE, echo_radius(t) + NAV_MARGIN)
	return NAV_SIZE

static func now() -> float:
	return Time.get_ticks_msec() / 1000.0

static func draw_chevron(canvas: CanvasItem, pos: Vector2, marker_size: float, angle: float, color: Color) -> void:
	var points := PackedVector2Array()
	for p in [Vector2(1.0, 0.0), Vector2(-0.8, 0.7), Vector2(-0.4, 0.0), Vector2(-0.8, -0.7)]:
		points.append(pos + (p * marker_size).rotated(angle))
	canvas.draw_colored_polygon(points, color)

static func draw_pointer(canvas: CanvasItem, pos: Vector2, marker_size: float, angle: float, color: Color) -> void:
	var points := PackedVector2Array()
	for p in [Vector2(1.0, 0.0), Vector2(-0.7, 0.85), Vector2(-0.7, -0.85)]:
		points.append(pos + (p * marker_size).rotated(angle))
	canvas.draw_colored_polygon(points, color)

func register_target(target: MinimapTarget) -> void:
	if target and not targets.has(target):
		targets.append(target)
		if target.is_minimap_visible():
			_known[target.get_instance_id()] = true

func unregister_target(target: MinimapTarget) -> void:
	targets.erase(target)
	_known.erase(target.get_instance_id())
	_undiscovered.erase(target.get_instance_id())
	_echoes = _echoes.filter(func(e: Dictionary) -> bool: return e["target"] != target)

static func get_instance(tree: SceneTree) -> Minimap:
	return tree.get_first_node_in_group("minimap") as Minimap
