extends Control
class_name Minimap

## The ship's scope, laid out the way a bridge overlays radar on a chart: the chart is
## what is known, the sweep is what is found.
##
## - **The chart** (MinimapTarget.is_charted). Planets, the Sun, stations and Gates are drawn
##   steady at their live positions every frame, never waiting on the beam: planets as yellow
##   worlds at true scale (dark glass, night side dotted, as the system map draws them), a
##   station traced as its own outline in pale gold so home can be picked out (a diamond
##   once it is too small to read), MOSS's carrier traced the same way in the friendly green
##   while it is in, a Gate as a small ring.
##   The beam still lights a planet's near face as it passes - a crescent return that
##   fades - the way real sonar only hears the side turned toward it.
## - **Solid echoes.** Every hull, chunk of scrap and bit of debris comes back as the same
##   mustard smudge, stretched a little along the sweep. Size is the only thing that tells
##   them apart, down to ECHO_MIN_PX. Reading the scope is a skill, not a legend. Something
##   big enough to have a shape (MinimapTarget.echo_outline: the derelict) comes back as it.
## - **Pings.** Things that answer (MinimapTarget.is_ping): when the beam crosses one it
##   sends a hollow ring out, and goes quiet until the next pass. Only inside the scope: nothing
##   is held on the rim. Something heard from far off is a `? ? ?` search area on the chart
##   (MinimapTarget.search_radius), not a bearing here, until the game camera has it in view;
##   then the chart marks the thing itself (located) for as long as it is in play.
##
## - **Aboard a derelict** (an Interior in group `interiors`), the scope sweeps that instead,
##   at INTERIOR_RANGE px across its radius: the beam traces the walls' faces onto the deck
##   (Interior.sweep_edges), each edge a line that lights as the beam crosses it and fades in
##   the same afterglow, so the corridors come back as an outline. The frozen world outside
##   is not drawn.
##
## Anything that turns up after the game has started - scrap a Sweep finds, a Gate once its
## planet is scanned - rings out once the first time the beam crosses it: a discovery.
##
## Echoes are phosphor: each is stamped where the beam found it and fades in place, so a
## moving contact leaves stale returns behind. The ship at the centre, the nav target's
## blue diamond (the ship's own plot, not a return), the range rings and the rim are never
## swept. Each target only says where it is, how big it is, and whether it pings.

## World px across the scope's radius aboard a derelict, and how wide a wall's outline is
## drawn there (scope px).
const INTERIOR_RANGE := 260.0
const INTERIOR_LINE_PX := 1.5
## The sweep
const SWEEP_PERIOD := 5.0
const SWEEP_CLOCKWISE := true
const AFTERGLOW := 3.0
const AFTERGLOW_FLOOR := 0.11
const BEAM_TRAIL_DEG := 90.0
const BEAM_ALPHA := 0.42
const BEAM_WIDTH_PX := 1.7
const HIT_FLASH := 0.74
const HIT_FLASH_TIME := 0.2
## Echoes
const ECHO_MIN_PX := 2.2
## Home's diamond is never smaller than this, half-diagonal px.
const HOME_MIN_PX := 4.5
const ECHO_SCALE := 1.0
const ECHO_SMEAR := 1.0
const ECHO_JITTER_PX := 3.0
const GRAIN := 1.0
const GRAIN_DOTS := 260
## Pings
const PING_DURATION := 2.0
const PING_RINGS := 1
const PING_REACH_PX := 10.0
const PING_ALPHA := 0.8
const PING_LINE_PX := 1.0
## The chart: a planet's glass, night side and outline, and home's diamond.
const CHART_GLASS_ALPHA := 0.85
const CHART_NIGHT_ALPHA := 0.35
const CHART_NIGHT_MIN_PX := 4.0
const CHART_LINE_ALPHA := 0.7
const CHART_GATE_ALPHA := 0.6
const CHART_HOME_ALPHA := 0.75
const STATION_LINE_PX := 1.0
## A broken part of the station (SpaceStationMinimapTarget.broken_points): a red square
## this many px across on its outline, slowly pulsing between these alphas.
const BROKEN_PX := 3.0
const BROKEN_ALPHA_MIN := 0.55
const BROKEN_PULSE_PERIOD := 1.6
## A planet's return: how much of its outline the beam lights, centred on the ship, and
## how faint. A hairline whatever the planet's size - at close range a planet fills the
## scope, and a return scaled to it would drown everything else.
const CRESCENT_DEG := 120.0
const CRESCENT_WIDTH_PX := 1.0
const CRESCENT_ALPHA := 0.35

