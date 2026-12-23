extends Control
class_name SystemMap

class ChartCanvas extends TerminalDrawing:
	var map: SystemMap
	func _lines(c: CanvasItem) -> void:
		if map:
			map.draw_chart(c)

class ChromeCanvas extends Control:
	var map: SystemMap
	func _draw() -> void:
		if map:
			map.draw_chrome(self)

const OPEN_TIME := 0.24
const SMALL_SIZE := TerminalScreen.SMALL
const TEXT_SIZE := TerminalScreen.LARGE
const READINGS_WIDTH := 340.0
const READOUT_INSET := 20.0
const HATCH_SPACING_PX := TerminalDrawing.HATCH_GAP * 2.0
const VOID_CHART_MARGIN := 1.02
const VOID_LABEL_DEPTH := 0.5
const CURSOR_SNAP_PX := 14.0
const CURSOR_EDGE_MARGIN := 26.0
const MARK_FLASH_TIME := 0.5
const REVEAL_TIME := 0.9
const REVEAL_STAGGER := 0.15
const GATE_GLYPH_RADIUS := 9.0
const GATE_MOUTH := deg_to_rad(58.0)
const GATE_LINK_MIN_PX := 6.0
const WORLD_MIN := 5.0
const MOON_MIN := 3.0
const THING := 6.0
const SEARCH_RINGS := 5
const SEARCH_MIN := 14.0
const SEARCH_BREATH := 1.4
const SEARCH_WAYPOINT_LABEL := "???"
const SPOKES := 12
const SPOKE_ROOM := 0.6
const YOU: PackedVector2Array = [Vector2(13, 0), Vector2(-10, 9), Vector2(-5, 0), Vector2(-10, -9)]
enum Rank { PICKED, WORLD, STATION, THING, MOON }
const LABEL_GAP := 8.0
const NAME_INSIDE := 60.0
const ROUTE_MIN := 30.0
const ROUTE_ARROW_MIN := 90.0
const LOCATED_ARRIVAL := 200.0

const HOME_OUTLINE_PX := 56.0
const HOME_FULL_PX := 90.0
var _home_chart: SpaceStationMinimapTarget
const MOSS_OUTLINE_PX := 24.0

enum Reveal { PLANET, ORBIT, MOON, STATION, GATE }
const REVEAL_SPAN := REVEAL_TIME + REVEAL_STAGGER * float(Reveal.GATE)

@export_group("Colors")
@export var nav_color: Color = Colors.NAV
@export var gate_color: Color = Colors.TITAN
@export var void_color: Color = Colors.DANGER

const BELT_DOT := 2.0
const BELT_CELLS := Vector2i(420, 2)
const BELT_BASE_SCALE := 0.0009
const BELT_LEVELS := 4
var _belt := PackedVector2Array()
var _belt_view := []

@export_group("Display")
@export var padding: float = 44.0

@export_group("Zoom and Pan")
@export var min_zoom_level: float = 1.0
@export var max_zoom_level: float = 100.0
@export var zoom_speed: float = 1.5
@export var pan_speed: float = 500.0
@export var cursor_speed: float = 420.0

var sun: Planet = null
var planets: Array[Planet] = []
var ship: Ship = null
var base_scale_factor: float = 1.0
var scale_factor: float = 1.0
var map_center: Vector2 = Vector2.ZERO
var zoom_level: float = 0.0
var pan_offset: Vector2 = Vector2.ZERO
var cursor_world: Vector2 = Vector2.ZERO

var _names: Array[Dictionary] = []
var _drawn: Array[Dictionary] = []
var _grid := PackedVector2Array()
var _grid_view: Array = []
var _chart: ChartCanvas
var _chrome: ChromeCanvas
var _font: Font
var _anim: float = 0.0
var _anim_dir: int = 0
var _time: float = 0.0
var _mark_flash: float = 0.0
var _charted_known: Dictionary = {}
var _reveals: Dictionary = {}
var _primed: bool = false
var _game_state: GameState = null

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("system_map")
	_font = TerminalScreen.FONT

	_chart = ChartCanvas.new()
	_chart.map = self
	add_child(_chart)

	_chrome = ChromeCanvas.new()
	_chrome.map = self
	_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chrome)

	_layout()
	resized.connect(_on_resized)

	_find_celestial_bodies()
	ship = get_tree().get_first_node_in_group("ship") as Ship

	EventBus.planets_restored.connect(_prime_charted)

func _layout() -> void:
	_chrome.size = size.floor()
	_chart.size = Vector2(maxf(_chrome.size.x - READINGS_WIDTH, 0.0), _chrome.size.y)
	map_center = _chart.size / 2.0

func _on_resized() -> void:
	_layout()
	if visible:
		_calculate_scale()
		_refocus()
		_reset_cursor()

func _find_celestial_bodies() -> void:
	planets.clear()
	sun = null

	var all_planets = get_tree().get_nodes_in_group("planets")
	for node in all_planets:
		if node is Planet:
			var planet = node as Planet
			if planet.planet_type == Planet.PlanetType.SUN:
				sun = planet
			else:
				planets.append(planet)

func _process(delta: float) -> void:
	if not visible:
		return

	_time += delta
	_advance_anim(delta)
	_poll_actions()
	_handle_panning(delta)
	_calculate_scale()
	_handle_cursor(delta)
	_refresh_charted()
	_advance_reveals(delta)
	_mark_flash = maxf(_mark_flash - delta / MARK_FLASH_TIME, 0.0)
	_chart.redraw()
	_chrome.queue_redraw()

func _advance_anim(delta: float) -> void:
	if _anim_dir > 0:
		_anim = minf(_anim + delta / OPEN_TIME, 1.0)
		if is_equal_approx(_anim, 1.0):
			_anim_dir = 0

func handle_action(action: StringName) -> bool:
	if not visible:
		return false
	match action:
		&"menu_accept", &"chart_track":
			_set_tracking_point()
			Sfx.play("nav_set")
		&"menu_clear":
			NavSystem.clear()
		&"menu_up", &"menu_down", &"menu_left", &"menu_right", &"chart_zoom_in", &"chart_zoom_out", \
				&"chart_pan_up", &"chart_pan_down", &"chart_pan_left", &"chart_pan_right", &"chart_center":
			pass
		_:
			return false
	return true

func _poll_actions() -> void:
	if Input.is_action_just_pressed(&"chart_zoom_in"):
		_zoom_in()
	if Input.is_action_just_pressed(&"chart_zoom_out"):
		_zoom_out()
	if Input.is_action_just_pressed(&"chart_center"):
		Sfx.play("chart_move")
		_center_on_player()
		_reset_cursor()

func open_map() -> void:
	_find_celestial_bodies()
	if not ship:
		ship = get_tree().get_first_node_in_group("ship") as Ship

	if zoom_level == 0.0 or zoom_level < min_zoom_level:
		zoom_level = max_zoom_level

	_refresh_charted()
	_layout()
	_calculate_scale()
	_refocus()
	_reset_cursor()
	_mark_flash = 0.0

	visible = true
	_anim_dir = 1
	_advance_anim(0.0)

