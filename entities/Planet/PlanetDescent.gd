extends Node2D
class_name PlanetDescent

## Descending into a planet by falling into step with its dust (the Descent Lab's "pull + dust
## lock"). A child of the Planet (or moon) it works on, added by Planet for `descent_enabled`:
## every Body but the Sun. What sits on or round the ground (ore, lodged Freight such as the
## buried artifact, the hauler wreck) rides with it as it grows and shrinks.
##
## A moon sits inside its planet's field. Where fields nest, the innermost one with the ship in
## it leads (leads): only it sinks the ship and reads out on the HUD.
##
## The planet has a depth, from 0 (far below) to 1 (in orbit):
## - Far below, it is shrunk to fit the screen (far_scale: the giants biggest, the moons
##   smallest) and the ship passes straight through it (Planet.ghost): no collision, no landing.
##   It doesn't pull: deep space is flat, and the body's pull comes in with the depth
##   (pull_for), whole only in orbit.
## - A ring of dust orbits it, between band_inner and band_outer radii, at the circular speed
##   for its distance, the way the planet's own laps go.
## - While the ship is in the band and moving with the dust (inside tolerance of the dust's
##   velocity) with its fins out (fins_out: both strafes held, no thrust, so the side jets
##   cancel and the vanes drag against the ring's grit: the Descent Gate Lab's pick), the
##   planet sinks the ship toward it: depth rises over SINK_TIME, eased in and
##   out (sink_depth), the planet grows back toward its authored size, and the ship is carried
##   out with the ground under it (carry) so it stays in step. Once begun, the sink always runs
##   through to orbit (Layer.SINKING): letting go of the fins doesn't leave the ship between
##   layers.
## - At depth 1 the ship is in orbit: the planet is its authored size, solid, and can be landed
##   on. Flying out past the band's outer edge and RISE_PAD radii more starts the rise
##   (rise_from, rise_depth), and once begun it always runs through to far below over
##   RISE_TIME (Layer.RISING), carrying the ship as the layer shrinks: turning back doesn't
##   stop it part-way.
## What sits on the ground (ore, lodged Freight, the hauler wreck) follows it; what orbits it
## (the Gates) stays where it is.
##
## The camera never zooms for any of this: the layer's own growing and shrinking is the
## zoom. Sinking, the body and its scrap grow round the ship; leaving, they shrink round it.
##
## Two layers, then: deep space and, under it, each body's orbit. Deep space holds what is
## outside the body's pull at full size - a space station (the planet's children in the
## "deep_space" group) and loose scrap (OrbitalRingSpawner.Layer.DEEP) - and as the ship sinks
## it rushes outward with the zoom and fades. The orbit layer holds the body and its orbital
## scrap (OrbitalRingSpawner.Layer.ORBIT): what the ship falls into step with, specks from far
## below. A body with no orbital scrap shows dust motes in its place. Flying out of the orbit
## shrinks the layer back round the ship, carrying it, so it surfaces just outside the small
## body it left (the Orbit Shift Lab's picks: Match, eased in; Rise with distance out).
##
## Far below, the body looks far off (the Far Body Lab's picks):
## - Parallax: its layer moves against deep space at FAR_PARALLAX of the ship's speed, easing
##   to 1 in orbit. The body is shifted toward the ship by (1 - parallax) of the ship's offset
##   from where its orbit puts it (parallax_shift), so the ship moves across it slower than
##   across the scrap beside it. Everything about falling into step happens in the layer's own
##   space: the ship's velocity against the layer is its velocity times the parallax, and the
##   pull is divided by it (PlanetGravityField), so an orbit round a far body is the same orbit
##   it would be at full rate. In step at half rate, the ship crosses deep space twice as fast
##   as the scrap it matches. What orbits the body (SRV-7, the Gates) is shifted back, so only
##   the layer moves.
## - Haze: the disc and its orbital scrap are washed toward the night (HAZE_FAR), clearing as
##   the ship sinks (PlanetVisual.haze).
## - Draw order: far below, the layer draws under everything in deep space (FAR_Z).
##
## A save keeps which bodies are in orbit (in_orbit) and a load puts them back (set_orbits). One
## from before that goes by where the ship is: inside a planet's grown band starts it in orbit (restore).