## The display radius of the minimap in pixels
@export var display_radius: float = 70.0

## The world range that the minimap covers (in world units). The dev panel zooms it.
const DEFAULT_WORLD_RANGE := 1500.0
@export var world_range: float = DEFAULT_WORLD_RANGE

@export var ring_color: Color = Colors.SCOPE_RING
@export var border_color: Color = Colors.SCOPE_RIM
@export var ship_color: Color = Colors.SCOPE_HOME
@export var nav_color: Color = Colors.NAV
## The Void is hatched in the same red, at the same spacing and strength, as on the chart.
@export var void_color: Color = Colors.DANGER
## Matches SystemMap.HATCH_SPACING_PX, so both read as the same hatching.
const VOID_HATCH_SPACING := 13.0

const SHIP_SIZE := 7.0
const NAV_SIZE := 9.0
const NAV_POINTER_SIZE := 4.0 # the rim arrow that only gives the bearing
const EDGE_INSET := 11.0 # how far inside the rim the nav arrow sits
const NAV_MARGIN := 4.0 # clearance the nav diamond keeps around the echo it rings

## Whether to rotate the minimap with the ship's heading
@export var rotate_with_ship: bool = false

## Number of radar rings to display
@export var ring_count: int = 4

var targets: Array[MinimapTarget] = []
var ship: Ship = null

## Echoes on the glass: {target, world (position when found), jitter, time, radius, ping, body, charted, strength, discovered}, plus `interior` and `edge` (its two ends, global px) on a derelict wall's (target null)
var _echoes: Array[Dictionary] = []
var _last_beam := 0.0
## Targets the scope has known about (instance id -> true): whatever was already there, or
## has been seen. One that turns up after that is a discovery, and its first echo pings.
var _known := {}
## Discoveries waiting for the beam to reach them.
var _undiscovered := {}
## Its own dice: the scope's jitter and grain must never move gameplay rolls.
var _rng := RandomNumberGenerator.new()
## Keeps everything drawn to the disc.
var _disc := ShaderMaterial.new()

func _ready() -> void:
	add_to_group("minimap")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A planet's night side is a 2 px checker, tiled and unsmoothed (TerminalDrawing.dotted)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(display_radius * 2 + 20, display_radius * 2 + 20)
	_rng.seed = 7
	_last_beam = beam_angle(now())
	_disc.shader = preload("res://ui/minimap/ScopeDisc.gdshader")
	# The border is drawn 2 px wide on display_radius, so the edge fades just past it.
	_disc.set_shader_parameter("inner", display_radius - 0.25)
	_disc.set_shader_parameter("outer", display_radius + 1.5)
	material = _disc
	resized.connect(_fit_disc)
	_fit_disc()

func _fit_disc() -> void:
	_disc.set_shader_parameter("center", size / 2.0)

func _process(_delta: float) -> void:
	if not ship or not is_instance_valid(ship):
		ship = get_tree().get_first_node_in_group("ship") as Ship
	note_discoveries()
	if ship and is_instance_valid(ship):
		# Not while a launch is still placing the ship: it is wherever the last one left it
		if Sightings.live(get_tree()) and not Sightings.revealing(get_tree()) and not Sightings.aboard(get_tree()):
			pinpoint(Sightings.world_rect_of(get_viewport()))
		_sweep()
	queue_redraw()

# --- The sweep -----------------------------------------------------------------

## Where the beam points at `time`, 0..TAU in the minimap's own frame (0 = +x, screen right).
static func beam_angle(time: float) -> float:
	var a := fmod(time / SWEEP_PERIOD * TAU, TAU)
	return a if SWEEP_CLOCKWISE else fmod(TAU - a, TAU)

