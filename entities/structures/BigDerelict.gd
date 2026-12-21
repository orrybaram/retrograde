extends RigidBody2D
class_name BigDerelict

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")

const FIRST := "derelict_01"

signal breach_entered(ship: Node2D)

const PARK_OUT := 24.0

@export var key := FIRST
@export_file("*.tscn") var interior_scene := "res://scenes/interiors/Derelict01.tscn"
@export var orbital_distance: float = 6500.0
@export var geosync_with: NodePath
@export var geosync_offset_degrees := 0.0
@export var heading_degrees := -18.0

const HULL := [
	Vector2(-1260, -193), Vector2(-1208, -205), Vector2(-1160, -205), Vector2(-1160, -232), Vector2(-1146, -246),
	Vector2(-704, -246), Vector2(-690, -232), Vector2(-690, -196), Vector2(-600, -196), Vector2(-600, -256),
	Vector2(-584, -256), Vector2(-584, -226), Vector2(-574, -236), Vector2(-246, -236), Vector2(-236, -226),
	Vector2(-236, -256), Vector2(-220, -256), Vector2(-220, -200), Vector2(-161, -200), Vector2(-161, -256),
	Vector2(-145, -256), Vector2(-145, -226), Vector2(-135, -236), Vector2(193, -236), Vector2(203, -226),
	Vector2(203, -256), Vector2(219, -256), Vector2(219, -200), Vector2(278, -200), Vector2(278, -256),
	Vector2(294, -256), Vector2(294, -226), Vector2(304, -236), Vector2(632, -236), Vector2(642, -226),
	Vector2(642, -256), Vector2(658, -256), Vector2(658, -204), Vector2(700, -168), Vector2(798, -168),
	Vector2(798, -218), Vector2(812, -232), Vector2(960, -232), Vector2(974, -218), Vector2(974, -150),
	Vector2(1008, -150), Vector2(1008, 160), Vector2(974, 160), Vector2(974, 218), Vector2(960, 232),
	Vector2(812, 232), Vector2(798, 218), Vector2(798, 168), Vector2(700, 168), Vector2(658, 204),
	Vector2(658, 256), Vector2(642, 256), Vector2(642, 226), Vector2(632, 236),
	Vector2(612, 236), Vector2(604, 258), Vector2(578, 328), Vector2(366, 328), Vector2(342, 294),
	Vector2(329, 236), Vector2(304, 236), Vector2(294, 226), Vector2(294, 256), Vector2(278, 256),
	Vector2(278, 200), Vector2(219, 200), Vector2(219, 256), Vector2(203, 256), Vector2(203, 226),
	Vector2(193, 236),
	Vector2(136, 236), Vector2(171, 316), Vector2(155, 322), Vector2(129, 252),
	Vector2(129, 140), Vector2(99, 118), Vector2(-41, 118), Vector2(-71, 140),
	Vector2(-71, 252), Vector2(-97, 322), Vector2(-113, 316), Vector2(-78, 236),
	Vector2(-135, 236), Vector2(-145, 226), Vector2(-145, 256), Vector2(-161, 256), Vector2(-161, 200),
	Vector2(-220, 200), Vector2(-220, 256), Vector2(-236, 256), Vector2(-236, 226), Vector2(-246, 236),
	Vector2(-574, 236), Vector2(-584, 226), Vector2(-584, 256), Vector2(-600, 256), Vector2(-600, 196),
	Vector2(-690, 196), Vector2(-690, 232), Vector2(-704, 246), Vector2(-1146, 246), Vector2(-1160, 232),
	Vector2(-1160, 205), Vector2(-1208, 205), Vector2(-1260, 193),
]
const LOOKS := Rect2(-1262, -772, 2570, 1546)
const BREACH_MOUTH := Vector2(29, 340)
const BREACH_RECT := Rect2(-51, 135, 160, 75)

var parent_planet: Planet = null
var heard := false
var _orbital_motion = null
var _breach: Area2D = null
var _minimap_target: BigDerelictMinimapTarget = null
var _hull_target: BigDerelictHullMinimapTarget = null