func reset_zoom() -> void:
	zoom_level = 0.0

func close_map() -> void:
	visible = false
	_anim = 0.0
	_anim_dir = 0

func is_open() -> bool:
	return visible

func _handle_panning(delta: float) -> void:
	var pan_direction := -Input.get_vector(&"chart_pan_left", &"chart_pan_right", &"chart_pan_up", &"chart_pan_down")

	if pan_direction.length() > 0:
		pan_direction = pan_direction.limit_length(1.0)
		var new_pan_offset = pan_offset + pan_direction * pan_speed * delta
		pan_offset = _clamp_pan_offset(new_pan_offset)
		_clamp_cursor_to_view()

func _clamp_pan_offset(offset: Vector2) -> Vector2:
	if planets.is_empty():
		return offset

	var limit := Vector2.ONE * (_chart_radius() * scale_factor) + _chart.size * 0.4
	return Vector2(
		clampf(offset.x, -limit.x, limit.x),
		clampf(offset.y, -limit.y, limit.y)
	)

func _system_radius() -> float:
	var max_distance: float = 0.0
	for planet in planets:
		if planet and is_instance_valid(planet) and (not planet.parent_planet or planet.parent_planet == sun):
			max_distance = max(max_distance, planet.orbital_distance)
	return max_distance

func _chart_radius() -> float:
	return maxf(_system_radius() + 1000.0, VoidZone.DEEP_RADIUS * VOID_CHART_MARGIN)

func _zoom_in() -> void:
	_zoom_to(zoom_level * zoom_speed)

func _zoom_out() -> void:
	_zoom_to(zoom_level / zoom_speed)

func _zoom_to(level: float) -> void:
	var moss := _snap_body() as MossCarrier
	if moss:
		cursor_world = _plot_position(moss)
	var anchor := _map_pos(cursor_world)
	var was := zoom_level
	zoom_level = clamp(level, min_zoom_level, max_zoom_level)
	if not is_equal_approx(zoom_level, was):
		Sfx.play("chart_move")
	_calculate_scale()
	if moss:
		cursor_world = _plot_position(moss)
	if is_equal_approx(zoom_level, min_zoom_level):
		pan_offset = Vector2.ZERO
	else:
		pan_offset = _clamp_pan_offset(pan_offset + (anchor - _map_pos(cursor_world)))
	_clamp_cursor_to_view()

func _refocus() -> void:
	if is_equal_approx(zoom_level, min_zoom_level):
		pan_offset = Vector2.ZERO
	else:
		_center_on_player()
	_clamp_cursor_to_view()

func _center_on_player() -> void:
	if ship and is_instance_valid(ship) and sun:
		pan_offset = _clamp_pan_offset(-(ship.global_position - sun.global_position) * scale_factor)
	else:
		pan_offset = Vector2.ZERO

func _calculate_scale() -> void:
	if planets.is_empty():
		base_scale_factor = 0.1
		scale_factor = base_scale_factor * zoom_level
		return

	var span = _chart_radius()
	var available_size = maxf(minf(_chart.size.x, _chart.size.y) - padding * 2.0, 1.0)
	base_scale_factor = available_size / (span * 2.0)
	scale_factor = base_scale_factor * zoom_level


func _handle_cursor(delta: float) -> void:
	var direction := Controls.nav_vector()
	if direction == Vector2.ZERO:
		return

	cursor_world += direction.limit_length(1.0) * cursor_speed * delta / maxf(scale_factor, 0.0001)
	cursor_world = _clamp_cursor_world(cursor_world)
	_scroll_to_cursor()
	_clamp_cursor_to_view()

func _reset_cursor() -> void:
	cursor_world = ship.global_position if ship and is_instance_valid(ship) else _sun_pos()
	_clamp_cursor_to_view()

func _clamp_cursor_world(world_pos: Vector2) -> Vector2:
	var origin := _sun_pos()
	return origin + (world_pos - origin).limit_length(_chart_radius())

func _scroll_to_cursor() -> void:
	var bounds := _cursor_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var at := _map_pos(cursor_world)
	var inside := at.clamp(bounds.position, bounds.end)
	if not at.is_equal_approx(inside):
		pan_offset = _clamp_pan_offset(pan_offset + (inside - at))

func _clamp_cursor_to_view() -> void:
	var bounds := _cursor_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var at := _map_pos(cursor_world)
	var inside := at.clamp(bounds.position, bounds.end)
	if not at.is_equal_approx(inside):
		cursor_world = _unmap_pos(inside)

func _cursor_bounds() -> Rect2:
	return Rect2(Vector2.ZERO, _chart.size).grow(-CURSOR_EDGE_MARGIN)

func _set_tracking_point() -> void:
	var mark := _snap()
	if mark.is_empty():
		NavSystem.track_point(cursor_world)
		_mark_flash = 1.0
		return
	cursor_world = mark["position"]
	var body: Node2D = mark["body"]
	if body == null:
		NavSystem.track(search_waypoint(mark.get("area", {}), cursor_world))
	elif mark.get("located", false):
		var f := body as Freight
		NavSystem.track(f.tracking_target() if f else NodeTrackingTarget.new(body, mark["label"], LOCATED_ARRIVAL + float(mark["radius"])))
	elif body == _home_station():
		NavSystem.track_home()
	else:
		NavSystem.track(NodeTrackingTarget.new(body, _body_label(body), _arrival_radius(body)))
	_mark_flash = 1.0

func _snap() -> Dictionary:
	var at := _map_pos(cursor_world)
	var best := {}
	var best_distance := INF
	var body := _snap_body()
	if body:
		best = {"position": _plot_position(body), "label": _body_label(body), "body": body}
		best_distance = _map_pos(_plot_position(body)).distance_to(at)
	for thing in _located():
		var node: Node2D = thing["node"]
		var distance := _map_pos(thing["position"]).distance_to(at)
		if node and distance < CURSOR_SNAP_PX and distance < best_distance:
			best = {"position": thing["position"], "label": thing["label"], "body": node, "located": true, "radius": thing["radius"]}
			best_distance = distance
	var area := snap_area(_search_areas(), at, scale_factor, _map_pos)
	if not area.is_empty():
		var center: Vector2 = area["center"]
		if _map_pos(center).distance_to(at) < best_distance:
			best = {"position": center, "label": SEARCH_WAYPOINT_LABEL, "body": null, "area": area}
	return best

static func search_waypoint(area: Dictionary, center: Vector2) -> PointTrackingTarget:
	var target := area.get("target") as MinimapTarget
	var thing := target.get_minimap_node() if target else null
	if thing == null or not is_instance_valid(thing):
		return PointTrackingTarget.new(center, SEARCH_WAYPOINT_LABEL)
	return SearchAreaTrackingTarget.new(thing, center - target.get_minimap_position(), SEARCH_WAYPOINT_LABEL)

static func snap_area(areas: Array[Dictionary], at: Vector2, px_per_unit: float, to_chart: Callable) -> Dictionary:
	var best := {}
	var best_distance := INF
	for area in areas:
		var distance: float = (to_chart.call(area["center"]) as Vector2).distance_to(at)
		var reach := maxf(CURSOR_SNAP_PX, float(area["radius"]) * px_per_unit / float(SEARCH_RINGS))
		if distance < reach and distance < best_distance:
			best_distance = distance
			best = area
	return best