## Whether the beam passed `bearing` on its way from `from` to `to` (one frame's worth).
static func beam_crossed(from: float, to: float, bearing: float) -> bool:
	var span := fposmod(to - from, TAU) if SWEEP_CLOCKWISE else fposmod(from - to, TAU)
	var off := fposmod(bearing - from, TAU) if SWEEP_CLOCKWISE else fposmod(from - bearing, TAU)
	return span < PI and off <= span

## How bright an echo `age` seconds old is: the afterglow, down to the floor.
static func glow(age: float) -> float:
	var k := maxf(0.0, 1.0 - age / AFTERGLOW)
	return AFTERGLOW_FLOOR + (1.0 - AFTERGLOW_FLOOR) * k * k

## An echo's radius on the scope, px: as big as the thing is, never smaller than the minimum.
func echo_radius(target: MinimapTarget) -> float:
	var r := target.echo_world_radius() / world_range * display_radius
	# A body is at true scale: drawn any bigger, a ship skimming its surface sits inside it
	if target.is_body():
		return maxf(r, ECHO_MIN_PX)
	return maxf(r * ECHO_SCALE, ECHO_MIN_PX)

## Stamp an echo for everything the beam passed over since last frame, and let the old
## ones go once they have faded to the floor and the beam has been round again.
func _sweep() -> void:
	var t := now()
	var beam := beam_angle(t)
	var center := size / 2.0
	var ship_rotation := ship.rotation if rotate_with_ship else 0.0
	for target in targets:
		if not target or not target.is_minimap_visible():
			continue
		var id := target.get_instance_id()
		var charted := target.is_charted()
		# The chart already shows it: the beam only lights a body's near face, or rings
		# out a discovery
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
	var keep := SWEEP_PERIOD * 1.05 + AFTERGLOW
	_echoes = _echoes.filter(func(e: Dictionary) -> bool: return t - e["time"] <= keep)
	_last_beam = beam

## Aboard a derelict, an outline echo for every wall edge whose middle the beam passed over
## since last frame (Interior.sweep_edges): drawn as the edge itself, no jitter.
func _sweep_interior(center: Vector2, beam: float, t: float, ship_rotation: float) -> void:
	var inside := _interior()
	if inside == null:
		return
	var edges: PackedVector2Array = inside.call("sweep_edges")
	var reach := INTERIOR_RANGE * 1.2  # an edge whose middle is just off the disc still crosses it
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

## Anything visible now that the scope has never known about is a discovery: its first
## echo will ring out. What only the layer hides (orbital scrap from deep space) is known
## already: sinking into orbit shows it as plain echoes.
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

# --- Search areas ----------------------------------------------------------------

## Every search area the chart should draw: {center, radius, key, target} for each target
## that is visible, has an area, and has not been pinpointed (Progress.PINPOINTED).
func search_areas() -> Array[Dictionary]:
	return search_areas_of(targets, _progress())

## The search areas of `list`, as `search_areas` gives them. A null ledger pinpoints nothing.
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

## Whether `target` still has a search area on the chart.
static func has_open_area(target: MinimapTarget, progress: Progress) -> bool:
	if target == null or target.search_radius() <= 0.0 or not target.is_minimap_visible():
		return false
	var key := target.search_key()
	return key != "" and not (progress and progress.holds(Progress.PINPOINTED, key))

## Anything with an open search area that is now in `view` (the game camera's world rect)
## has been seen: its area closes for good, and the thing itself goes on the chart
## (located).
func pinpoint(view: Rect2) -> void:
	var progress := _progress()
	if progress == null:
		return
	for target in targets:
		if has_open_area(target, progress) and Sightings.disc_in_rect(
				target.get_minimap_position(), target.echo_world_radius(), view):
			progress.mark(Progress.PINPOINTED, target.search_key())

## Everything once heard that has since been seen and is still in play, for the chart to
## mark and to take as a waypoint: {position, label, node, key} for each.
func located() -> Array[Dictionary]:
	return located_of(targets, _progress())

## The located things of `list`, as `located` gives them. A null ledger has seen nothing.
static func located_of(list: Array[MinimapTarget], progress: Progress) -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if progress == null:
		return marks
	for target in list:
		if target == null or target.search_radius() <= 0.0:
			continue
		var key := target.search_key()
		if key == "" or not progress.holds(Progress.PINPOINTED, key) or not target.in_play():
			continue
		marks.append({
			"position": target.get_minimap_position(), "label": target.chart_label(),
			"node": target.get_minimap_node(), "key": key,
		})
	return marks

