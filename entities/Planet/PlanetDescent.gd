extends Node2D
class_name PlanetDescent

## Descending into a planet by falling into step with its dust (the Descent Lab's "pull + dust
## lock"). A child of the Planet (or moon) it works on, added by Planet for `descent_enabled`:
## every Body but the Sun. What sits on or round the ground (ore, lodged Freight such as the
## buried artifact, the hauler wreck) rides with it as it grows and shrinks.
##
## A moon sits inside its planet's field. Where fields nest, the innermost one with the ship in
## it leads (leads): only it sinks the ship, frames the camera and reads out on the HUD.
##
## The planet has a depth, from 0 (far below) to 1 (in orbit):
## - Far below, it is shrunk to fit the screen (far_scale: the giants biggest, the moons
##   smallest) and the ship passes straight through it (Planet.ghost): no collision, no landing.
##   Its gravity pulls as a body that size would (mass goes with radius squared).
## - A ring of dust orbits it, between BAND_INNER and BAND_OUTER radii, at the circular speed
##   for its distance, the way the planet's own laps go.
## - While the ship is in the band and moving with the dust (inside TOLERANCE of the dust's
##   velocity), the planet sinks the ship toward it: depth rises, the planet grows back toward
##   its authored size, and the ship is carried out with the ground under it (carry) so it
##   stays in step. Out of step, a part-way descent floats back up.
## - At depth 1 the ship is in orbit: the planet is its authored size, solid, and can be landed
##   on. Leaving the gravity field lets it shrink back to far below, with nothing moved.
## What sits on the ground (ore, lodged Freight, the hauler wreck) follows it; what orbits it
## (the Gates) stays where it is.
##
## Two layers, then: deep space and, under it, each body's orbit. Deep space holds what is
## outside the body's pull at full size - a space station (the planet's children in the
## "deep_space" group) and loose scrap (OrbitalRingSpawner.Layer.DEEP) - and as the ship sinks
## it rushes outward with the zoom and fades. The orbit layer holds the body and its orbital
## scrap (OrbitalRingSpawner.Layer.ORBIT): what the ship falls into step with, specks from far
## below. A body with no orbital scrap shows dust motes in its place. Leaving the orbit's field
## shrinks the layer back, carrying the ship with it, so it surfaces just outside the small
## body it left.
##
## Nothing here is saved: a load inside a planet's grown band starts it in orbit (restore).

## Far below, a body Sonder's size (FAR_REF_RADIUS) is FAR_FIT_PX in radius: about the
## half-height of the screen at the flight zoom (720 / 1.2 / 2 = 300), so it nearly fills it.
## Smaller ones shrink less than in proportion (the root), so a moon is still a moon beside
## its planet but never a speck.
const FAR_FIT_PX := 280.0
const FAR_REF_RADIUS := 6400.0
## The dust band, as multiples of the planet's current radius (inside the 3x gravity field).
## Close over the ground: the planets are far wider than the screen, so a wider band would
## leave the planet out of view.
const BAND_INNER := 1.15
const BAND_OUTER := 1.6
## How close to the dust's velocity counts as in step: this share of the dust's speed.
const TOLERANCE := 0.25
## Seconds from far below to in orbit while in step; from part-way back to far below when not;
## and for the planet to shrink back once the ship has left its field.
const SINK_TIME := 5.0
const RISE_TIME := 2.5
const SHRINK_TIME := 1.5
## Most dust motes drawn round a body in orbit; fewer round a small one (MOTES_PER_PX of radius).
const MOTES := 900
const MOTES_PER_PX := 0.6
const MIN_MOTES := 60
## The camera pulls back while the ship is in a descent planet's field, so the planet's face
## is in view: it frames the gap to the surface in this many screen px (half the 720 height is
## 360), but never zooms out past MIN_OUTLOOK of the flight zoom.
const FRAME_GAP_PX := 270.0
const MIN_OUTLOOK := 0.18
## In orbit the pull-back waits for this outer share of the field (edge_share).
const EDGE_ZONE := 0.3
## The marker round the ship, in screen px whatever the zoom.
const MARKER_PX := 14.0
## A dust mote's size in screen px (times its own 0.6-1.4).
const MOTE_PX := 3.0
## Deep-space contents fade as (1 - depth) to this power (OrbitalRingSpawner.DEEP_FADE too).
const DEEP_FADE := 1.6
## Leaving the orbit carries the ship up with the shrinking layer only while it is within
## this many field radii: one moved far off another way (a Gate, a warp) is left alone.
const CARRY_REACH := 1.5

enum Layer { FAR, ORBIT, SURFACING }