func _snap_body() -> Node2D:
	var best: Node2D = null
	var best_distance := CURSOR_SNAP_PX
	var at := _map_pos(cursor_world)
	for body in _snap_candidates():
		var distance := _map_pos(_plot_position(body)).distance_to(at)
		if distance < best_distance:
			best_distance = distance
			best = body
	return best

func _snap_candidates() -> Array[Node2D]:
	var bodies: Array[Node2D] = []
	if sun and is_instance_valid(sun) and _charted(sun):
		bodies.append(sun)
	for planet in planets:
		if planet and is_instance_valid(planet) and _charted(planet):
			bodies.append(planet)
	for node in get_tree().get_nodes_in_group("space_stations"):
		var station := node as SpaceStation
		if station and is_instance_valid(station) and _station_charted(station):
			bodies.append(station)
	var moss := _moss()
	if moss:
		bodies.append(moss)
	for gate in _powered_gates():
		bodies.append(gate)
	return bodies

func _body_label(body: Node2D) -> String:
	if body is Planet:
		return (body as Planet).planet_name.to_upper()
	if body is Gate:
		return _gate_label(body as Gate)
	if body is MossCarrier:
		return MossCarrier.CALLSIGN
	return Loc.t(NavSystem.HOME_LABEL) if body == _home_station() else Loc.t(&"CHART_STATION")

func _home_station() -> Node2D:
	return get_tree().get_first_node_in_group("space_stations") as Node2D

func _moss() -> MossCarrier:
	var carrier := MossCarrier.find(get_tree())
	return carrier if carrier and carrier.present else null

func _plot_position(body: Node2D) -> Vector2:
	var home := _home_station() as SpaceStation if body is MossCarrier else null
	if home == null:
		return chart_position(body)
	var grown := _home_scale(_home_box(home)) / scale_factor
	return home.global_position + (body.global_position - home.global_position) * grown

func _station_charted(station: SpaceStation) -> bool:
	return station == _home_station() or _charted(station.parent_planet)

static func _arrival_radius(body: Node2D) -> float:
	if body is Planet:
		return maxf((body as Planet).radius * 1.5, 200.0)
	if body is Gate:
		return Gate.RADIUS * 1.5
	return 200.0


func _game_state_node() -> GameState:
	if _game_state == null or not is_instance_valid(_game_state):
		_game_state = get_tree().get_first_node_in_group("game_state") as GameState
	return _game_state

static func is_charted(body: Planet, gs: GameState) -> bool:
	return Planet.on_chart(body, gs)

static func is_orbit_charted(body: Planet, sun_body: Planet, gs: GameState) -> bool:
	if not is_charted(body, gs):
		return false
	var parent := body.parent_planet
	return parent == null or parent == sun_body or is_charted(parent, gs)

func _charted(body: Planet) -> bool:
	return is_charted(body, _game_state_node())

func _belt_charted() -> bool:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.progress.flagged(Progress.BELT_CHARTED)

func _void_charted() -> bool:
	var gs := _game_state_node()
	return gs != null and gs.progress.flagged(Progress.VOID_CHARTED)


func _powered_gates() -> Array[Gate]:
	var powered: Array[Gate] = []
	for node in get_tree().get_nodes_in_group("gates"):
		var gate := node as Gate
		if gate and is_instance_valid(gate) and gate.is_powered():
			powered.append(gate)
	return powered


func _prime_charted() -> void:
	_primed = true
	_reveals.clear()
	_charted_known.clear()
	for key in _charted_keys():
		_charted_known[key] = true

func _refresh_charted() -> void:
	if not _primed:
		_prime_charted()
		return
	for key in _charted_keys():
		if not _charted_known.has(key):
			_charted_known[key] = true
			_reveals[key] = 0.0

func _charted_keys() -> PackedStringArray:
	var keys := PackedStringArray()
	for gate in _powered_gates():
		if gate.save_key() != "":
			keys.append(_gate_key(gate))
	var all: Array[Planet] = planets.duplicate()
	if sun:
		all.append(sun)
	for body in all:
		if body and is_instance_valid(body) and _charted(body):
			keys.append(_body_key(body))
	return keys

static func _gate_key(gate: Gate) -> String:
	return "gate:" + gate.save_key()

static func _body_key(body: Planet) -> String:
	return "body:" + body.save_key()

func _advance_reveals(delta: float) -> void:
	if _reveals.is_empty() or _anim < 1.0:
		return
	for key in _reveals.keys():
		var elapsed: float = _reveals[key] + delta
		if elapsed >= REVEAL_SPAN:
			_reveals.erase(key)
		else:
			_reveals[key] = elapsed

func _reveal(key: String, stage: int) -> float:
	return _reveal_stage(_reveals[key], stage) if _reveals.has(key) else 1.0

func _body_reveal(body: Planet, stage: int) -> float:
	if body == null:
		return 1.0
	return _reveal(_body_key(body), stage)

func _moon_orbit_reveal(moon: Planet) -> float:
	return minf(_body_reveal(moon, Reveal.MOON), _body_reveal(moon.parent_planet, Reveal.MOON))

static func _reveal_stage(elapsed: float, stage: int) -> float:
	return _ease_out(clampf((elapsed - REVEAL_STAGGER * float(stage)) / REVEAL_TIME, 0.0, 1.0))


func _sun_pos() -> Vector2:
	return sun.global_position if sun and is_instance_valid(sun) else Vector2.ZERO

func _map_pos(world_pos: Vector2) -> Vector2:
	return map_center + pan_offset + (world_pos - _sun_pos()) * scale_factor

func _unmap_pos(chart_pos: Vector2) -> Vector2:
	return _sun_pos() + (chart_pos - map_center - pan_offset) / maxf(scale_factor, 0.0001)

func draw_chart(c: CanvasItem) -> void:
	var rect := Rect2(Vector2.ZERO, _chart.size)
	if not sun or not is_instance_valid(sun):
		return
	_names.clear()
	_drawn.clear()
	var mark := _snap()
	var picked: Node2D = mark.get("body")

	_draw_sun_grid(c, rect)
	if _void_charted():
		_draw_void(c, rect)
	if _belt_charted():
		_draw_belt(c, rect)
	_draw_orbits(c, rect)
	_draw_child_orbits(c, rect)
	_draw_route(c, rect)
	if _charted(sun):
		_draw_sun(c, picked)
	_draw_search_areas(c, rect)
	_draw_planets(c, rect, picked)
	_draw_stations(c, rect, picked)
	_draw_moss(c, rect, picked)
	_draw_gates(c, rect, picked)
	_draw_freight_marks(c, rect)
	_draw_located(c, rect, picked)
	_draw_nav_target(c, rect)
	_draw_ship(c)
	_draw_cursor(c, mark)
	_draw_scale_bar(c)
	_place_names(rect)