func _progress() -> Progress:
	if not is_inside_tree():
		return null
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs.progress if gs else null

## Whether `target` is waiting for the beam to discover it.
func is_undiscovered(target: MinimapTarget) -> bool:
	return _undiscovered.has(target.get_instance_id())

## Every echo still on the glass (for tests and playtests).
func echoes() -> Array[Dictionary]:
	return _echoes

# --- Drawing -------------------------------------------------------------------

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
	var beam := beam_angle(t)
	_draw_trail(center, beam)
	# Aboard, only the interior's walls; outside, only the world
	for e in _echoes:
		if e.get("interior", false) == inside:
			_draw_echo(center, e, t - e["time"], ship_rotation)
	_draw_grain(center)
	draw_line(center, center + Vector2.from_angle(beam) * display_radius, Color(Colors.SCOPE_BEAM, BEAM_ALPHA), BEAM_WIDTH_PX, true)
	if not inside:
		_draw_nav_target(center, ship_rotation)
	draw_arc(center, display_radius, 0, TAU, 96, border_color, 1.5, true)
	draw_chevron(self, center, SHIP_SIZE, -PI / 2 if rotate_with_ship else ship.rotation, ship_color)

## The derelict interior the ship is in (group `interiors`), or null; one being left (hidden,
## freed at the end of the frame) no longer counts. Untyped, so the scope names nothing of
## the interior's.
func _interior() -> Node2D:
	if not is_inside_tree():
		return null
	var inside := get_tree().get_first_node_in_group("interiors") as Node2D
	return inside if inside and inside.is_visible_in_tree() else null

## A world position inside a derelict on the scope, at INTERIOR_RANGE.
func _interior_to_scope(center: Vector2, world_pos: Vector2, ship_rotation: float) -> Vector2:
	var relative := world_pos - ship.global_position
	if rotate_with_ship:
		relative = relative.rotated(-ship_rotation - PI / 2)
	return center + relative / INTERIOR_RANGE * display_radius

## The glow behind the beam, fading back over BEAM_TRAIL_DEG.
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
		draw_colored_polygon(wedge, Color(Colors.SCOPE_BEAM, 0.14 * BEAM_ALPHA * (1.0 - f0)))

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
	# A smudge along the sweep: the arc of the echo's own range, a little each way
	var rel := pos - center
	var d := maxf(rel.length(), 0.001)
	var th := rel.angle()
	var half := minf(0.9, r * ECHO_SMEAR / d)
	draw_arc(center, d, th - half, th + half, 6, Color(tint, 0.22 * a), r * 2.6)
	draw_arc(center, d, th - half * 0.7, th + half * 0.7, 6, Color(tint, 0.95 * a), r * 1.3)
	if age < HIT_FLASH_TIME:
		draw_circle(pos, r * 0.9, Color(Colors.SCOPE_FLASH, HIT_FLASH * float(e["strength"]) * (1.0 - age / HIT_FLASH_TIME)))

## A derelict wall's edge, as the line it is, glowing as the beam crosses and fading.
func _draw_wall_edge(center: Vector2, edge: PackedVector2Array, age: float, ship_rotation: float) -> void:
	var a := _interior_to_scope(center, edge[0], ship_rotation)
	var b := _interior_to_scope(center, edge[1], ship_rotation)
	var g := glow(age)
	draw_line(a, b, Color(Colors.SCOPE_ECHO, 0.25 * g), INTERIOR_LINE_PX * 2.5)
	draw_line(a, b, Color(Colors.SCOPE_ECHO, 0.95 * g), INTERIOR_LINE_PX)
	if age < HIT_FLASH_TIME:
		draw_line(a, b, Color(Colors.SCOPE_FLASH, HIT_FLASH * (1.0 - age / HIT_FLASH_TIME)), INTERIOR_LINE_PX)

## An echo in the thing's own shape (MinimapTarget.echo_outline), where the beam found it:
## filled like a smudge, its edge brighter, flashing bright as the beam crosses.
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

