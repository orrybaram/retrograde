extends RigidBody2D
class_name Planet

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")

enum PlanetType {SUN, GAS_GIANT, ICE_GIANT, EARTH_LIKE, ROCKY, WATER, ICE, BARREN}

enum PlanetRole {NONE, FRONTIER, INDUSTRIAL, RESEARCH, MILITARY, HOMEWORLD}

@export var planet_name: String = "Unnamed Planet"
@export var radius: float = 160.0
@export var gravitational_constant: float = 4.0
@export var color: Color = Colors.PLANET_DEFAULT: set = _set_color
@export var density_trim: float = 1.0

@export var planet_type: PlanetType = PlanetType.ROCKY
@export var surface: PlanetSurface
@export var planet_role: PlanetRole = PlanetRole.NONE
@export_range(0.0, 1.0) var habitability: float = 0.0
@export_range(0.0, 1.0) var collision_radius_ratio: float = 1.0
@export var gravity_radius_multiplier: float = 3.0

@export var orbital_distance: float = 500.0
@export var period_days: int = 0
@export var retrograde: bool = false
@export var initial_angle: float = 0.0
@export var eccentricity: float = 0.0
@export var enable_orbiting: bool = true
@export var show_orbit_path: bool = true: set = _set_show_orbit_path
@export var show_gravity_rings: bool = true: set = _set_show_gravity_rings
@export var descent_enabled := false
@export var far_zoom := 1.0
@export var descent_band := Vector2.ZERO
@onready var gravity_field: Area2D = $"GravityField"
@onready var orbit_visual: OrbitVisual = $"OrbitVisual"
@onready var gravity_field_visual: GravityFieldVisual = $GravityField/CollisionShape2D/GravityFieldVisual

const STANDARD_GRAVITY := 50.0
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
const REFERENCE_RADIUS := 4400.0
const REFERENCE_GRAVITY := 5.2
const RADIUS_EXPONENT := 0.5

static var dev_gravity_scale := 1.0
const ORE_COUNT := Vector2i(6, 8)
const MOON_ORE_COUNT := Vector2i(3, 4)

var parent_planet: Planet = null
var base_radius := 0.0
var size_scale := 1.0
signal resized
var ghost := false:
	set(v):
		ghost = v
		if gravity_field_visual:
			gravity_field_visual.queue_redraw()
var ring_fade := 1.0:
	set(v):
		if is_equal_approx(v, ring_fade):
			return
		ring_fade = v
		if gravity_field_visual:
			gravity_field_visual.queue_redraw()
var parallax := 1.0
var pull_scale := 1.0
var parallax_offset := Vector2.ZERO

func orbit_position() -> Vector2:
	return global_position - parallax_offset
var minimap_target: PlanetMinimapTarget = null
var _orbital_motion = null

var orbital_angle: float:
	get:
		return _orbital_motion.orbital_angle if _orbital_motion else 0.0

func _set_show_gravity_rings(v: bool) -> void:
	show_gravity_rings = v
	if gravity_field_visual:
		gravity_field_visual.visible = v

func _set_color(c: Color) -> void:
	color = c
	var visual = get_node_or_null("PlanetVisual") as PlanetVisual
	if visual:
		visual.base_color = c

func _set_show_orbit_path(v: bool) -> void:
	show_orbit_path = v
	refresh_orbit_visual()

func refresh_orbit_visual() -> void:
	if orbit_visual:
		orbit_visual.show_orbit = show_orbit_path and orbit_earned()

func orbit_earned() -> bool:
	if not is_moon():
		return true
	var gs := GameState.of(self)
	return gs == null or on_chart(parent_planet, gs)

static func on_chart(body: Planet, gs: GameState) -> bool:
	if body == null or gs == null:
		return false
	if gs.progress.holds(Progress.SIGHTED_BODIES, body.save_key()):
		return true
	return gs.progress.holds(Progress.POWERED_GATES, body.chart_region().save_key())