func _draw_sun_grid(c: CanvasItem, rect: Rect2) -> void:
	var edge := VoidZone.EDGE_RADIUS * scale_factor if _void_charted() else INF
	var center := _map_pos(_sun_pos())
	var view := [center, rect, scale_factor, edge]
	if view != _grid_view:
		_grid_view = view
		_grid = PackedVector2Array()
		for points in sun_grid(center, rect, ring_gap(scale_factor), edge):
			for i in points.size() - 1:
				_grid.append(points[i])
				_grid.append(points[i + 1])
	if not _grid.is_empty():
		c.draw_multiline(_grid, Colors.TERM_GRID, TerminalDrawing.THIN)

static func ring_gap(px_per_unit: float) -> float:
	return scale_step(px_per_unit) * px_per_unit / 2.0

static func sun_grid(center: Vector2, rect: Rect2, gap: float, edge: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var far := 0.0
	for corner in TerminalDrawing.box(rect):
		far = maxf(far, center.distance_to(corner))
	far = minf(far, edge)
	var near := center.distance_to(center.clamp(rect.position, rect.end))
	for k in range(maxi(1, ceili(near / gap)), int(far / gap) + 1):
		var arc := _visible_arc(center, k * gap, rect)
		if arc.y > 0.0:
			out.append(TerminalDrawing.circle(center, k * gap, arc.x, arc.x + arc.y))
	var view := Vector2(0.0, TAU) if rect.has_point(center) else _visible_arc(center, (near + far) / 2.0, rect)
	var spokes := SPOKES
	var from := gap
	while from < far and view.y > 0.0:
		for i in range(ceili(view.x / TAU * spokes), ceili((view.x + view.y) / TAU * spokes)):
			if spokes > SPOKES and i % 2 == 0:
				continue
			var along := Vector2.from_angle(i * TAU / spokes)
			out.append(PackedVector2Array([center + along * maxf(from, near), center + along * far]))
		spokes *= 2
		from = ceilf(SPOKE_ROOM * spokes / TAU) * gap
	return out

# Kept between frames: the dots only move when the view does
func _draw_belt(c: CanvasItem, rect: Rect2) -> void:
	var view := [_map_pos(_sun_pos()), rect, scale_factor]
	if view != _belt_view:
		_belt_view = view
		_belt = belt_dots(view[0], rect, scale_factor)
	if not _belt.is_empty():
		c.draw_multiline(_belt, Colors.TERM_DIM, BELT_DOT)

# One square dot per cell of a polar grid that doubles as the chart zooms in, as line pairs
static func belt_dots(center: Vector2, rect: Rect2, px_per_unit: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var mid := (BeltLayout.INNER + BeltLayout.OUTER) / 2.0
	var arc := _visible_arc(center, mid * px_per_unit, rect.grow((BeltLayout.OUTER - BeltLayout.INNER) * px_per_unit))
	if arc.y <= 0.0:
		return out
	var level := clampi(ceili(log(px_per_unit / BELT_BASE_SCALE) / log(2.0)), 0, BELT_LEVELS)
	var around := BELT_CELLS.x << level
	var rows := BELT_CELLS.y << level
	# Zoomed in, most rows are off the chart
	var near := center.distance_to(center.clamp(rect.position, rect.end)) / px_per_unit
	var far := 0.0
	for corner in TerminalDrawing.box(rect):
		far = maxf(far, center.distance_to(corner) / px_per_unit)
	var first := clampi(floori(BeltLayout.depth_at(far) * rows), 0, rows)
	var last := clampi(ceili(BeltLayout.depth_at(near) * rows), 0, rows)
	for i in range(floori(arc.x / TAU * around), ceili((arc.x + arc.y) / TAU * around)):
		for row in range(first, last):
			var roll := hash(Vector3i(posmod(i, around), row, level))
			var depth := (row + float(roll & 0xFF) / 256.0) / rows
			if float((roll >> 8) & 0xFF) / 256.0 > lerpf(0.12, 0.8, BeltLayout.thickness(depth)):
				continue
			var along := (i + float((roll >> 16) & 0xFF) / 256.0) * TAU / around
			var at := center + Vector2.from_angle(along) * lerpf(BeltLayout.OUTER, BeltLayout.INNER, depth) * px_per_unit
			if rect.has_point(at):
				out.append(at)
				out.append(at + Vector2(BELT_DOT, 0.0))
	return out

func _draw_void(c: CanvasItem, rect: Rect2) -> void:
	var center := _map_pos(_sun_pos())
	var edge := VoidZone.EDGE_RADIUS * scale_factor
	var deep := VoidZone.DEEP_RADIUS * scale_factor
	var alarm := VoidZone.shroud
	_draw_hatching(c, rect, center, edge, 0.0, void_color)
	_draw_hatching(c, rect, center, deep, HATCH_SPACING_PX / 2.0, void_color)
	var breath := lerpf(1.0, 0.5 + 0.5 * sin(_time * 4.0), alarm)
	_draw_void_arc(c, rect, center, edge, TerminalDrawing.faded(void_color, lerpf(0.4, 1.0, breath)))
	_draw_void_label(rect, center, maxf(edge, deep))

func _draw_hatching(c: CanvasItem, rect: Rect2, center: Vector2, radius: float, phase: float, color: Color) -> void:
	var direction := Vector2.from_angle(-PI / 4.0)
	var normal := direction.orthogonal()
	var span := rect.size.length()
	var half := span / 2.0
	var origin := rect.get_center()
	var points := PackedVector2Array()

	var offset := -half + phase
	while offset <= half:
		var line_start := origin + normal * offset - direction * half
		_append_outside_circle(points, line_start, direction, span, center, radius)
		offset += HATCH_SPACING_PX
	if not points.is_empty():
		c.draw_multiline(points, color, TerminalDrawing.WIDTH)

func _draw_void_arc(c: CanvasItem, rect: Rect2, center: Vector2, radius: float, color: Color) -> void:
	var arc := _visible_arc(center, radius, rect)
	if arc.y <= 0.0:
		return
	TerminalDrawing.path(c, TerminalDrawing.circle(center, radius, arc.x, arc.x + arc.y), color)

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

func _draw_void_label(rect: Rect2, center: Vector2, inner: float) -> void:
	var text := Loc.t(&"CHART_THE_VOID")
	var width := text.length() * TerminalDrawing.LETTER.x
	var inset := rect.grow(-14.0)

	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var rim := _rim_distance(center, direction, rect)
		if rim <= inner:
			continue
		var at := center + direction * lerpf(inner, rim, VOID_LABEL_DEPTH) - Vector2(width / 2.0, 0.0)
		if not inset.has_point(at) or not inset.has_point(at + Vector2(width, 0.0)):
			continue
		_chart.word(at - Vector2(0.0, TerminalDrawing.LETTER.y / 2.0), text, void_color, TerminalDrawing.Side.LEFT, true)
		return

static func _rim_distance(center: Vector2, direction: Vector2, rect: Rect2) -> float:
	if direction.x > 0.0:
		return maxf(rect.end.x - center.x, 0.0)
	if direction.x < 0.0:
		return maxf(center.x - rect.position.x, 0.0)
	if direction.y > 0.0:
		return maxf(rect.end.y - center.y, 0.0)
	return maxf(center.y - rect.position.y, 0.0)

func _draw_orbits(c: CanvasItem, rect: Rect2) -> void:
	var center := _map_pos(_sun_pos())
	for planet in planets:
		if not planet or not is_instance_valid(planet):
			continue
		if planet.parent_planet and planet.parent_planet != sun:
			continue
		if not _charted(planet):
			continue
		var reveal := _body_reveal(planet, Reveal.ORBIT)
		if reveal <= 0.0:
			continue
		_draw_dashed_orbit(c, rect, center, planet.orbital_distance, _eccentricity(planet), TerminalDrawing.faded(Colors.TERM_DIM, reveal))

func _draw_child_orbits(c: CanvasItem, rect: Rect2) -> void:
	for planet in planets:
		if not planet or not is_instance_valid(planet):
			continue
		if not planet.parent_planet or planet.parent_planet == sun:
			continue
		if not is_orbit_charted(planet, sun, _game_state_node()):
			continue
		var reveal := _moon_orbit_reveal(planet)
		if reveal <= 0.0:
			continue
		var center := _map_pos(chart_position(planet.parent_planet))
		_draw_dashed_orbit(c, rect, center, planet.orbital_distance, _eccentricity(planet), TerminalDrawing.faded(Colors.TERM_FAINT, reveal), 6.0)

	for node in get_tree().get_nodes_in_group("space_stations"):
		var station := node as SpaceStation
		if not station or not is_instance_valid(station) or not station.parent_planet:
			continue
		if not _charted(station.parent_planet):
			continue
		var reveal := _body_reveal(station.parent_planet, Reveal.STATION)
		if reveal <= 0.0:
			continue
		var center := _map_pos(chart_position(station.parent_planet))
		_draw_dashed_orbit(c, rect, center, station.orbital_distance, _eccentricity(station), TerminalDrawing.faded(Colors.TERM_FAINT, reveal), 6.0)

static func chart_position(body: Node2D) -> Vector2:
	var planet := body as Planet
	return planet.orbit_position() if planet else body.global_position

func _eccentricity(body: Node) -> float:
	return clamp(body.eccentricity, 0.0, 0.99) if "eccentricity" in body else 0.0

func _draw_dashed_orbit(c: CanvasItem, rect: Rect2, center: Vector2, a: float, e: float, color: Color, min_radius: float = 0.0) -> void:
	var radius_px := maxf(a * scale_factor, min_radius)
	if radius_px < 1.5:
		return

	var arc := _visible_arc(center, radius_px, rect.grow(radius_px * e + 4.0))
	if arc.y <= 0.0:
		return

	var dashes := clampi(int(radius_px * arc.y / (TerminalDrawing.DASH.x + TerminalDrawing.DASH.y)), 1, 400)
	var step := arc.y / float(dashes)
	var points := PackedVector2Array()
	for d in range(dashes):
		var from_angle := arc.x + step * float(d)
		var to_angle := from_angle + step * 0.6
		points.append(_orbit_point(center, a, e, from_angle, min_radius))
		points.append(_orbit_point(center, a, e, to_angle, min_radius))
	c.draw_multiline(points, color, TerminalDrawing.WIDTH)

func _orbit_point(center: Vector2, a: float, e: float, angle: float, min_radius: float) -> Vector2:
	var r := a if e == 0.0 else a * (1.0 - e * e) / (1.0 + e * cos(angle))
	return center + Vector2.from_angle(angle) * maxf(r * scale_factor, min_radius)

func _draw_sun(c: CanvasItem, picked: Node2D) -> void:
	var pos := _map_pos(_sun_pos())
	var radius := maxf(sun.authored_radius() * scale_factor, WORLD_MIN)
	var color := Colors.TERM_HIGH if picked == sun else Colors.TERM
	TerminalDrawing.path(c, TerminalDrawing.circle(pos, radius), color, true)
	for i in 12:
		var ray := Vector2.from_angle(TAU * i / 12.0) * radius
		TerminalDrawing.path(c, PackedVector2Array([pos + ray * 1.25, pos + ray * 1.6]), Colors.TERM_DIM)
	_name(pos, radius * 1.6, sun.planet_name, Colors.TERM_DIM, Rank.WORLD, picked == sun)

func _draw_planets(c: CanvasItem, rect: Rect2, picked: Node2D) -> void:
	for planet in planets:
		if not planet or not is_instance_valid(planet):
			continue
		if not _charted(planet):
			continue

		var is_moon := planet.parent_planet != null and planet.parent_planet != sun
		var pos := _map_pos(chart_position(planet))
		var radius := maxf(planet.authored_radius() * scale_factor, MOON_MIN if is_moon else WORLD_MIN)
		if not rect.grow(radius + 8.0).has_point(pos):
			continue

		var reveal := _body_reveal(planet, Reveal.MOON if is_moon else Reveal.PLANET)
		if reveal <= 0.0:
			continue

		var color := Colors.TERM_HIGH if picked == planet else Colors.TERM
		TerminalDrawing.world(c, pos, radius, TerminalDrawing.faded(color, reveal), _map_pos(_sun_pos()),
				TerminalDrawing.faded(Colors.TERM_DIM, reveal))
		if not is_moon or radius >= 3.5 or picked == planet:
			_name(pos, radius, planet.planet_name, TerminalDrawing.faded(Colors.TERM_DIM, reveal),
					Rank.MOON if is_moon else Rank.WORLD, picked == planet)
		else:
			_drawn.append({"at": pos, "radius": radius})


func _name(at: Vector2, radius: float, text: String, color: Color, rank: Rank, picked := false, picked_color := Colors.TERM_HIGH) -> void:
	_drawn.append({"at": at, "radius": radius})
	if not text.is_empty():
		_names.append({"at": at, "radius": radius, "text": text.to_upper(), "color": picked_color if picked else color,
				"rank": Rank.PICKED if picked else rank})

func _place_names(rect: Rect2) -> void:
	var taken: Array[Rect2] = []
	_names.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rank"] < b["rank"])
	for n in _names:
		var at: Vector2 = n["at"]
		var off: float = n["radius"] + LABEL_GAP
		var half := TerminalDrawing.LETTER.y / 2.0
		var spots := [
			[at + Vector2(off, -half), TerminalDrawing.Side.LEFT], [at + Vector2(-off, -half), TerminalDrawing.Side.RIGHT],
			[at + Vector2(0, off), TerminalDrawing.Side.CENTER], [at + Vector2(0, -off - half * 2.0), TerminalDrawing.Side.CENTER],
		]
		if n["radius"] > NAME_INSIDE:
			spots.append([at - Vector2(0, half), TerminalDrawing.Side.CENTER])
		var best := []
		for spot: Array in spots:
			var room := TerminalDrawing.word_box(spot[0], n["text"], spot[1])
			if rect.encloses(room) and not taken.any(func(t: Rect2) -> bool: return t.intersects(room)) \
					and not _drawn.any(func(d: Dictionary) -> bool: return crosses_rim(room, d["at"], d["radius"])):
				best = spot
				break
		if best.is_empty() and n["rank"] == Rank.PICKED:
			var room := TerminalDrawing.word_box(spots[0][0], n["text"])
			best = [room.position.clamp(rect.position, (rect.end - room.size).max(rect.position)), TerminalDrawing.Side.LEFT]
		if not best.is_empty():
			taken.append(_chart.word(best[0], n["text"], n["color"], best[1], true))

static func crosses_rim(room: Rect2, at: Vector2, radius: float) -> bool:
	if at.distance_to(at.clamp(room.position, room.end)) > radius:
		return false
	for corner in TerminalDrawing.box(room):
		if at.distance_to(corner) > radius:
			return true
	return false

func _draw_stations(c: CanvasItem, rect: Rect2, picked: Node2D) -> void:
	for node in get_tree().get_nodes_in_group("space_stations"):
		var station := node as SpaceStation
		if not station or not is_instance_valid(station):
			continue
		if not _station_charted(station):
			continue

		var pos := _map_pos(station.global_position)
		var home := station == _home_station()
		var box := _home_box(station) if home else Rect2()
		var length := maxf(box.size.x, box.size.y) * _home_scale(box) if home else 20.0
		if not rect.grow(length / 2.0 + 6.0).has_point(pos):
			continue

		var reveal := 1.0 if home else _body_reveal(station.parent_planet, Reveal.STATION)
		if reveal <= 0.0:
			continue

		var color := TerminalDrawing.faded(Colors.TERM_HIGH if picked == station else Colors.TERM, reveal)
		if home:
			_draw_home_outline(c, pos, box, color)
			_name(pos, length / 2.0, Names.STATION, Colors.TERM_DIM, Rank.STATION, picked == station)
			continue
		TerminalDrawing.path(c, PackedVector2Array([pos + Vector2(-10, 0), pos + Vector2(10, 0)]), color)
		for x: float in [-6.0, 4.0]:
			c.draw_rect(Rect2(pos + Vector2(x - 2, -6), Vector2(4, 12)), color)
		_name(pos, 10.0, Loc.t(&"CHART_STATION"), TerminalDrawing.faded(Colors.TERM_DIM, reveal), Rank.STATION, picked == station)

func _home_box(station: SpaceStation) -> Rect2:
	if _home_chart == null or _home_chart.station != station:
		_home_chart = SpaceStationMinimapTarget.new(station)
	var box := Rect2()
	for contour in _home_chart.chart_outline():
		for p in contour:
			box = box.expand(p) if box.has_area() or box.position != Vector2.ZERO else Rect2(p, Vector2.ZERO)
	return box

func _home_scale(box: Rect2) -> float:
	return maxf(HOME_OUTLINE_PX / maxf(maxf(box.size.x, box.size.y), 1.0), scale_factor)

func _draw_home_outline(c: CanvasItem, pos: Vector2, box: Rect2, color: Color) -> void:
	var px := _home_scale(box)
	var full := maxf(box.size.x, box.size.y) * px > HOME_FULL_PX
	var mid := box.get_center()
	for contour in _home_chart.chart_outline():
		var points := PackedVector2Array()
		for p in contour:
			points.append(pos + (p - mid) * px)
		TerminalDrawing.path(c, points, color, true, TerminalDrawing.WIDTH if full else TerminalDrawing.THIN)
	for p in _home_chart.broken_points():
		c.draw_rect(Rect2(pos + (p - mid) * px - Vector2(2, 2), Vector2(4, 4)), Colors.DANGER)

func _draw_moss(c: CanvasItem, rect: Rect2, picked: Node2D) -> void:
	var carrier := _moss()
	var target := carrier.chart_target() if carrier else null
	if target == null:
		return
	var pos := _map_pos(_plot_position(carrier))
	var long := MossCarrier.BOUNDS.size.x
	var px := maxf(MOSS_OUTLINE_PX / long, _home_scale(_home_box(_home_station() as SpaceStation)))
	if not rect.grow(long * px / 2.0 + 6.0).has_point(pos):
		return
	var on := picked == carrier
	for contour in target.chart_outline():
		var points := PackedVector2Array()
		for p in contour:
			points.append(pos + (p - carrier.global_position) * px)
		TerminalDrawing.path(c, points, Colors.TERM_HIGH if on else target.echo_color(), true,
				TerminalDrawing.WIDTH if long * px > HOME_FULL_PX * 2.0 else TerminalDrawing.THIN)
	_name(pos, long * px / 2.0, MossCarrier.CALLSIGN, target.echo_color(), Rank.THING, on)

func _draw_gates(c: CanvasItem, rect: Rect2, picked: Node2D) -> void:
	var powered := _powered_gates()
	if powered.is_empty():
		return

	_draw_gate_links(c, rect, powered)

	for gate in powered:
		var pos := _map_pos(gate.global_position)
		if not rect.grow(20.0).has_point(pos):
			continue
		var reveal := _reveal(_gate_key(gate), Reveal.GATE)
		if reveal <= 0.0:
			continue

		var start := PI / 2.0 + GATE_MOUTH / 2.0
		var color := TerminalDrawing.faded(gate_color, reveal)
		TerminalDrawing.path(c, TerminalDrawing.circle(pos, GATE_GLYPH_RADIUS, start, start + TAU - GATE_MOUTH), color)
		c.draw_rect(Rect2(pos - Vector2(2, 2), Vector2(4, 4)), color)
		_name(pos, GATE_GLYPH_RADIUS + 2.0, _gate_label(gate), color, Rank.THING, picked == gate, gate_color)

func _draw_gate_links(c: CanvasItem, rect: Rect2, powered: Array[Gate]) -> void:
	for i in range(powered.size()):
		for j in range(i + 1, powered.size()):
			var from := _map_pos(powered[i].global_position)
			var to := _map_pos(powered[j].global_position)
			if from.distance_to(to) < GATE_LINK_MIN_PX:
				continue
			var leg := _clip_segment(from, to, rect.grow(8.0))
			if leg.size() != 2:
				continue
			var reveal := minf(_reveal(_gate_key(powered[i]), Reveal.GATE), _reveal(_gate_key(powered[j]), Reveal.GATE))
			TerminalDrawing.path(c, leg, TerminalDrawing.faded(gate_color, 0.4 * reveal))

func _gate_label(_gate: Gate) -> String:
	return Names.GATE_SHOWN

func _search_areas() -> Array[Dictionary]:
	var minimap := Minimap.get_instance(get_tree())
	if minimap == null:
		var none: Array[Dictionary] = []
		return none
	return minimap.search_areas()

func _located() -> Array[Dictionary]:
	var minimap := Minimap.get_instance(get_tree())
	if minimap == null:
		var none: Array[Dictionary] = []
		return none
	return minimap.located()

func _draw_located(c: CanvasItem, rect: Rect2, picked: Node2D) -> void:
	for thing in _located():
		var pos := _map_pos(thing["position"])
		if not rect.grow(20.0).has_point(pos):
			continue
		var on: bool = picked != null and picked == thing["node"]
		var r := THING + 2.0
		if not thing["outline"].is_empty():
			var px := maxf(r / float(thing["radius"]), scale_factor)
			for contour: PackedVector2Array in thing["outline"]:
				var shape := TerminalDrawing.placed(contour, pos - thing["position"] * px, px)
				TerminalDrawing.solid(c, shape, Colors.TERM_GLASS)
				TerminalDrawing.path(c, shape, Colors.TERM_HIGH if on else Colors.TERM, true, TerminalDrawing.THIN)
			_name(pos, float(thing["radius"]) * px, thing["label"], Colors.TERM_DIM, Rank.THING, on)
			continue
		var diamond := PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(r, 0), pos + Vector2(0, r), pos + Vector2(-r, 0)])
		TerminalDrawing.solid(c, diamond, Colors.TERM_GLASS)
		TerminalDrawing.path(c, diamond, Colors.TERM_HIGH if on else Colors.TERM, true)
		_name(pos, r, thing["label"], Colors.TERM_DIM, Rank.THING, on)