## What the beam adds to something already on the chart, drawn where it is now (the chart
## moves with it): a planet's crescent, or a discovery's rings.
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
	# Phosphor: only the fresh part of the return reads, the floor would leave a ring
	a = maxf(0.0, a - AFTERGLOW_FLOOR) / (1.0 - AFTERGLOW_FLOOR)
	if a <= 0.0:
		return
	var toward := (center - pos).angle()
	var half := deg_to_rad(CRESCENT_DEG) * 0.5
	draw_arc(pos, r, toward - half, toward + half, 48, Color(target.echo_color(), CRESCENT_ALPHA * a), CRESCENT_WIDTH_PX, true)

## Where the beam meets a body: the point of its outline nearest the ship. Null if the
## body is off the scope altogether, or the ship is inside it.
func _body_return_point(center: Vector2, world: Vector2, r: float, ship_rotation: float) -> Variant:
	var pos := _to_minimap_unclamped(center, world, ship_rotation)
	var d := (pos - center).length()
	if d <= r or d - r > display_radius:
		return null
	return center + (pos - center) / d * (d - r)

# --- The chart -----------------------------------------------------------------

## Everything charted, at its live position: planets as dim discs, home as a diamond, a
## Gate as a small ring. Never swept, so it never fades.
func _draw_chart(center: Vector2, ship_rotation: float) -> void:
	for target in targets:
		if not target or not target.is_charted() or not target.is_minimap_visible():
			continue
		var pos := _to_minimap_unclamped(center, target.get_minimap_position(), ship_rotation)
		var r := echo_radius(target)
		if (pos - center).length() - maxf(r, HOME_MIN_PX) > display_radius:
			continue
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

## A body the way the system map draws a world (TerminalDrawing.world): dark glass, the side
## away from the sun dotted, the rim in its colour. The Sun itself has no night side.
func _draw_world(pos: Vector2, r: float, color: Color, sun: Vector2) -> void:
	var rim := TerminalDrawing.circle(pos, r)
	rim.resize(rim.size() - 1)
	draw_colored_polygon(rim, Color(Colors.TERM_GLASS, CHART_GLASS_ALPHA))
	if r > CHART_NIGHT_MIN_PX and pos.distance_to(sun) > r:
		TerminalDrawing.dotted(self, TerminalDrawing.night(pos, r, sun), Color(color, CHART_NIGHT_ALPHA))
	draw_arc(pos, r, 0, TAU, 48, Color(color, CHART_LINE_ALPHA), 1.0, true)

## Something charted as its own outline (a station, MOSS's carrier): the merged silhouette,
## traced in a single line in its colour, with anything broken on it in red.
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

## A ping: hollow rings going out from where the beam found it, and a dot left behind.
func _draw_ping(pos: Vector2, age: float, a: float, tint := Colors.SCOPE_ECHO) -> void:
	_draw_rings(pos, age, tint)
	draw_circle(pos, 0.8, Color(tint, PING_ALPHA * 0.7 * a))

## The rings of a ping, `age` seconds after the beam set them off.
func _draw_rings(pos: Vector2, age: float, tint := Colors.SCOPE_ECHO) -> void:
	for i in PING_RINGS:
		var f := (age - i * PING_DURATION * 0.25) / PING_DURATION
		if f < 0.0 or f > 1.0:
			continue
		draw_arc(pos, 0.5 + f * PING_REACH_PX, 0, TAU, 24, Color(tint, PING_ALPHA * (1.0 - f)), PING_LINE_PX, true)

## Static on the glass.
func _draw_grain(center: Vector2) -> void:
	if GRAIN <= 0.0:
		return
	for i in int(GRAIN_DOTS * GRAIN):
		var at := center + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * display_radius
		var s := 0.35 + _rng.randf() * 0.4
		draw_rect(Rect2(at, Vector2(s, s)), Color(Colors.SCOPE_FLASH, 0.05 + _rng.randf() * 0.12 * GRAIN))

## The Void, as the chart draws it (SystemMap._draw_void) but unlabelled: diagonals past
## EDGE_RADIUS, doubled past DEEP_RADIUS, and the boundary line, breathing red while the
## ship is out there. All of it clipped to the minimap's disc.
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

