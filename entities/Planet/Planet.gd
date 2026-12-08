extends RigidBody2D
class_name Planet

## Planet entity with OrbitalMotion, gravity field (Area2D), visual rendering,
## and minimap tracking. parent_planet reference enables moon orbits.
## PlanetType drives appearance; PlanetRole drives lore/trade context.

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")

## Planet types that determine appearance and behavior
enum PlanetType {SUN, GAS_GIANT, ICE_GIANT, EARTH_LIKE, ROCKY, WATER, ICE, BARREN}

## Planet roles that determine lore/cultural significance
enum PlanetRole {NONE, FRONTIER, INDUSTRIAL, RESEARCH, MILITARY, HOMEWORLD}
 
@export var planet_name: String = "Unnamed Planet" ## Name of zthe planet for identification
@export var radius: float = 160.0
## Converts mass to pull. It cancels out of surface_gravity() - _derived_mass()
## divides by it - so changing it rescales the mass numbers without changing how any
## Body reads or pulls. Density is the dial that moves gravity.
@export var gravitational_constant: float = 4.0
@export var color: Color = Colors.PLANET_DEFAULT: set = _set_color
@export var density_trim: float = 1.0 ## Deviation from this class's DENSITY; 1.0 unless the Body is genuinely unusual

# Planet type properties
@export var planet_type: PlanetType = PlanetType.ROCKY
## Its own painted face (PlanetVisual), in place of the craters rolled for every other body.
@export var surface: PlanetSurface
@export var planet_role: PlanetRole = PlanetRole.NONE
@export_range(0.0, 1.0) var habitability: float = 0.0 ## 0.0 = uninhabitable, 1.0 = ideal for life
@export_range(0.0, 1.0) var collision_radius_ratio: float = 1.0 ## Collision radius as ratio of visual radius (gas giants have smaller cores)
@export var gravity_radius_multiplier: float = 3.0 ## How far the gravity field extends (multiplier of planet radius)

# Orbital parameters (passed to OrbitalMotion component)
@export var orbital_distance: float = 500.0 # Distance from parent planet center
@export var period_days: int = 0 # Whole days per lap (0 = holds still)
@export var retrograde: bool = false # Laps the other way round
@export var initial_angle: float = 0.0 # Angle on day 0, in radians
@export var eccentricity: float = 0.0 # 0.0 for circular, >0.0 for elliptical (0.0-1.0)
@export var enable_orbiting: bool = true # Toggle to enable/disable orbiting
@export var show_orbit_path: bool = true: set = _set_show_orbit_path # Toggle to show/hide orbit visualization
@export var show_gravity_rings: bool = true: set = _set_show_gravity_rings
## The ship descends into this Body by falling into step with its dust (PlanetDescent): far
## below it is a ghost the ship flies through, and in orbit it grows and is solid. Set on every
## planet and moon in the home system, never the Sun.
@export var descent_enabled := false
## How much bigger than PlanetDescent.far_scale this body looks far below, in deep space (never
## past its authored size): 1 for most, 2 for Rook, so SRV-7's own moon fills more of the sky.
@export var far_zoom := 1.0
## This body's own descent band (inner, outer), in body radii: where its dust or orbital scrap
## circles. Zero for the shared default (PlanetDescent.band_inner/band_outer); Rook's is wider.
@export var descent_band := Vector2.ZERO
@onready var gravity_field: Area2D = $"GravityField"
@onready var orbit_visual: OrbitVisual = $"OrbitVisual"
@onready var gravity_field_visual: GravityFieldVisual = $GravityField/CollisionShape2D/GravityFieldVisual