func _draw_search_areas(c: CanvasItem, rect: Rect2) -> void:
	var breath := 0.8 + 0.2 * sin(_time * SEARCH_BREATH)
	for area in _search_areas():
		var pos := _map_pos(area["center"])
		var r := maxf(float(area["radius"]) * scale_factor, SEARCH_MIN)
		if not Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0).intersects(rect):
			continue
		for i in range(1, SEARCH_RINGS + 1):
			var ring := r * float(i) / float(SEARCH_RINGS)
			if ring < 5.0:
				continue
			var arc := _visible_arc(pos, ring, rect)
			if arc.y > 0.0:
				TerminalDrawing.dashes(c, TerminalDrawing.circle(pos, ring, arc.x, arc.x + arc.y),
						TerminalDrawing.faded(Colors.TERM if i <= SEARCH_RINGS / 2 else Colors.TERM_DIM, breath), TerminalDrawing.DOT)
		_name(pos, r, SEARCH_WAYPOINT_LABEL, Colors.TERM_DIM, Rank.THING)

static func freight_marks(tree: SceneTree) -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	for node in tree.get_nodes_in_group("freight"):
		var f := node as Freight
		if f and f.is_marked() and not f.is_queued_for_deletion():
			marks.append({"position": f.global_position, "label": f.label, "hull": false})
	for node in tree.get_nodes_in_group("derelicts"):
		var d := node as DerelictShip
		if d and d.is_holding_freight() and not d.is_queued_for_deletion():
			marks.append({"position": d.global_position, "label": d.chart_label(), "hull": true})
	return marks