var planet: Planet = null
var layer := Layer.FAR
var depth := 0.0
## The ship is in the band and moving with the dust, this step.
var in_step := false
## How far off the dust's velocity the ship is (px/s), INF outside the band.
var dust_dv := INF
## The ship is inside this planet's gravity field, this step.
var watching := false
## This is the innermost descent field the ship is in, this step (leads).
var leading := false
## The body has orbital scrap (OrbitalRingSpawner.Layer.ORBIT) to match instead of dust.
var scrap_ring := false
## Each deep-space child's place far below (its offset from the body), kept while it is spread
## out by a descent.
var _deep_far: Dictionary = {}
## This body has faded the crew (deep space) on its way down, to bring back far below.
var _crew_faded := false

## Each mote: [angle, band fraction 0..1, size]. Rolled from this planet's own RNG.
var _motes: Array[Vector3] = []
var _rng := RandomNumberGenerator.new()
var _started := false
var _ship_local := Vector2.ZERO

func _ready() -> void:
	add_to_group(&"planet_descents")
	planet = get_parent() as Planet
	z_index = 1  # over the planet disc, with the ore seams
	if planet == null:
		push_error("PlanetDescent must be a child of a Planet")
		return
	_rng.seed = hash(planet.planet_name + "#dust")
	for i in MOTES:
		_motes.append(Vector3(_rng.randf() * TAU, pow(_rng.randf(), 1.4), _rng.randf_range(0.6, 1.4)))
	EventBus.planets_restored.connect(restore)
	# The Planet's own _ready (which records the authored radius) runs after this one
	_start.call_deferred()

func _start() -> void:
	_started = true
	_set_layer(Layer.FAR)

# --- Pure rules (tested in PlanetDescentTest) ------------------------------------------------

## Speed of a circular orbit `dist` from a Body pulling with `strength` (its mass times G).
## Gravity is a force here (PlanetGravityField), so a heavier ship needs less speed.
static func circular_speed(strength: float, dist: float, ship_mass: float) -> float:
	return sqrt(strength / (maxf(dist, 1.0) * maxf(ship_mass, 0.001)))

## The dust's velocity at `offset` from the centre, moving at `speed`: the way
## Vector2.orthogonal() turns (the way Playtest.park_near_planet orbits), or back for `retro`.
static func dust_velocity(offset: Vector2, speed: float, retro: bool) -> Vector2:
	var along := offset.normalized().orthogonal()
	return (-along if retro else along) * speed

static func in_band(dist: float, body_radius: float) -> bool:
	return dist >= body_radius * BAND_INNER and dist <= body_radius * BAND_OUTER

## Is a ship moving at `rel_velocity` (relative to the planet) in step with dust moving at
## `dust_v`?
static func is_in_step(rel_velocity: Vector2, dust_v: Vector2) -> bool:
	return rel_velocity.distance_to(dust_v) <= dust_v.length() * TOLERANCE

## The size, as a multiple of its authored radius, a body of `authored` radius has far below.
static func far_scale(authored: float) -> float:
	if authored <= 0.0:
		return 1.0
	var far := FAR_FIT_PX * sqrt(authored / FAR_REF_RADIUS)
	return minf(far / authored, 1.0)

## The size, as a multiple of its authored radius, at `d` depth for a body that is `far`
## (far_scale) far below. Geometric, so each second of sinking grows it by the same factor.
static func scale_for(d: float, far: float) -> float:
	return pow(far, 1.0 - clampf(d, 0.0, 1.0))

## Where a ship `offset` from the centre, moving at `rel_velocity` relative to it, is carried
## when the planet grows by `factor`: out with the ground under it, and at the speed that keeps
## the same orbit (mass grows with the square of the radius, so orbital speed grows with the
## root of the factor). Returns [offset, rel_velocity].
static func carry(offset: Vector2, rel_velocity: Vector2, factor: float) -> Array[Vector2]:
	return [offset * factor, rel_velocity * sqrt(factor)]

## The zoom factor (on the flight zoom `base_zoom`) that frames a gap of `gap` world px to the
## planet's surface in FRAME_GAP_PX screen px.
static func outlook_for(gap: float, base_zoom: float) -> float:
	if gap <= 0.0 or base_zoom <= 0.0:
		return 1.0
	return clampf(FRAME_GAP_PX / gap / base_zoom, MIN_OUTLOOK, 1.0)

## In orbit the camera stays at the flight zoom until the ship is out in the field's last
## EDGE_ZONE share, where it pulls back toward deep space (0 inside, 1 at the edge).
static func edge_share(dist: float, field: float) -> float:
	if field <= 0.0:
		return 1.0
	return smoothstep(field * (1.0 - EDGE_ZONE), field, dist)

# --- Play ------------------------------------------------------------------------------------

