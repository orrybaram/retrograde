extends Node2D
class_name HaulerWreck

const NAME := &"NAV_HAULER_DOWN"
const MSG_IDENTIFIED := preload("res://entities/Robot/radio/messages/hauler_identified.tres")

@export var ground_angle_degrees := 205.0
@export var computer_key := BigDerelict.FIRST

const AFT := [
	Vector2(-230, 14), Vector2(-226, -26), Vector2(-196, -44), Vector2(-92, -52),
	Vector2(-70, -46), Vector2(-60, -30), Vector2(-66, -18), Vector2(-54, -6), Vector2(-58, 14),
]
const BOW := [
	Vector2(56, 14), Vector2(50, -8), Vector2(62, -20), Vector2(56, -34), Vector2(74, -42),
	Vector2(150, -34), Vector2(206, -16), Vector2(232, 14),
]
const AFT_RIBS := [-200.0, -170.0, -140.0, -110.0, -84.0]
const BOW_RIBS := [86.0, 116.0, 146.0, 176.0]
const PLATES := [
	[Vector2(-30, -2), Vector2(-18, -10), Vector2(-10, -4), Vector2(-20, 2)],
	[Vector2(26, 0), Vector2(36, -8), Vector2(44, -2)],
	[Vector2(252, 2), Vector2(266, -6), Vector2(276, 0), Vector2(262, 4)],
	[Vector2(-268, 2), Vector2(-256, -8), Vector2(-246, -2)],
]

var planet: Planet
var heard := false
var _ship: Node2D = null
var _minimap_target: HaulerWreckMinimapTarget = null

func _ready() -> void:
	add_to_group("hauler_wrecks")
	planet = get_parent() as Planet
	z_index = 0
	if planet:
		_settle()
		planet.resized.connect(_settle)
	EventBus.planets_restored.connect(_restore_heard)
	EventBus.progress_marked.connect(_on_progress_marked)
	queue_redraw()
	_register_with_minimap.call_deferred()

func _settle() -> void:
	var dir := Vector2.from_angle(deg_to_rad(ground_angle_degrees))
	position = dir * Mount.ground_radius(planet)
	rotation = dir.angle() + PI * 0.5
	scale = Vector2.ONE * planet.size_scale

func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		_minimap_target = HaulerWreckMinimapTarget.new(self)
		minimap.register_target(_minimap_target)

func _exit_tree() -> void:
	if _minimap_target:
		var minimap := Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(_minimap_target)
		_minimap_target = null

func _restore_heard() -> void:
	var gs := GameState.of(self)
	heard = gs != null and gs.progress.holds(Progress.READ_COMPUTERS, computer_key)

func _on_progress_marked(kind: String, _key: String) -> void:
	if kind == Progress.READ_COMPUTERS:
		_restore_heard()

static func find(tree: SceneTree) -> HaulerWreck:
	return tree.get_first_node_in_group("hauler_wrecks") as HaulerWreck

func save_key() -> String:
	return "hauler_" + planet.save_key() if planet else ""

func is_identified() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.holds(Progress.IDENTIFIED_WRECKS, save_key())

func identify() -> bool:
	var gs := GameState.of(self)
	if gs == null or not gs.progress.flagged(Progress.CORE_STARTED) \
			or gs.progress.in_prologue() \
			or not gs.progress.mark(Progress.IDENTIFIED_WRECKS, save_key()):
		return false
	EventBus.radio_message_requested.emit(MSG_IDENTIFIED)
	return true

func identify_if_near(ship_position: Vector2) -> bool:
	if is_identified() or not Identifiable.in_range(ship_position, global_position):
		return false
	return identify()

func _process(_delta: float) -> void:
	if is_identified():
		return
	if not is_instance_valid(_ship):
		_ship = get_tree().get_first_node_in_group("ship") as Node2D
	if is_instance_valid(_ship):
		identify_if_near(_ship.global_position)

func _draw() -> void:
	var scar := PackedVector2Array([Vector2(-290, 0), Vector2(-240, -6), Vector2(240, -6), Vector2(290, 0), Vector2(0, 20)])
	draw_colored_polygon(scar, Colors.SPACE_BG)
	for half in [AFT, BOW]:
		var poly := PackedVector2Array(half)
		draw_colored_polygon(poly, Colors.HULL_DARK)
		draw_polyline(poly, Colors.HULL_LIGHT, 1.0, true)
	_draw_ribs(AFT, AFT_RIBS)
	_draw_ribs(BOW, BOW_RIBS)
	draw_line(Vector2(-210, -30), Vector2(-96, -38), Color(Colors.HULL_LIGHT, 0.35), 1.5)
	draw_line(Vector2(80, -30), Vector2(196, -12), Color(Colors.HULL_LIGHT, 0.35), 1.5)
	for plate in PLATES:
		var p := PackedVector2Array(plate)
		draw_colored_polygon(p, Colors.HULL_MID)
		draw_polyline(p + PackedVector2Array([p[0]]), Colors.HULL_LIGHT, 1.0)

func _draw_ribs(half: Array, xs: Array) -> void:
	var poly := PackedVector2Array(half)
	for x: float in xs:
		var top := _top_at(poly, x)
		if top < 0.0:
			draw_line(Vector2(x, top + 3.0), Vector2(x, -2.0), Colors.HULL_MID, 2.0)

static func _top_at(poly: PackedVector2Array, x: float) -> float:
	var top := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if (a.x - x) * (b.x - x) > 0.0 or is_equal_approx(a.x, b.x):
			continue
		var y := lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
		top = minf(top, y)
	return top