## Far below, a body Sonder's size (FAR_REF_RADIUS) is FAR_FIT_PX in radius: about the
## half-height of the screen at the flight zoom (720 / 1.2 / 2 = 300), so it nearly fills it.
## Smaller ones shrink less than in proportion (the root), so a moon is still a moon beside
## its planet but never a speck.
const FAR_FIT_PX := 280.0
const FAR_REF_RADIUS := 6400.0
## The dust band, as multiples of the planet's current radius: the default for a body without
## its own (Planet.descent_band). Static vars, not consts, so the dev panel's DESCENT section
## can tune them live.
static var band_inner := 1.1
static var band_outer := 2.0
## How close to the dust's velocity counts as in step: this share of the dust's speed.
static var tolerance := 0.6
## The share of its pull a body has far below; it eases to whole with the depth (pull_for).
static var far_pull := 0.0
## Seconds from far below to in orbit, once the sink has begun, eased (sink_depth).
const SINK_TIME := 3.0
## Rising out of orbit starts RISE_PAD body radii past the band's outer edge (rise_from), so the
## ship can work the whole band without slipping out, and takes RISE_TIME seconds, eased like
## the sink (sink_depth), so the carry starts and settles gently instead of stopping dead at
## the top. RISE_SPAN is how far past that the rise depth reads 0 (rise_depth).
const RISE_PAD := 0.5
const RISE_SPAN := 0.7
const RISE_TIME := 3.0
## Most dust motes drawn round a body in orbit; fewer round a small one (MOTES_PER_PX of radius).
const MOTES := 900
const MOTES_PER_PX := 0.6
const MIN_MOTES := 60
## A dust mote's size in screen px (times its own 0.6-1.4).
const MOTE_PX := 3.0
## Deep-space contents fade as (1 - depth) to this power (OrbitalRingSpawner.DEEP_FADE too).
const DEEP_FADE := 1.6
## Leaving the orbit carries the ship up with the shrinking layer only while it is within
## this many field radii: one moved far off another way (a Gate, a warp) is left alone.
const CARRY_REACH := 1.5
## How fast the layer moves against deep space far below, as a share of the ship's speed.
const FAR_PARALLAX := 0.5
## The parallax holds exactly out to this many times the field's reach in the layer's own
## space (field radius / parallax), then eases off to a fixed shift twice that far.
const PARALLAX_NEAR := 1.15
## How far the disc and its orbital scrap are washed toward the night far below.
const HAZE_FAR := 0.62
## Orbital scrap is washed by this share of the haze (it is darker to start with).
const SCRAP_HAZE := 0.55
## The body's z far below (under deep space: scrap at 0, SRV-7) and in orbit.
const FAR_Z := -2
const ORBIT_Z := 1

## SINKING and RISING are the two ways between, each always run through once begun.
enum Layer { FAR, ORBIT, RISING, SINKING }

var planet: Planet = null
var layer := Layer.FAR
var depth := 0.0
## The ship is in the band and moving with the dust, this step.
var in_step := false
## What the in-step check saw this step, for the dev panel's readout: the ship's velocity
## against the layer, the dust's, and the ship's distance in body radii.
var rel_v := Vector2.ZERO
var dust_v := Vector2.ZERO
var dist_ratio := 0.0
## The ship has its fins out (fins_out), this step.
var fins := false
## The ship is inside this planet's gravity field, this step.
var watching := false
## This is the innermost descent field the ship is in, this step (leads).
var leading := false
## The body has orbital scrap (OrbitalRingSpawner.Layer.ORBIT) to match instead of dust.
var scrap_ring := false
## How far through the sink the ship is, 0..1 (depth is this, eased).
var _sink := 0.0
## This body has faded the crew (deep space) on its way down, to bring back far below.
var _crew_faded := false

## Each mote: [angle, band fraction 0..1, size]. Rolled from this planet's own RNG.
var _motes: Array[Vector3] = []
var _rng := RandomNumberGenerator.new()
var _started := false

func _ready() -> void:
	add_to_group(&"planet_descents")
	planet = get_parent() as Planet
	z_index = 1  # over the planet disc, with the ore seams
	if planet == null:
		push_error("PlanetDescent must be a child of a Planet")
		return
	# Placed before anything reads where the body is this step (its pull, its scrap); a
	# planet's before its moons', which are placed against it
	process_physics_priority = -9 if planet.is_moon() else -10
	# Its z is its own (FAR_Z or ORBIT_Z), not added to its planet's
	planet.z_as_relative = false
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