## Surface gravity readouts divide by this (px/s^2 per unit mass) to show G.
const STANDARD_GRAVITY := 50.0
## How dense each class of Body is, against EARTH_LIKE. Surface pull works out as
## density * sqrt(radius), so a wider Body always outweighs a narrower one
## of the same stuff and the big worlds are the ones that pull hard. The spread is narrow
## on purpose: a Body's size already carries most of the difference, and a wide density
## spread on top of it pushes the heavy end past landable. SUN is the exception
## and says so: a star's radius is squeezed down to something the player can fly around,
## so its mass has to carry the weight its size no longer can.
const DENSITY := {
	PlanetType.SUN: 2.7,
	PlanetType.GAS_GIANT: 0.8,
	PlanetType.ICE_GIANT: 0.82,
	PlanetType.EARTH_LIKE: 1.0,
	PlanetType.ROCKY: 0.97,
	PlanetType.WATER: 0.92,
	PlanetType.ICE: 0.88,
	PlanetType.BARREN: 0.95,
}
## The Body the rest of the system is weighed against: an EARTH_LIKE world this wide
## reads REFERENCE_GRAVITY at the surface. TERRA-0 is that world, and it sits just under
## the weight the ship can still arrest a descent against.
const REFERENCE_RADIUS := 4400.0
const REFERENCE_GRAVITY := 5.2
## Pull grows with the square root of radius, not with radius itself. The system spans
## 448 px to 9000 px, and over a spread that wide a straight line cannot hold both ends:
## anything heavy enough to be felt on a small Body puts the big ones past the pull the
## ship can arrest a descent against, and they stop being landable at all. The root keeps
## a wider Body heavier while pulling the two ends close enough to both be flyable.
const RADIUS_EXPONENT := 0.5

## Dev-only scale on every Body's pull at once, for tuning gravity by feel from the dev
## panel's GRAVITY section. A real session never moves it off 1.0.
static var dev_gravity_scale := 1.0
## How many ore seams a planet grows, and how many a moon grows (moon seams are rich).
const ORE_COUNT := Vector2i(6, 8)
const MOON_ORE_COUNT := Vector2i(3, 4)

var parent_planet: Planet = null
## The radius this Body was authored with. `radius` is this times `size_scale`: a Body you can
## descend into (PlanetDescent) grows as the ship sinks toward it, and shrinks back after.
var base_radius := 0.0
var size_scale := 1.0
## set_size_scale changed `radius`: what sits on or around the ground follows it out.
signal resized
## True while the ship passes through this Body instead of meeting it (PlanetDescent's far-below
## layer). Its pull inside the radius then falls off toward the centre (PlanetGravityField).
var ghost := false:
	set(v):
		ghost = v
		if gravity_field_visual:
			gravity_field_visual.queue_redraw()
## How strongly this Body's gravity rings show, 0..1. A descent body fades them in as the ship
## sinks into its orbit and out as it rises (PlanetDescent.ring_fade_for); others keep 1.
var ring_fade := 1.0:
	set(v):
		if is_equal_approx(v, ring_fade):
			return
		ring_fade = v
		if gravity_field_visual:
			gravity_field_visual.queue_redraw()
## How fast this Body's layer moves against deep space, as a share of the ship's speed: below
## 1 far below (PlanetDescent.parallax_for). Its pull is divided by it (PlanetGravityField), so
## an orbit in its own space is the same orbit at any rate.
var parallax := 1.0
## The share of its pull this Body has: none far below, whole in orbit (PlanetDescent.pull_for).
## Bodies with no descent (the Sun) keep 1.
var pull_scale := 1.0
## How far PlanetDescent has shifted this Body from where its orbit puts it (global).
var parallax_offset := Vector2.ZERO

## Where this Body's orbit puts it, without the parallax shift: what deep space (SRV-7's crew,
## their routes) is laid out against.
func orbit_position() -> Vector2:
	return global_position - parallax_offset
var minimap_target: PlanetMinimapTarget = null
var _orbital_motion = null # Composable orbital component (OrbitalMotion)

## Get current orbital angle (delegates to OrbitalMotion)
var orbital_angle: float:
	get:
		return _orbital_motion.orbital_angle if _orbital_motion else 0.0

func _set_show_gravity_rings(v: bool) -> void:
	show_gravity_rings = v
	if gravity_field_visual:
		gravity_field_visual.visible = v

func _set_color(c: Color) -> void:
	color = c
	# Update the visual if it exists
	var visual = get_node_or_null("PlanetVisual") as PlanetVisual
	if visual:
		visual.base_color = c

func _set_show_orbit_path(v: bool) -> void:
	show_orbit_path = v
	refresh_orbit_visual()

## The orbit line is drawn when the scene asks for it and the line is earned: a moon's
## waits for its planet to be on the chart, or it would give that planet away.
func refresh_orbit_visual() -> void:
	if orbit_visual:
		orbit_visual.show_orbit = show_orbit_path and orbit_earned()

## A moon's orbit line is earned once its planet is on the chart (on_chart). A planet's
## round the Sun always is. With no GameState (a bare scene) nothing is held back.
func orbit_earned() -> bool:
	if not is_moon():
		return true
	var gs := _game_state()
	return gs == null or on_chart(parent_planet, gs)