func _ready() -> void:
	add_to_group("big_derelicts")
	add_to_group("dish_listeners")
	add_to_group("deep_space")
	mass = 1000000.0
	gravity_scale = 0.0
	lock_rotation = true
	rotation = deg_to_rad(heading_degrees)
	z_index = 1
	_build_hull()
	_build_breach()
	var parent := get_parent()
	if parent is Planet:
		parent_planet = parent as Planet
		_setup_orbital_motion(parent_planet)
	EventBus.planets_restored.connect(restore_heard)
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: restore_heard())
	_build_art()
	_register_with_minimap.call_deferred()

func _build_hull() -> void:
	var hull := CollisionPolygon2D.new()
	hull.name = "Hull"
	hull.polygon = PackedVector2Array(HULL)
	add_child(hull)
	SonarSurface.attach(self, hull, SonarSurface.Preset.PLATE)
	for i in TallowArt.FLOTSAM.size():
		var f: Array = TallowArt.FLOTSAM[i]
		var can := CollisionPolygon2D.new()
		can.name = "Flotsam%d" % i
		can.polygon = TallowArt.flotsam_outline(f[0], f[1], f[2])
		add_child(can)
		SonarSurface.attach(self, can, SonarSurface.Preset.PLATE).name = "FlotsamSonar%d" % i

func _build_art() -> void:
	var art := TallowArt.new()
	art.name = "Art"
	add_child(art)

func _build_breach() -> void:
	_breach = Area2D.new()
	_breach.name = "Breach"
	_breach.position = BREACH_RECT.get_center()
	_breach.monitorable = false
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = BREACH_RECT.size
	shape.shape = rect
	_breach.add_child(shape)
	add_child(_breach)
	_breach.body_entered.connect(_on_breach_body_entered)

func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.attach(self)
	_orbital_motion.orbital_distance = orbital_distance
	_orbital_motion.initialize(body)
	_orbital_motion.lock_to.call_deferred(geosync_with, deg_to_rad(geosync_offset_degrees), true)

func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		_hull_target = BigDerelictHullMinimapTarget.new(self)
		minimap.register_target(_hull_target)
		_minimap_target = BigDerelictMinimapTarget.new(self)
		minimap.register_target(_minimap_target)

func _exit_tree() -> void:
	var minimap := Minimap.get_instance(get_tree())
	for target: MinimapTarget in [_hull_target, _minimap_target]:
		if target and minimap:
			minimap.unregister_target(target)
	_hull_target = null
	_minimap_target = null

static func find(tree: SceneTree) -> BigDerelict:
	return tree.get_first_node_in_group("big_derelicts") as BigDerelict

static func find_by_key(tree: SceneTree, derelict_key: String) -> BigDerelict:
	for node in tree.get_nodes_in_group("big_derelicts"):
		var d := node as BigDerelict
		if d and d.key == derelict_key:
			return d
	return null


func on_dish_ping() -> void:
	heard = true

func restore_heard() -> void:
	var gs := GameState.of(self)
	heard = gs != null and heard_on(gs.progress)

static func heard_on(progress: Progress) -> bool:
	if progress.flagged(Progress.STORM_HIT) \
			or (progress.in_prologue() and progress.flagged(Progress.SIGNAL_FOUND)):
		return true
	return progress.flagged(Progress.CORE_STARTED) and not progress.in_prologue()


func computer_key() -> String:
	return key

func is_boarded() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.BOARDED_DERELICTS, key)

func mark_boarded() -> bool:
	var gs := GameState.of(self)
	if gs == null:
		return false
	gs.progress.mark(Progress.PINPOINTED, key)
	return gs.progress.mark(Progress.BOARDED_DERELICTS, key)

func is_sought() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.in_prologue() and gs.progress.flagged(Progress.SIGNAL_FOUND) \
		and not gs.progress.flagged(Progress.SIGNAL_PINNED)

func is_identified() -> bool:
	var gs := GameState.of(self)
	return gs != null and not is_sought() \
		and (gs.progress.holds(Progress.SEEN_DERELICTS, key) or is_boarded())

func is_computer_read() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.READ_COMPUTERS, computer_key())

func breach_area() -> Area2D:
	return _breach

func breach_position() -> Vector2:
	return to_global(BREACH_MOUTH)

func breach_outward() -> Vector2:
	return Vector2.DOWN.rotated(global_rotation)

func breach_park() -> Transform2D:
	var out := breach_outward()
	return Transform2D(out.angle(), breach_position() + out * PARK_OUT)

func _on_breach_body_entered(body: Node2D) -> void:
	if body.is_in_group("ship"):
		breach_entered.emit(body)