## A body's band (inner, outer) in body radii: its own `band`, or the default for Vector2.ZERO.
static func band_or_default(band: Vector2) -> Vector2:
	return Vector2(band_inner, band_outer) if band == Vector2.ZERO else band

## `body`'s band (Planet.descent_band, or the default).
static func band_of(body: Planet) -> Vector2:
	return band_or_default(body.descent_band if body else Vector2.ZERO)

static func in_band(dist: float, body_radius: float, band := Vector2.ZERO) -> bool:
	# The default straight from its doubles: a Vector2 is single precision
	var lo: float = band_inner if band == Vector2.ZERO else band.x
	var hi: float = band_outer if band == Vector2.ZERO else band.y
	return dist >= body_radius * lo and dist <= body_radius * hi

## Is a ship moving at `rel_velocity` (relative to the planet) in step with dust moving at
## `dust_v`?
static func is_in_step(rel_velocity: Vector2, dust_v: Vector2) -> bool:
	return rel_velocity.distance_to(dust_v) <= dust_v.length() * tolerance

## The size, as a multiple of its authored radius, a body of `authored` radius has far below.
static func far_scale(authored: float) -> float:
	if authored <= 0.0:
		return 1.0
	var far := FAR_FIT_PX * sqrt(authored / FAR_REF_RADIUS)
	return minf(far / authored, 1.0)

## The size far below for `body` itself: far_scale, times its own far_zoom, never past whole.
static func far_scale_of(body: Planet) -> float:
	return minf(far_scale(body.authored_radius()) * body.far_zoom, 1.0)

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

## Fins out: both strafes held and no thrust either way. The side jets cancel, so the ship
## holds its line, and the vanes spread to drag against the ring's grit.
static func fins_out(ship: Ship) -> bool:
	return ship.want_strafe_left and ship.want_strafe_right \
		and not ship.want_thrust and not ship.want_reverse_thrust

## How far through the sink a rising ship is after `dt`, from `sink`: a whole rise in RISE_TIME.
static func rise_step(sink: float, dt: float) -> float:
	return maxf(sink - dt / RISE_TIME, 0.0)

## How far through the sink a sinking ship is after `dt`, from `sink`: a whole one in SINK_TIME.
static func sink_step(sink: float, dt: float) -> float:
	return minf(sink + dt / SINK_TIME, 1.0)

## Does the sink begin: in step with the fins out.
static func starts_sink(step: bool, fins_spread: bool) -> bool:
	return step and fins_spread

## The depth `t` of the way through a sink (or a fall back): eased in and out, so it starts and
## settles gently.
static func sink_depth(t: float) -> float:
	return smoothstep(0.0, 1.0, t)

## Where, in body radii, the rise out of orbit starts round a band whose outer edge is
## `band_out` radii: RISE_PAD past it.
static func rise_from(band_out: float) -> float:
	return band_out + RISE_PAD

## The depth for a ship `x` body radii from the centre of a body whose rise starts `from` radii
## out (rise_from): 1 inside it, falling to 0 RISE_SPAN radii past it.
static func rise_depth(x: float, from: float) -> float:
	return 1.0 - clampf((x - from) / RISE_SPAN, 0.0, 1.0)

## The share of its pull a body has at `d` depth: far_pull far below, whole in orbit.
static func pull_for(d: float) -> float:
	return lerpf(far_pull, 1.0, clampf(d, 0.0, 1.0))

## How strongly the body's gravity rings show at `d` depth: none far below, whole in orbit,
## the mirror of how deep space fades (DEEP_FADE), so the two cross over.
static func ring_fade_for(d: float) -> float:
	return pow(clampf(d, 0.0, 1.0), DEEP_FADE)

## How fast the layer moves against deep space at `d` depth: FAR_PARALLAX far below, 1 in orbit.
static func parallax_for(d: float) -> float:
	return lerpf(FAR_PARALLAX, 1.0, clampf(d, 0.0, 1.0))

