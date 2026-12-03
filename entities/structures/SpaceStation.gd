extends RigidBody2D
class_name SpaceStation

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")

## SpaceStation entity that orbits planets and contains a SpacePort.
## Has gravity like planets and uses the same orbital mechanics.

# Orbital parameters (passed to OrbitalMotion component)
@export var orbital_distance: float = 500.0  # Distance from parent planet center
@export var period_days: int = 0  # Whole days per lap (0 = holds still)
@export var retrograde: bool = false  # Laps the other way round
@export_range(0, 360) var initial_angle_degrees: float = 0.0  # Starting angle in degrees
var initial_angle: float:
	get: return deg_to_rad(initial_angle_degrees)
@export var eccentricity: float = 0.0  # 0.0 for circular, >0.0 for elliptical (0.0-1.0)
@export var enable_orbiting: bool = true  # Toggle to enable/disable orbiting

var parent_planet: Planet = null
var minimap_target: SpaceStationMinimapTarget = null
var _orbital_motion = null  # Composable orbital component (OrbitalMotion)

## Get current orbital angle (delegates to OrbitalMotion)
var orbital_angle: float:
	get:
		return _orbital_motion.orbital_angle if _orbital_motion else 0.0

## The group this station registers under. Home tracking, the chart's home label and
## the Void's guard all read the first node in "space_stations", so a station that is
## not the player's home base (the Sun Station) takes a group of its own.
func station_group() -> StringName:
	return &"space_stations"

## Every part of SRV-7 shows what the ledger now says of it: each Mount seated or cut away
## (its piece floating outside), the wing true or hanging, the core lit or dead, the lights,
## dish and dock lamps. A new game or a load does this through planets_restored; a change
## mid-game (the dev panel's warps, and later the storm) calls this instead.
static func refresh_all(tree: SceneTree) -> void:
	for group in ["mounts", "nudges", "core_housing", "station_power", "pilot_pads", "berth_decorations", StormDamage.GROUP]:
		tree.call_group(group, "refresh")

func _ready() -> void:
	add_to_group(station_group())
	
	# Check if parent node is a Planet - setup orbital motion
	var parent = get_parent()
	if parent is Planet:
		parent_planet = parent as Planet
		# Lock rotation for orbiting stations to prevent physics rotation
		lock_rotation = true
		# Create and configure OrbitalMotion component
		_setup_orbital_motion(parent_planet)
	
	# Register with minimap
	_register_with_minimap.call_deferred()
	_setup_sonar_art()

## A Sweep meets the station's art as well as its collision: crates on the deck, the pods and
## radiators stand out past the hull's collision polygon and look as solid as the rest. The
## visible hull parts (hull_parts) are one more PLATE outline, rebuilt whenever one
## shows or hides (a Mount's missing part is hidden, so its gap stays open).
var _sonar_art: SonarSurface
var _sonar_art_queued := false

func _setup_sonar_art() -> void:
	var visuals := get_node_or_null("Visuals") as Node2D
	if visuals == null:
		return
	_sonar_art = SonarSurface.new()
	_sonar_art.name = "SonarArt"
	add_child(_sonar_art)
	for poly in hull_parts(visuals):
		poly.visibility_changed.connect(_queue_sonar_art)
	_rebuild_sonar_art()

func _queue_sonar_art() -> void:
	if _sonar_art_queued:
		return
	_sonar_art_queued = true
	_rebuild_sonar_art.call_deferred()

func _rebuild_sonar_art() -> void:
	_sonar_art_queued = false
	var visuals := get_node_or_null("Visuals") as Node2D
	if visuals == null or _sonar_art == null:
		return
	# Art wholly inside the hull's own collision adds nothing the hull outline doesn't already
	# stop (Mount.recut keeps other polygons' area when it cuts a gap), so only what stands
	# out past it is kept: far fewer polygons for every ray to test.
	var hull := get_node_or_null("CollisionShape2D") as CollisionPolygon2D
	var hull_poly := hull.transform * hull.polygon if hull else PackedVector2Array()
	var polys: Array[PackedVector2Array] = []
	for poly in hull_parts(visuals):
		if not poly.visible or poly.polygon.size() < 3:
			continue
		var xf := visuals.transform * part_transform(poly, visuals) * Transform2D(0.0, poly.offset)
		var pts := xf * poly.polygon
		if not hull_poly.is_empty() and _all_inside(pts, hull_poly):
			continue
		polys.append(pts)
	_sonar_art.set_polygons(polys)

## The station's hull polygons: the ones directly under `visuals`, and the ones directly under
## each piece placed in it (the scenes in sr7/). A polygon's own children are its detail.
static func hull_parts(visuals: Node) -> Array[Polygon2D]:
	var out: Array[Polygon2D] = []
	for child in visuals.get_children():
		if child is Polygon2D:
			out.append(child)
			continue
		for part in child.get_children():
			if part is Polygon2D:
				out.append(part)
	return out

## `part`'s transform in `visuals`' space.
static func part_transform(part: Node2D, visuals: Node) -> Transform2D:
	var piece := part.get_parent()
	return part.transform if piece == visuals else (piece as Node2D).transform * part.transform

static func _all_inside(pts: PackedVector2Array, outline: PackedVector2Array) -> bool:
	for p in pts:
		if not Geometry2D.is_point_in_polygon(p, outline):
			return false
	return true

func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.new()
	_orbital_motion.auto_initialize = false  # We'll initialize manually
	_orbital_motion.orbital_distance = orbital_distance
	_orbital_motion.period_days = period_days
	_orbital_motion.retrograde = retrograde
	_orbital_motion.initial_angle = initial_angle
	_orbital_motion.eccentricity = eccentricity
	_orbital_motion.enable_orbiting = enable_orbiting
	_orbital_motion.position_mode = OrbitalMotionClass.PositionMode.LOCAL  # Station is child of parent
	add_child(_orbital_motion)
	_orbital_motion.initialize(body)

func _register_with_minimap() -> void:
	var minimap = Minimap.get_instance(get_tree())
	if minimap:
		minimap_target = SpaceStationMinimapTarget.new(self)
		minimap.register_target(minimap_target)

func _exit_tree() -> void:
	# Unregister from minimap
	if minimap_target:
		var minimap = Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(minimap_target)
		minimap_target = null

# Orbital mechanics handled by OrbitalMotion child component (no _physics_process needed)