func chart_region() -> Planet:
	return parent_planet if is_moon() else self

func _on_progress_marked(kind: String, _key: String) -> void:
	if kind == Progress.SIGHTED_BODIES or kind == Progress.POWERED_GATES:
		refresh_orbit_visual()

func _get_gravity_strength() -> float:
	return mass * gravitational_constant

func target_surface_gravity() -> float:
	var density: float = DENSITY.get(planet_type, DENSITY[PlanetType.ROCKY])
	var size := pow(authored_radius() / REFERENCE_RADIUS, RADIUS_EXPONENT)
	return REFERENCE_GRAVITY * density * density_trim * dev_gravity_scale * size

func _derived_mass() -> float:
	return target_surface_gravity() * STANDARD_GRAVITY * radius * radius / gravitational_constant

func refresh_mass() -> void:
	mass = _derived_mass()

func authored_radius() -> float:
	return base_radius if base_radius > 0.0 else radius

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

func surface_gravity() -> float:
	return _get_gravity_strength() / (radius * radius) / STANDARD_GRAVITY

func field_radius() -> float:
	return radius * gravity_radius_multiplier

func scan_radius() -> float:
	var rings: int = gravity_field_visual.ring_count if gravity_field_visual else 6
	return GravityFieldVisual.inner_orbit_radius(radius, field_radius(), rings)

func save_key() -> String:
	return Save._get_planet_key(self)

func is_moon() -> bool:
	return parent_planet != null and parent_planet.planet_type != PlanetType.SUN

func is_scanned() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.is_planet_scanned(save_key())

func is_visited() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.VISITED_BODIES, save_key())

static func find_by_key(tree: SceneTree, key: String) -> Planet:
	if key == "":
		return null
	for node in tree.get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet and planet.save_key() == key:
			return planet
	return null

func get_ore_deposits() -> Array[OreDeposit]:
	var ores: Array[OreDeposit] = []
	for child in get_children():
		if child is OreDeposit:
			ores.append(child)
	return ores

func _spawn_ore() -> void:
	if planet_type == PlanetType.SUN or planet_type == PlanetType.GAS_GIANT:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(save_key())
	var span := MOON_ORE_COUNT if is_moon() else ORE_COUNT
	var count := rng.randi_range(span.x, span.y)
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

	var visual = get_node_or_null("PlanetVisual") as PlanetVisual
	if visual:
		visual.base_color = color

	if gravity_field_visual:
		gravity_field_visual.visible = show_gravity_rings

	var parent = get_parent()
	if parent is Planet:
		parent_planet = parent as Planet
		lock_rotation = true
		_setup_orbital_motion(parent_planet)
		refresh_orbit_visual()
		if is_moon():
			EventBus.progress_marked.connect(_on_progress_marked)
			EventBus.planets_restored.connect(refresh_orbit_visual)
	else:
		# Held still, or a ram sets the whole system drifting.
		freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
		freeze = true

	_spawn_ore()
	if descent_enabled:
		# Loaded, not preloaded: PlanetDescent names Planet (would create a class cycle).
		var descent: Node = load("res://entities/Planet/PlanetDescent.gd").new()
		descent.name = "Descent"
		add_child(descent)
	var core := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if core:
		SonarSurface.attach(self, core, SonarSurface.Preset.PLANET)

	_register_with_minimap.call_deferred()

func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.attach(self)
	_orbital_motion.read_exports(self)
	_orbital_motion.eccentricity = eccentricity
	_orbital_motion.initialize(body)

func _register_with_minimap() -> void:
	var minimap = Minimap.get_instance(get_tree())
	if minimap:
		minimap_target = PlanetMinimapTarget.new(self)
		minimap.register_target(minimap_target)

func _exit_tree() -> void:
	if minimap_target:
		var minimap = Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(minimap_target)
		minimap_target = null