## How far toward the ship a body with `parallax` is shifted, for a ship `from_true` from where
## its orbit puts it. Out to `near` it is (1 - parallax) of the whole offset, so the ship moves
## across the layer at `parallax` of its speed; past it the shift eases off to a fixed one
## (twice `near` at most), so a body never trails the ship across the system.
static func parallax_shift(from_true: Vector2, parallax: float, near: float) -> Vector2:
	var d := from_true.length()
	if d <= 0.0 or parallax >= 1.0:
		return Vector2.ZERO
	var reach := d
	if d > near and near > 0.0:
		reach = near + near * (1.0 - exp(-(d - near) / near))
	return from_true / d * reach * (1.0 - parallax)

## How far from where its orbit puts a body (with `parallax`, holding exactly out to `near`) a
## ship has to be to see it `seen` away: the inverse of parallax_shift along one line. Inside
## `near` it is just `seen` over the parallax.
static func true_distance(seen: float, parallax: float, near: float) -> float:
	if parallax >= 1.0 or seen <= 0.0:
		return maxf(seen, 0.0)
	var lo := seen
	var hi := seen / parallax + near * 4.0
	for i in 40:
		var mid := (lo + hi) * 0.5
		if mid - parallax_shift(Vector2(mid, 0.0), parallax, near).x < seen:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5

## How far the disc is washed toward the night at `d` depth.
static func haze_for(d: float) -> float:
	return HAZE_FAR * (1.0 - clampf(d, 0.0, 1.0))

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
		inside = dist >= full * planet.collision_radius_ratio and dist <= full * band_of(planet).y
	_set_layer(Layer.ORBIT if inside else Layer.FAR)

## The bodies in their orbit layer now (Planet.save_key), for a save.
static func in_orbit(tree: SceneTree) -> PackedStringArray:
	var keys := PackedStringArray()
	for n in tree.get_nodes_in_group(&"planet_descents"):
		var d := n as PlanetDescent
		if d and d.planet and d.layer == Layer.ORBIT:
			keys.append(d.planet.save_key())
	return keys

## A load: the bodies `keys` names in orbit and the rest far below, whatever the ship is near.
## A planet before its moons, which are placed against it.
static func set_orbits(tree: SceneTree, keys: PackedStringArray) -> void:
	for moons in [false, true]:
		for n in tree.get_nodes_in_group(&"planet_descents"):
			var d := n as PlanetDescent
			if d and d.planet and d.planet.is_moon() == moons:
				d._set_layer(Layer.ORBIT if d.planet.save_key() in keys else Layer.FAR)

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
	fins = false
	watching = false
	leading = false
	var ship := _ship()
	if ship == null or ship.is_gone():
		_place(null)
		if layer == Layer.RISING:
			_rise(null, dt)
		elif layer == Layer.SINKING:
			_sink_in(null, dt)
		return
	_place(ship)
	var offset := ship.global_position - planet.global_position
	var dist := offset.length()
	# Against the layer, in its own space
	var rel := ship.linear_velocity * planet.parallax - planet.linear_velocity
	var flying := _flying(ship)
	watching = dist <= planet.field_radius()
	leading = watching and leads(get_tree(), ship.global_position) == self
	rel_v = rel
	dist_ratio = dist / maxf(planet.radius, 1.0)
	dust_v = dust_velocity(offset, circular_speed(planet._get_gravity_strength(), dist, ship.mass), planet.retrograde)
	if flying and leading and in_band(dist, planet.radius, planet.descent_band):
		in_step = is_in_step(rel, dust_v)
		fins = fins_out(ship)

	if depth > 0.0:
		_fade_crew(pow(1.0 - depth, DEEP_FADE))
		_crew_faded = true

	match layer:
		Layer.FAR:
			if starts_sink(in_step, fins):
				_set_layer(Layer.SINKING)
				_sink_in(ship, dt)
		Layer.SINKING:
			_sink_in(ship, dt)
		Layer.ORBIT:
			if _leaving(ship):
				_set_layer(Layer.RISING)
				_rise(ship, dt)
		Layer.RISING:
			_rise(ship, dt)

## The flying ship carried with the layer as it grows or shrinks: one moved far off another way
## (a Gate, a warp), or not flying, isn't, and the layer just changes round it on its own.
func _carried(ship: Ship) -> Ship:
	if ship == null or ship.is_gone() or not _flying(ship):
		return null
	if ship.global_position.distance_to(planet.global_position) > planet.field_radius() * CARRY_REACH:
		return null
	return ship