## Whether `body` is on the chart: sighted (Sightings), or its region's Gate powered.
## The one copy of the rule: SystemMap.is_charted draws the big map by it too.
static func on_chart(body: Planet, gs: GameState) -> bool:
	if body == null or gs == null:
		return false
	if gs.progress.holds(Progress.SIGHTED_BODIES, body.save_key()):
		return true
	return gs.progress.holds(Progress.POWERED_GATES, body.chart_region().save_key())

## The planet whose Gate charts this Body: a moon belongs to its planet's region.
func chart_region() -> Planet:
	return parent_planet if is_moon() else self

## A sighting or a powered Gate can be what charts this moon's planet.
func _on_progress_marked(kind: String, _key: String) -> void:
	if kind == Progress.SIGHTED_BODIES or kind == Progress.POWERED_GATES:
		refresh_orbit_visual()

func _get_gravity_strength() -> float:
	return mass * gravitational_constant

## What this Body should read at the surface, in G: how dense it is, against how wide it
## is, measured from TERRA-0. This is the one rule every Body is sized by - the sun included,
## which is why the sun's Record reads crushing and a pebble of a moon reads like
## nothing.
func target_surface_gravity() -> float:
	var density: float = DENSITY.get(planet_type, DENSITY[PlanetType.ROCKY])
	# Sized by the authored radius: a Body grown by a descent keeps the pull it reads at its surface
	var size := pow(authored_radius() / REFERENCE_RADIUS, RADIUS_EXPONENT)
	return REFERENCE_GRAVITY * density * density_trim * dev_gravity_scale * size

## The mass that makes surface_gravity() come out at target_surface_gravity(). Mass is
## what the gravity field actually pulls with, so the readout and the pull are the same
## number seen twice and cannot drift apart.
func _derived_mass() -> float:
	return target_surface_gravity() * STANDARD_GRAVITY * radius * radius / gravitational_constant

## Take the weight the rule works out now. _ready() does this once; the dev panel calls it
## again after moving a trim, so the Record and the pull both change on the same frame.
func refresh_mass() -> void:
	mass = _derived_mass()

## The radius this Body was authored with (`radius` before any descent grew it).
func authored_radius() -> float:
	return base_radius if base_radius > 0.0 else radius

## Grow (or shrink back) to `s` times the authored radius. Mass goes with the square of the
## radius, so the pull at the surface - and whether the ship can land - stays the same, while
## the pull at any one distance grows. The collision core, the gravity field, the drawn disc,
## the rings and the ore seams all follow on the same frame.
func set_size_scale(s: float) -> void:
	if base_radius <= 0.0:
		base_radius = radius
	size_scale = s
	radius = base_radius * s
	refresh_mass()
	var core := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if core and core.shape is CircleShape2D:
		(core.shape as CircleShape2D).radius = radius * collision_radius_ratio
	var field_shape := get_node_or_null("GravityField/CollisionShape2D") as CollisionShape2D
	if field_shape and field_shape.shape is CircleShape2D:
		(field_shape.shape as CircleShape2D).radius = field_radius()
	for ore in get_ore_deposits():
		ore.position = Vector2.from_angle(ore.rotation) * ore.surface_radius()
	var visual := get_node_or_null("PlanetVisual") as CanvasItem
	if visual:
		visual.queue_redraw()
	if gravity_field_visual:
		gravity_field_visual.queue_redraw()
	resized.emit()

## Pull at the surface in G (STANDARD_GRAVITY px/s^2 of gravity force per unit mass).
func surface_gravity() -> float:
	return _get_gravity_strength() / (radius * radius) / STANDARD_GRAVITY

## How far the gravity field extends from the centre.
func field_radius() -> float:
	return radius * gravity_radius_multiplier

## How close the ship has to be to reach this Body (and mark it Visited): inner orbit,
## the first gravity ring clear of the surface.
func scan_radius() -> float:
	var rings: int = gravity_field_visual.ring_count if gravity_field_visual else 6
	return GravityFieldVisual.inner_orbit_radius(radius, field_radius(), rings)

## Stable key for saves: "Name", or "Parent/Name" for moons.
func save_key() -> String:
	return Save._get_planet_key(self)

func is_moon() -> bool:
	return parent_planet != null and parent_planet.planet_type != PlanetType.SUN

## True once this Body has been surveyed. Nothing surveys in play now: the planetary
## scan is gone until `ECHO` is designed.
func is_scanned() -> bool:
	var gs := _game_state()
	return gs != null and gs.is_planet_scanned(save_key())