func _draw_freight_marks(c: CanvasItem, rect: Rect2) -> void:
	var located := {}
	for thing in _located():
		located[thing["position"]] = true
	for mark in freight_marks(get_tree()):
		if located.has(mark["position"]):
			continue
		var pos := _map_pos(mark["position"])
		if not rect.grow(20.0).has_point(pos):
			continue
		var square := TerminalDrawing.box(Rect2(pos, Vector2.ZERO).grow(THING))
		TerminalDrawing.solid(c, square, Colors.TERM_GLASS)
		TerminalDrawing.path(c, square, Colors.TERM, true)
		if mark["hull"]:
			TerminalDrawing.path(c, PackedVector2Array([
				pos + Vector2(-THING - 2, -THING - 5), pos + Vector2(0, -THING - 11), pos + Vector2(THING + 2, -THING - 5)
			]), Colors.TERM)
		_name(pos, THING, mark["label"], Colors.TERM_DIM, Rank.THING)

func _draw_route(c: CanvasItem, rect: Rect2) -> void:
	var target := NavSystem.get_target()
	if target == null or not target.is_valid() or not ship or not is_instance_valid(ship):
		return
	var leg := _clip_segment(_map_pos(ship.global_position), _map_pos(target.get_position()), rect.grow(8.0))
	if leg.size() != 2:
		return
	var length := leg[0].distance_to(leg[1])
	if length < ROUTE_MIN:
		return
	TerminalDrawing.dashes(c, leg, nav_color, TerminalDrawing.DOT)
	if length > ROUTE_ARROW_MIN:
		var middle := (leg[0] + leg[1]) / 2.0
		var reach := (leg[1] - leg[0]).normalized() * minf(length * 0.1, 40.0)
		TerminalDrawing.arrow(c, middle - reach, middle + reach, nav_color)