## Sinking: runs on through to orbit whatever the ship does, carrying it out with the ground.
func _sink_in(ship: Ship, dt: float) -> void:
	_sink = sink_step(_sink, dt)
	depth = sink_depth(_sink)
	_resize(_carried(ship))
	if depth >= 1.0:
		_set_layer(Layer.ORBIT)
		Sfx.play(&"discovery")
		EventBus.action_message_changed.emit("IN ORBIT · %s" % planet.planet_name.to_upper())

## In orbit, does the ship start to rise: it has flown out past the band and its padding
## (rise_from), or been moved off out of it another way. Round a moon inside this field,
## or landed, docked or aboard inside it, it stays in orbit.
func _leaving(ship: Ship) -> bool:
	if ship == null or ship.is_gone():
		return false
	var dist := ship.global_position.distance_to(planet.global_position)
	if not _flying(ship):
		return dist > planet.field_radius()
	if watching and not leading:
		return false
	return rise_depth(dist / planet.radius, rise_from(band_of(planet).y)) < 1.0

## Rising: runs on through to far below whatever the ship does, carrying it in as the layer
## shrinks, so it surfaces just outside the small body.
func _rise(ship: Ship, dt: float) -> void:
	_sink = rise_step(_sink, dt)
	depth = sink_depth(_sink)
	_resize(_carried(ship))
	if depth <= 0.0:
		_set_layer(Layer.FAR)

## Size the planet for `depth`. With a `ship`, carry it out (or in) with the ground under it.
func _resize(ship: Ship) -> void:
	var before := planet.size_scale
	var after := scale_for(depth, _far())
	if is_equal_approx(before, after):
		return
	# Where the ship is in the layer, and how it moves against it, before the layer grows
	var offset := ship.global_position - planet.global_position if ship else Vector2.ZERO
	var rel := ship.linear_velocity * planet.parallax - planet.linear_velocity if ship else Vector2.ZERO
	planet.set_size_scale(after)
	_spread_deep()
	if ship == null:
		# Nothing carried, but the body is still shifted toward wherever the ship is
		_place(_ship())
		return
	var moved := carry(offset, rel, after / before)
	put_ship(ship, moved[0], moved[1], ship.global_rotation)

## Put `ship` `offset` from the body as the ship sees it, moving at `rel_velocity` against its
## layer (both in the layer's own space), and the body where that puts it. The ship goes as far
## from where the orbit puts the body as it takes to see it there (true_distance), and moves
## through deep space at `rel_velocity` over the parallax.
func put_ship(ship: Ship, offset: Vector2, rel_velocity: Vector2, rotation: float) -> void:
	var p := parallax_for(depth)
	var near := planet.field_radius() / p * PARALLAX_NEAR
	var pos := _true_global() + offset.normalized() * true_distance(offset.length(), p, near)
	var was := ship.global_position
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rotation, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, planet.linear_velocity + rel_velocity / p)
	ship.global_position = pos
	ship.rotation = rotation
	ship.carried(pos - was)
	_place(ship)

func _set_layer(next: Layer) -> void:
	layer = next
	match next:
		Layer.FAR:
			depth = 0.0
			_sink = 0.0
		Layer.ORBIT:
			depth = 1.0
			_sink = 1.0
	planet.set_size_scale(scale_for(depth, _far()))
	_spread_deep()
	_place(_ship())
	# Far below (and while it sinks back) the ship passes through; in orbit it is solid ground
	planet.ghost = next != Layer.ORBIT
	planet.z_index = ORBIT_Z if next == Layer.ORBIT else FAR_Z
	var core := planet.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if core:
		core.set_deferred(&"disabled", planet.ghost)

## Deep space spreads with the zoom: each deep-space child keeps its far-below offset, times
## how much the body has grown since, and fades as the ship sinks. Far below it is back where
## it was (and where the day's orbit puts it from then on). What orbits the body (deep space
## and the Gates alike) is shifted back by the body's parallax, so it stays where it is.
func _spread_deep() -> void:
	var grown := planet.size_scale / _far()
	if depth <= 0.0 and _crew_faded:
		_fade_crew(1.0)
		_crew_faded = false
	var back := -planet.parallax_offset
	for child in planet.get_children():
		var node := child as Node2D
		if node == null or (node is Planet and node.has_node("Descent")):
			continue
		var deep := node.is_in_group(&"deep_space")
		if not deep and node.get("_orbital_motion") == null:
			continue  # it sits on the ground and goes with it
		node.z_as_relative = false
		var rest := _rest(node)
		_put(node, (rest * grown if deep and depth > 0.0 else rest) + back)
		if deep:
			node.modulate.a = 1.0 if depth <= 0.0 else pow(1.0 - depth, DEEP_FADE)