## True once the ship has entered this Body's inner orbit, which earns it a Record in
## the Log whether or not it has been surveyed.
func is_visited() -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.holds(Progress.VISITED_BODIES, save_key())

func _game_state() -> GameState:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("game_state") as GameState

## The Body in `tree` carrying this save key, or null when it isn't loaded. For the Log,
## which holds keys rather than nodes: it looks up a Body it already has a Record for
## and never lists the group, which would spoil the shape of the system.
static func find_by_key(tree: SceneTree, key: String) -> Planet:
	if key == "":
		return null
	for node in tree.get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet and planet.save_key() == key:
			return planet
	return null

## Ore seams under this planet's surface (dormant: revealed only once it's surveyed).
func get_ore_deposits() -> Array[OreDeposit]:
	var ores: Array[OreDeposit] = []
	for child in get_children():
		if child is OreDeposit:
			ores.append(child)
	return ores

## Grow this planet's ore seams: MOON_ORE_COUNT rich ones on a moon, ORE_COUNT on a
## planet, none on the sun or a gas giant (no ground to land on). Seeded from the
## planet's save key, so a planet has the same seams in the same places every session.
func _spawn_ore() -> void:
	if planet_type == PlanetType.SUN or planet_type == PlanetType.GAS_GIANT:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(save_key())
	var span := MOON_ORE_COUNT if is_moon() else ORE_COUNT
	var count := rng.randi_range(span.x, span.y)
	# Spread the seams apart so one landing is never in reach of two
	var gap := 360.0 / count
	for i in count:
		var ore := OreDeposit.new()
		ore.name = "Ore%d" % i
		ore.ore_index = i
		ore.rich = is_moon()
		ore.angle_degrees = fmod(rng.randf_range(0.0, gap) + gap * i, 360.0)
		add_child(ore)

func _ready() -> void:
	add_to_group("planets")
	base_radius = radius
	refresh_mass()
	
	# Set initial color on visual
	var visual = get_node_or_null("PlanetVisual") as PlanetVisual
	if visual:
		visual.base_color = color
		
	if gravity_field_visual:
		gravity_field_visual.visible = show_gravity_rings
	
	# Check if parent node is a Planet - setup orbital motion
	var parent = get_parent()
	if parent is Planet:
		parent_planet = parent as Planet
		# Lock rotation for orbiting planets to prevent physics rotation
		lock_rotation = true
		# Create and configure OrbitalMotion component
		_setup_orbital_motion(parent_planet)
		# A moon's orbit line shows once its planet is on the chart, and again on every load
		refresh_orbit_visual()
		if is_moon():
			EventBus.progress_marked.connect(_on_progress_marked)
			EventBus.planets_restored.connect(refresh_orbit_visual)
	else:
		# The root body (the Sun) orbits nothing but parents every planet: held still, so a
		# ram can't set it - and the whole system with it - drifting.
		freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
		freeze = true

	_spawn_ore()
	if descent_enabled:
		# Loaded, not preloaded: PlanetDescent names Planet, so naming it back would be a cycle
		var descent: Node = load("res://entities/Planet/PlanetDescent.gd").new()
		descent.name = "Descent"
		add_child(descent)
	# A Sweep ring is stopped by the ground (the collision core: a gas giant's is smaller)
	var core := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if core:
		SonarSurface.attach(self, core, SonarSurface.Preset.PLANET)

	# Register with minimap
	_register_with_minimap.call_deferred()

func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.new()
	_orbital_motion.auto_initialize = false # We'll initialize manually
	_orbital_motion.orbital_distance = orbital_distance
	_orbital_motion.period_days = period_days
	_orbital_motion.retrograde = retrograde
	_orbital_motion.initial_angle = initial_angle
	_orbital_motion.eccentricity = eccentricity
	_orbital_motion.enable_orbiting = enable_orbiting
	_orbital_motion.position_mode = OrbitalMotionClass.PositionMode.LOCAL # Planet is child of parent
	add_child(_orbital_motion)
	_orbital_motion.initialize(body)

func _register_with_minimap() -> void:
	var minimap = Minimap.get_instance(get_tree())
	if minimap:
		minimap_target = PlanetMinimapTarget.new(self)
		minimap.register_target(minimap_target)

func _exit_tree() -> void:
	# Unregister from minimap
	if minimap_target:
		var minimap = Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(minimap_target)
		minimap_target = null