## A new game or a load: a ship between this planet's grown ground and its grown band (it was
## in orbit, or landed, when saved) finds the planet in orbit, nothing moved; anything else -
## including a ship that was passing through the ghost - starts far below.
func restore() -> void:
	if planet == null:
		return
	var ship := _ship()
	var inside := false
	if ship:
		var dist := ship.global_position.distance_to(planet.global_position)
		var full := planet.authored_radius()
		inside = dist >= full * planet.collision_radius_ratio and dist <= full * BAND_OUTER
	_set_layer(Layer.ORBIT if inside else Layer.FAR)

func _ship() -> Ship:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("ship") as Ship

static func _flying(ship: Ship) -> bool:
	return ship.state_machine != null and ship.state_machine.current_state is FlyingState

func _physics_process(dt: float) -> void:
	if not _started or planet == null:
		return
	in_step = false
	dust_dv = INF
	watching = false
	leading = false
	var ship := _ship()
	if ship == null or ship.is_gone():
		if layer == Layer.SURFACING:
			_surface(dt)
		return
	var offset := ship.global_position - planet.global_position
	var dist := offset.length()
	var rel := ship.linear_velocity - planet.linear_velocity
	var flying := _flying(ship)
	watching = dist <= planet.field_radius()
	leading = watching and leads(get_tree(), ship.global_position) == self
	_ship_local = to_local(ship.global_position)
	if flying and leading and in_band(dist, planet.radius):
		var speed := circular_speed(planet._get_gravity_strength(), dist, ship.mass)
		var dust := dust_velocity(offset, speed, planet.retrograde)
		dust_dv = rel.distance_to(dust)
		in_step = is_in_step(rel, dust)

	if depth > 0.0:
		_fade_crew(pow(1.0 - depth, DEEP_FADE))
		_crew_faded = true

	match layer:
		Layer.FAR:
			var was := depth
			if in_step:
				depth = minf(depth + dt / SINK_TIME, 1.0)
			elif depth > 0.0:
				depth = maxf(depth - dt / RISE_TIME, 0.0)
			if depth != was:
				# Carry the ship with the ground only while it rides the band; one that has
				# flown out of it just watches the planet settle back
				_resize(ship if (flying and leading and in_band(dist, planet.radius)) else null)
				if depth >= 1.0:
					_set_layer(Layer.ORBIT)
					Sfx.play(&"discovery")
					EventBus.action_message_changed.emit("IN ORBIT · %s" % planet.planet_name.to_upper())
		Layer.ORBIT:
			if not watching:
				_set_layer(Layer.SURFACING)
		Layer.SURFACING:
			_surface(dt)

	# Far below the body fits the screen as it is: the camera pulls back only once it grows,
	# and in orbit only out at the field's edge, on the way back up to deep space
	if flying and leading and ship.camera and depth > 0.0:
		var gap := dist - planet.radius * planet.collision_radius_ratio
		var look := outlook_for(gap, ship.camera.flight_zoom()) if dist > planet.radius * 1.05 else 1.0
		if layer != Layer.FAR:
			look = lerpf(1.0, look, edge_share(dist, planet.field_radius()))
		ship.camera.request_outlook(look)

func _surface(dt: float) -> void:
	depth = maxf(depth - dt / SHRINK_TIME, 0.0)
	# The ship that has just flown out of the orbit rises with it: carried in as the layer
	# shrinks, it surfaces just outside the small body
	var ship := _ship()
	var carried: Ship = null
	if ship and not ship.is_gone() and _flying(ship) \
			and ship.global_position.distance_to(planet.global_position) <= planet.field_radius() * CARRY_REACH:
		carried = ship
	_resize(carried)
	if depth <= 0.0:
		_set_layer(Layer.FAR)

## Size the planet for `depth`. With a `ship`, carry it out (or in) with the ground under it.
func _resize(ship: Ship) -> void:
	var before := planet.size_scale
	var after := scale_for(depth, _far())
	if is_equal_approx(before, after):
		return
	planet.set_size_scale(after)
	_spread_deep()
	if ship == null:
		return
	var moved := carry(ship.global_position - planet.global_position,
			ship.linear_velocity - planet.linear_velocity, after / before)
	var pos := planet.global_position + moved[0]
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(ship.global_rotation, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, planet.linear_velocity + moved[1])
	ship.global_position = pos

func _set_layer(next: Layer) -> void:
	layer = next
	match next:
		Layer.FAR:
			depth = 0.0
		Layer.ORBIT:
			depth = 1.0
	planet.set_size_scale(scale_for(depth, _far()))
	_spread_deep()
	# Far below (and while it sinks back) the ship passes through; in orbit it is solid ground
	planet.ghost = next != Layer.ORBIT
	var core := planet.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if core:
		core.set_deferred(&"disabled", planet.ghost)