func _draw_nav_target(c: CanvasItem, rect: Rect2) -> void:
	var target := NavSystem.get_target()
	if target == null or not target.is_valid():
		return
	var tracked := target as NodeTrackingTarget
	var pos := _map_pos(_plot_position(tracked.node) if tracked and tracked.node is MossCarrier else target.get_position())
	if not rect.grow(24.0).has_point(pos):
		return
	var on := _drawn_radius(pos)
	var r := maxf(on + 7.0, 13.0)
	TerminalDrawing.path(c, TerminalDrawing.circle(pos, r), nav_color, true)
	_ticks(c, pos, r, r + 9.0, nav_color)
	if on <= 0.0:
		_name(pos, r + 9.0, target.get_label(), nav_color, Rank.PICKED, true, nav_color)
	else:
		for n in _names:
			if n["at"].is_equal_approx(pos):
				n["radius"] = r + 9.0

func _drawn_radius(pos: Vector2) -> float:
	var radius := 0.0
	for thing in _drawn:
		if thing["at"].distance_to(pos) < 2.0:
			radius = maxf(radius, thing["radius"])
	return radius

static func _ticks(c: CanvasItem, at: Vector2, from: float, to: float, color: Color) -> void:
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		TerminalDrawing.path(c, PackedVector2Array([at + direction * from, at + direction * to]), color)

func _draw_ship(c: CanvasItem) -> void:
	if not ship or not is_instance_valid(ship):
		return
	var pos := _map_pos(ship.global_position)
	var shape := TerminalDrawing.placed(YOU, pos, 1.0, ship.global_rotation)
	TerminalDrawing.path(c, shape, Colors.TERM_GLASS, true, TerminalDrawing.WIDTH * 2.0)
	for half: PackedVector2Array in [PackedVector2Array([shape[0], shape[1], shape[2]]), PackedVector2Array([shape[0], shape[2], shape[3]])]:
		TerminalDrawing.solid(c, half, Colors.TERM_HIGH)

func _draw_cursor(c: CanvasItem, mark: Dictionary) -> void:
	var locked := not mark.is_empty()
	var at := _map_pos(mark["position"] if locked else cursor_world)
	var from := maxf(_drawn_radius(at) + 7.0, 13.0) if locked else 5.0
	_ticks(c, at, from, from + 12.0, nav_color)
	if not locked:
		c.draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), nav_color)

	if _mark_flash > 0.0:
		TerminalDrawing.path(c, TerminalDrawing.circle(at, from + lerpf(26.0, 6.0, _mark_flash)),
				TerminalDrawing.faded(nav_color, _mark_flash), true)


func draw_chrome(c: Control) -> void:
	_draw_readings(c)