## Shift the body toward `ship` by its parallax (none without a ship), and what orbits it back.
## The haze goes with the depth.
func _place(ship: Ship) -> void:
	if planet == null:
		return
	var p := parallax_for(depth)
	planet.parallax = p
	planet.pull_scale = pull_for(depth)
	planet.ring_fade = ring_fade_for(depth)
	var shift := Vector2.ZERO
	if ship and not ship.is_gone():
		var near := planet.field_radius() / p * PARALLAX_NEAR
		shift = parallax_shift(ship.global_position - _true_global(), p, near)
	planet.parallax_offset = shift
	# A moon's place is kept against its planet's: take the planet's shift back out
	var parent_shift := planet.parent_planet.parallax_offset if planet.parent_planet else Vector2.ZERO
	_put(planet, _rest(planet) + shift - parent_shift)
	_spread_deep()
	# Its moons are placed against its shift: put them back now, before anything this step
	# (this body's own check of which field leads) finds them dragged along with it
	for child in planet.get_children():
		var moon := child as Planet
		var moon_descent := moon.get_node_or_null("Descent") as PlanetDescent if moon else null
		if moon_descent:
			moon_descent._place(ship)
	var visual := planet.get_node_or_null("PlanetVisual")
	if visual:
		visual.set(&"haze", haze_for(depth))
		# The surface turns far below and holds still in orbit
		visual.set(&"turning", 1.0 - depth)

## Where the body's orbit puts it, with no parallax anywhere.
func _true_global() -> Vector2:
	var parent := planet.get_parent() as Node2D
	if parent == null:
		return _rest(planet)
	var parent_shift := planet.parent_planet.parallax_offset if planet.parent_planet else Vector2.ZERO
	return parent.global_position - parent_shift + _rest(planet)

## `node`'s place before any shift: where it was last put by something else (its orbit on a new
## day, a load), or where it was when first seen.
static func _rest(node: Node2D) -> Vector2:
	if not node.has_meta(&"parallax_put") or node.position != node.get_meta(&"parallax_put"):
		node.set_meta(&"parallax_rest", node.position)
	return node.get_meta(&"parallax_rest")

## Put `node` at `pos`, remembering it was put there (so _rest can tell when it is moved).
static func _put(node: Node2D, pos: Vector2) -> void:
	_rest(node)
	node.position = pos
	node.set_meta(&"parallax_put", pos)

## The crew fly their shifts up in deep space (CrewShip: collisionless ghosts), so from the
## orbit layer they fade with it.
func _fade_crew(alpha: float) -> void:
	for crew in get_tree().get_nodes_in_group(&"crew_ships"):
		(crew as CanvasItem).modulate.a = alpha

func _far() -> float:
	return far_scale_of(planet)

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
		if d.layer == Layer.RISING:
			return "RISING %d%%" % roundi((1.0 - d.depth) * 100.0)
		if d.layer == Layer.SINKING:
			return "SINKING %d%%" % roundi(d.depth * 100.0)
		if d.in_step:
			return "IN STEP"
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
	# A body with orbital scrap draws no motes: nothing to move or draw
	if scrap_ring:
		return
	var mass := ship.mass
	var strength := planet._get_gravity_strength()
	var band := band_of(planet)
	for i in _motes.size():
		var m := _motes[i]
		var dist := planet.radius * lerpf(band.x, band.y, m.y)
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
	var dust := Color(Colors.MUSTARD_PALE.lerp(Colors.SPACE_BG, haze_for(depth) * SCRAP_HAZE), 0.9 if layer != Layer.ORBIT else 0.6)
	var band := band_of(planet)
	for i in (0 if scrap_ring else clampi(int(r * MOTES_PER_PX), MIN_MOTES, MOTES)):
		var m := _motes[i]
		var p := Vector2.from_angle(m.x) * r * lerpf(band.x, band.y, m.y)
		var s := mote * m.z
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), dust)