## Diagonal hatching across the disc at `center` (radius `disc`), kept only outside the
## circle of `radius` around `sun`: where the Void is. Point pairs for draw_multiline.
static func void_hatching(center: Vector2, disc: float, sun: Vector2, radius: float, spacing: float, phase: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	# The whole disc inside the system: nothing to hatch
	if center.distance_to(sun) + disc <= radius:
		return points
	var direction := Vector2.from_angle(PI / 4.0)
	var normal := direction.orthogonal()
	var offset := -disc + phase
	while offset <= disc:
		# The chord of this diagonal inside the disc, then the parts of it past the edge
		var half := sqrt(maxf(disc * disc - offset * offset, 0.0))
		if half > 0.5:
			var start := center + normal * offset - direction * half
			_append_outside_circle(points, start, direction, half * 2.0, sun, radius)
		offset += spacing
	return points

## The parts of start -> start + direction * length outside the circle, as point pairs
## (the same clip SystemMap uses for the chart's hatching).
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

## The stretch of a Void boundary circle that crosses the disc.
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

## A world position on the minimap's plane, however far off the disc it falls.
func _to_minimap_unclamped(center: Vector2, world_pos: Vector2, ship_rotation: float) -> Vector2:
	var relative_pos := world_pos - ship.global_position
	if rotate_with_ship:
		relative_pos = relative_pos.rotated(-ship_rotation - PI / 2)
	return center + relative_pos / world_range * display_radius

## Where to put a world position on the minimap: null when off the disc, or held on the rim
## with `pin` (only the nav target's arrow is: an echo out of range is simply not there).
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

## The nav target (waypoint, or home): a blue diamond outline around whatever it sits on,
## live and never swept - it is the ship's own plot, not a return. Out of range, a small
## arrow on the rim gives the bearing.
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

## Big enough to ring the echo the nav target shares its spot with.
func _nav_marker_size(target: TrackingTarget) -> float:
	var node := (target as NodeTrackingTarget).node if target is NodeTrackingTarget else null
	if node == null:
		return NAV_SIZE
	for t in targets:
		if t and t.is_minimap_visible() and t.get_minimap_node() == node:
			return maxf(NAV_SIZE, echo_radius(t) + NAV_MARGIN)
	return NAV_SIZE

## Present time in seconds, for the sweep.
static func now() -> float:
	return Time.get_ticks_msec() / 1000.0

## Ship-like arrowhead pointing along `angle` (0 = +x).
static func draw_chevron(canvas: CanvasItem, pos: Vector2, marker_size: float, angle: float, color: Color) -> void:
	var points := PackedVector2Array()
	for p in [Vector2(1.0, 0.0), Vector2(-0.8, 0.7), Vector2(-0.4, 0.0), Vector2(-0.8, -0.7)]:
		points.append(pos + (p * marker_size).rotated(angle))
	canvas.draw_colored_polygon(points, color)

## Small solid triangle pointing along `angle` (0 = +x). A bearing, not a thing.
static func draw_pointer(canvas: CanvasItem, pos: Vector2, marker_size: float, angle: float, color: Color) -> void:
	var points := PackedVector2Array()
	for p in [Vector2(1.0, 0.0), Vector2(-0.7, 0.85), Vector2(-0.7, -0.85)]:
		points.append(pos + (p * marker_size).rotated(angle))
	canvas.draw_colored_polygon(points, color)

## Register a target to be displayed on the minimap
## Whatever is already visible when it registers is simply there; only something that
## becomes visible later is a discovery.
func register_target(target: MinimapTarget) -> void:
	if target and not targets.has(target):
		targets.append(target)
		if target.is_minimap_visible():
			_known[target.get_instance_id()] = true

## Unregister a target from the minimap
func unregister_target(target: MinimapTarget) -> void:
	targets.erase(target)
	_known.erase(target.get_instance_id())
	_undiscovered.erase(target.get_instance_id())
	_echoes = _echoes.filter(func(e: Dictionary) -> bool: return e["target"] != target)

## Get the minimap singleton (convenience method)
static func get_instance(tree: SceneTree) -> Minimap:
	return tree.get_first_node_in_group("minimap") as Minimap