func hint_text() -> String:
	var L := Controls.label
	var zoom := "%s/%s" % [L.call(&"chart_zoom_in"), L.call(&"chart_zoom_out")]
	var pan := "RS" if Controls.using_pad else "%s%s%s%s" % [L.call(&"chart_pan_up"), L.call(&"chart_pan_left"),
			L.call(&"chart_pan_down"), L.call(&"chart_pan_right")]
	var mark := "LS" if Controls.using_pad else Loc.t(&"COMMON_ARROWS")
	var track: String = L.call(&"menu_accept")
	if not Controls.using_pad and Controls.label(&"chart_track") != "--":
		track += "/" + L.call(&"chart_track")
	var hint := Loc.t(&"CHART_ZOOM_PAN_MARK_TRACK") % [zoom, pan, mark, track]
	if NavSystem.get_target() != null:
		hint += "   " + Loc.t(&"CHART_CLEAR") % L.call(&"menu_clear")
	return hint + "   " + Loc.t(&"CHART_CENTER") % L.call(&"chart_center")

func _draw_readings(c: Control) -> void:
	var left := _chart.size.x
	c.draw_rect(Rect2(left, 0.0, TerminalScreen.RULE, c.size.y), Colors.TERM_DIM)
	var rows: Array[Array] = [[Loc.t(&"CHART_ZOOM"), "X %.1f" % zoom_level]]

	if ship and is_instance_valid(ship):
		var relative := ship.global_position - _sun_pos()
		rows.append([Loc.t(&"CHART_SHIP_AT"), "%+.1f / %+.1f" % [relative.x / 1000.0, relative.y / 1000.0]])

	var marked := _snap()
	if not marked.is_empty():
		rows.append([Loc.t(&"CHART_MARK"), marked["label"]])
		rows.append([Loc.t(&"CHART_TYPE"), mark_type(marked)])
	else:
		var offset := cursor_world - _sun_pos()
		rows.append([Loc.t(&"CHART_MARK_AT"), "%+.1f / %+.1f" % [offset.x / 1000.0, offset.y / 1000.0]])

	var target := NavSystem.get_target()
	if target and target.is_valid() and ship and is_instance_valid(ship):
		rows.append([Loc.t(&"CHART_NAV"), target.get_label().to_upper()])
		rows.append([Loc.t(&"CHART_RANGE"), _format_distance(ship.global_position.distance_to(target.get_position())), nav_color, true])

	if VoidZone.is_inside():
		rows.append([Loc.t(&"CHART_VOID"), _format_distance(VoidZone.distance_left()), void_color])

	TerminalDrawing.readings(c, Vector2(left + READOUT_INSET, READOUT_INSET), READINGS_WIDTH - READOUT_INSET * 2.0, rows)

func mark_type(mark: Dictionary) -> String:
	var body: Node2D = mark.get("body")
	if body == null:
		return Loc.t(&"CHART_SIGNAL")
	if body is Planet:
		if body == sun:
			return Loc.t(&"CHART_STAR")
		var parent := (body as Planet).parent_planet
		return Loc.t(&"CHART_MOON") if parent != null and parent != sun else Loc.t(&"CHART_WORLD")
	if body is SpaceStation:
		return Loc.t(&"CHART_STATION")
	if body is MossCarrier:
		return Loc.t(&"CHART_TRADER")
	if body is Freight:
		return Loc.t(&"FREIGHT_GENERIC")
	if body is Gate:
		return Loc.t(&"CHART_UNKNOWN")
	if body is GateRock:
		return Loc.t(&"CHART_ROCK")
	var read := not (body is HaulerWreck and not (body as HaulerWreck).is_identified()) \
			and not (body is BigDerelict and not (body as BigDerelict).is_identified())
	return Loc.t(&"CHART_WRECK") if read else Loc.t(&"CHART_SIGNAL")

func _draw_scale_bar(c: CanvasItem) -> void:
	var step := scale_step(scale_factor)
	var length := step * scale_factor
	var origin := Vector2(READOUT_INSET + 4.0, _chart.size.y - READOUT_INSET)
	TerminalDrawing.path(c, PackedVector2Array([origin, origin + Vector2(length, 0)]), Colors.TERM_DIM)
	for i in 6:
		var at := origin + Vector2(length * i / 5.0, 0)
		TerminalDrawing.path(c, PackedVector2Array([at + Vector2(0, 2), at - Vector2(0, 6 if i % 5 else 12)]), Colors.TERM_DIM)
	_chart.word(origin - Vector2(0, 34), _format_distance(step), Colors.TERM_DIM, TerminalDrawing.Side.LEFT, true)


static func _ease_out(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)

static func scale_step(px_per_unit: float) -> float:
	return _nice_step(120.0 / px_per_unit)

static func _nice_step(raw: float) -> float:
	if raw <= 0.0:
		return 1.0
	var magnitude := pow(10.0, floor(log(raw) / log(10.0)))
	var normalized := raw / magnitude
	if normalized <= 1.0:
		return magnitude
	if normalized <= 2.0:
		return 2.0 * magnitude
	if normalized <= 5.0:
		return 5.0 * magnitude
	return 10.0 * magnitude

static func _format_distance(units: float) -> String:
	if units < 1000.0:
		return "%d km" % int(round(units))
	if units < 1_000_000.0:
		return "%.1f Mm" % (units / 1000.0)
	return "%.2f Gm" % (units / 1_000_000.0)

static func _clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> PackedVector2Array:
	var d := b - a
	var edge := PackedFloat32Array([-d.x, d.x, -d.y, d.y])
	var room := PackedFloat32Array([
		a.x - rect.position.x, rect.end.x - a.x,
		a.y - rect.position.y, rect.end.y - a.y
	])
	var enter := 0.0
	var exit := 1.0
	for i in range(4):
		if is_zero_approx(edge[i]):
			if room[i] < 0.0:
				return PackedVector2Array()
			continue
		var t := room[i] / edge[i]
		if edge[i] < 0.0:
			enter = maxf(enter, t)
		else:
			exit = minf(exit, t)
	if enter > exit:
		return PackedVector2Array()
	return PackedVector2Array([a + d * enter, a + d * exit])

static func _visible_arc(center: Vector2, radius: float, rect: Rect2) -> Vector2:
	var corners := [
		rect.position,
		rect.position + Vector2(rect.size.x, 0.0),
		rect.position + Vector2(0.0, rect.size.y),
		rect.end
	]

	var farthest := 0.0
	for corner in corners:
		farthest = maxf(farthest, center.distance_to(corner))
	if radius > farthest + 2.0:
		return Vector2.ZERO

	if rect.has_point(center):
		return Vector2(0.0, TAU)

	var clamped := Vector2(
		clampf(center.x, rect.position.x, rect.end.x),
		clampf(center.y, rect.position.y, rect.end.y)
	)
	if radius < center.distance_to(clamped) - 2.0:
		return Vector2.ZERO

	var axis := (rect.get_center() - center).angle()
	var lowest := 0.0
	var highest := 0.0
	for corner in corners:
		var offset := angle_difference(axis, (corner - center).angle())
		lowest = minf(lowest, offset)
		highest = maxf(highest, offset)

	return Vector2(axis + lowest, highest - lowest)