## Deep space spreads with the zoom: each deep-space child keeps its far-below offset, times
## how much the body has grown since, and fades as the ship sinks. Far below it is back where
## it was (and where the day's orbit puts it from then on).
func _spread_deep() -> void:
	var grown := planet.size_scale / _far()
	if depth <= 0.0 and _crew_faded:
		_fade_crew(1.0)
		_crew_faded = false
	for child in planet.get_children():
		var deep := child as Node2D
		if deep == null or not deep.is_in_group(&"deep_space"):
			continue
		if depth <= 0.0:
			if _deep_far.has(deep):
				deep.position = _deep_far[deep]
				_deep_far.erase(deep)
			deep.modulate.a = 1.0
			continue
		if not _deep_far.has(deep):
			_deep_far[deep] = deep.position
		deep.position = (_deep_far[deep] as Vector2) * grown
		deep.modulate.a = pow(1.0 - depth, DEEP_FADE)

## The crew fly their shifts up in deep space (CrewShip: collisionless ghosts), so from the
## orbit layer they fade with it.
func _fade_crew(alpha: float) -> void:
	for crew in get_tree().get_nodes_in_group(&"crew_ships"):
		(crew as CanvasItem).modulate.a = alpha

func _far() -> float:
	return far_scale(planet.authored_radius())

## Of the descent fields `pos` is in, the innermost (a moon's, inside its planet's), or null.
static func leads(tree: SceneTree, pos: Vector2) -> PlanetDescent:
	var best: PlanetDescent = null
	var best_field := INF
	for n in tree.get_nodes_in_group(&"planet_descents"):
		var d := n as PlanetDescent
		if d == null or d.planet == null:
			continue
		var field := d.planet.field_radius()
		if pos.distance_to(d.planet.global_position) <= field and field < best_field:
			best = d
			best_field = field
	return best

## What the HUD shows under the speed while the ship is in a descent planet's field, or "".
static func readout(tree: SceneTree) -> String:
	for n in tree.get_nodes_in_group(&"planet_descents"):
		var d := n as PlanetDescent
		if d == null or not d.leading:
			continue
		if d.layer == Layer.ORBIT:
			return "IN ORBIT"
		if d.in_step:
			return "IN STEP %d%%" % roundi(d.depth * 100.0)
		if d.dust_dv < INF:
			return "SCRAP DV %d" % roundi(d.dust_dv)
		if d.depth > 0.0:
			return "RISING %d%%" % roundi(d.depth * 100.0)
	return ""

func _process(_dt: float) -> void:
	if not _started or planet == null:
		return
	# Draw only while the ship is near enough to see the dust
	var ship := _ship()
	if ship == null or ship.global_position.distance_to(planet.global_position) > planet.field_radius() * 2.5:
		if visible:
			visible = false
		return
	visible = true
	# A body with orbital scrap draws no motes: nothing to move (the marker still redraws)
	if scrap_ring:
		queue_redraw()
		return
	var mass := ship.mass
	var strength := planet._get_gravity_strength()
	for i in _motes.size():
		var m := _motes[i]
		var dist := planet.radius * lerpf(BAND_INNER, BAND_OUTER, m.y)
		var w := circular_speed(strength, dist, mass) / dist
		# Vector2.orthogonal() turns the angle backwards on screen, so prograde dust counts down
		m.x = wrapf(m.x + (w if planet.retrograde else -w) * _dt, 0.0, TAU)
		_motes[i] = m
	queue_redraw()

func _draw() -> void:
	if planet == null:
		return
	var r := planet.radius
	var ship := _ship()
	# Sized on screen, not in the world, so the dust reads the same at any zoom
	var px := 1.0 / ship.camera.zoom.x if ship and ship.camera else 1.0
	var mote := MOTE_PX * px
	var dust := Color(Colors.MUSTARD_PALE, 0.9 if layer != Layer.ORBIT else 0.6)
	for i in (0 if scrap_ring else clampi(int(r * MOTES_PER_PX), MIN_MOTES, MOTES)):
		var m := _motes[i]
		var p := Vector2.from_angle(m.x) * r * lerpf(BAND_INNER, BAND_OUTER, m.y)
		var s := mote * m.z
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), dust)
	if not leading or layer == Layer.ORBIT:
		return
	# Round the ship: blue while in step, and the depth so far
	var ring := MARKER_PX * px
	if in_step:
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 1000.0 * 8.0)
		draw_arc(_ship_local, ring, 0.0, TAU, 48, Color(Colors.BLUE, pulse), 2.0 * px)
	if depth > 0.0:
		draw_arc(_ship_local, ring + 4.0 * px, -PI / 2.0, -PI / 2.0 + TAU * depth, 48, Colors.MUSTARD, 2.0 * px)
