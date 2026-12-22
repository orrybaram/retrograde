extends RigidBody2D
class_name CallowPod

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")
const FONT := preload("res://assets/fonts/kongtext.ttf")

const DISTANCE := 3900.0
const TILT := 0.4
const HULL := [
	Vector2(-50, -36), Vector2(48, -36), Vector2(52, -41), Vector2(66, -41), Vector2(66, -20),
	Vector2(24, -20), Vector2(24, 20), Vector2(66, 20), Vector2(66, 41), Vector2(52, 41),
	Vector2(48, 36), Vector2(-56, 36), Vector2(-66, 31), Vector2(-57, 23), Vector2(-71, 16),
	Vector2(-60, 8), Vector2(-76, -1), Vector2(-62, -9), Vector2(-69, -19), Vector2(-55, -25),
]
const SLOT := Rect2(24, -20, 42, 40)
const ROOF_TO := 54.0
const DRAWER_AT := Vector2(58, 0)
const SCORCH_SEED := 3
const BEACON_AT := Vector2(-30, -45)
const BEACON_EVERY := 3.2
const BEACON_ON := 0.35
const PAINT := 0.75
const CLEAR := 130.0
const PART_TIME := 2.5
const RUMOUR_KEY := &"crew_pod_rumour"

@export var geosync_with: NodePath

var parent_planet: Planet = null
var _orbital_motion = null
var _shell: Node2D
var _lamp: Node2D
var _clock := 0.0
var _lit := false
var _solid_layers := Vector2i.ZERO
var _minimap_target: CallowPodMinimapTarget = null


func _init() -> void:
	gravity_scale = 0.0
	mass = 1000000.0
	freeze = true
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	_solid_layers = Vector2i(collision_layer, collision_mask)


func _ready() -> void:
	add_to_group("callow_pods")
	add_to_group("deep_space")
	var shape := CollisionPolygon2D.new()
	shape.polygon = PackedVector2Array(HULL)
	add_child(shape)
	_shell = Node2D.new()
	_shell.name = "Shell"
	_shell.z_index = 2
	_shell.draw.connect(_draw_shell)
	add_child(_shell)
	_lamp = Node2D.new()
	_lamp.name = "Beacon"
	_lamp.position = BEACON_AT
	_lamp.z_index = 2
	_lamp.draw.connect(_draw_lamp)
	add_child(_lamp)
	parent_planet = get_parent() as Planet
	if parent_planet:
		_setup_orbital_motion(parent_planet)
	EventBus.planets_restored.connect(_settle)
	EventBus.day_started.connect(_settle.unbind(1))
	EventBus.freight_clamped.connect(_on_freight_clamped)
	_register_with_minimap.call_deferred()


func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree()) if is_inside_tree() else null
	if minimap:
		_minimap_target = CallowPodMinimapTarget.new(self)
		minimap.register_target(_minimap_target)


func _exit_tree() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap and _minimap_target:
		minimap.unregister_target(_minimap_target)
	_minimap_target = null


func is_heard() -> bool:
	return RobotRadio.has_seen(RUMOUR_KEY)


func is_emptied() -> bool:
	var gs := GameState.of(self)
	return gs != null and gs.progress.flagged(Progress.SEEDS_FOUND)


# Orbit layers push deep-space things outward; the chart never moves
func chart_position() -> Vector2:
	if parent_planet == null or _orbital_motion == null:
		return global_position
	return parent_planet.orbit_position() \
		+ parent_planet.global_transform.basis_xform(_orbital_motion.offset_at(_orbital_motion.orbital_angle))


func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.attach(self)
	_orbital_motion.orbital_distance = DISTANCE
	_orbital_motion.initial_angle = PI
	_orbital_motion.initialize(body)
	_face_out()
	_lock_to_geosync.call_deferred()


func _lock_to_geosync() -> void:
	if _orbital_motion.lock_to(geosync_with, PI):
		_settle()


func _face_out() -> void:
	if _orbital_motion:
		rotation = _orbital_motion.orbital_angle + TILT
	_shell.queue_redraw()


static func find(tree: SceneTree) -> CallowPod:
	return tree.get_first_node_in_group("callow_pods") as CallowPod


static func find_drawer(tree: SceneTree) -> ScrapBlock:
	for node in tree.get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.seeds and not block.is_queued_for_deletion():
			return block
	return null


static func clear_drawers(tree: SceneTree) -> void:
	var drawer := find_drawer(tree)
	while drawer:
		var ship := drawer.get_parent() as Ship
		if ship:
			ship.discard_freight()
		drawer.remove_from_group("freight")
		drawer.queue_free()
		drawer = find_drawer(tree)


func _settle() -> void:
	_face_out()
	ensure_drawer()


func ensure_drawer() -> void:
	var gs := GameState.of(self)
	if gs == null:
		return
	if gs.progress.flagged(Progress.SEEDS_HELD):
		clear_drawers(get_tree())
		return
	var piece := find_drawer(get_tree())
	if piece == null:
		piece = ScrapBlock.make_seeds()
		piece.lodged = true
		_world().add_child(piece)
	if piece.lodged:
		_lodge(piece)


func _lodge(piece: ScrapBlock) -> void:
	piece.take_lug(0)
	piece.lodge_in(self, DRAWER_AT)
	piece.add_collision_exception_with(self)
	var at := Transform2D(global_rotation + PI, piece.lodged_spot())
	piece.global_transform = at
	PhysicsServer2D.body_set_state(piece.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, at)


func _on_freight_clamped(freight: Node) -> void:
	var block := freight as ScrapBlock
	if block and block.seeds and block.global_position.distance_to(global_position) < CLEAR:
		_part_from(block.get_parent() as PhysicsBody2D)


func _part_from(ship: PhysicsBody2D) -> void:
	if ship == null:
		return
	add_collision_exception_with(ship)
	get_tree().create_timer(PART_TIME).timeout.connect(func() -> void:
		if is_instance_valid(self) and is_instance_valid(ship):
			remove_collision_exception_with(ship))


func _world() -> Node:
	var ship := get_tree().get_first_node_in_group("ship")
	return ship.get_parent() if ship else get_parent()


func _process(delta: float) -> void:
	_sync_solid()
	_clock = fmod(_clock + delta, BEACON_EVERY)
	var lit := _clock < BEACON_ON
	if lit != _lit:
		_lit = lit
		_lamp.queue_redraw()


func is_solid() -> bool:
	return collision_layer != 0


func _sync_solid() -> void:
	var here := modulate.a >= 0.999
	if here == is_solid():
		return
	if here:
		var ship := get_tree().get_first_node_in_group("ship") as Node2D
		if ship and ship.global_position.distance_to(global_position) < CLEAR:
			return
	collision_layer = _solid_layers.x if here else 0
	collision_mask = _solid_layers.y if here else 0


func _draw() -> void:
	draw_rect(SLOT, Colors.SPACE)
	for y: float in [-14.0, 14.0]:
		draw_line(Vector2(SLOT.position.x, y), Vector2(SLOT.end.x, y), Colors.HULL_MID, 1.5)


func _draw_shell() -> void:
	var hull := PackedVector2Array()
	for p: Vector2 in HULL:
		hull.append(Vector2(ROOF_TO, p.y) if p.x == SLOT.position.x else p)
	_shell.draw_colored_polygon(hull, Colors.HULL_DARK.lerp(Colors.HULL_MID, 0.55))
	_shell.draw_rect(Rect2(-50, -33, 98, 7), Colors.HULL_MID.lightened(0.12))
	_shell.draw_rect(Rect2(-50, 24, 98, 10), Colors.HULL_DARK)
	for x: float in [-27.0, 45.0]:
		_shell.draw_line(Vector2(x, -36), Vector2(x, 36), Colors.HULL_DARK, 2.0)
		_shell.draw_line(Vector2(x + 2, -36), Vector2(x + 2, 36), Colors.HULL_LIGHT.darkened(0.35), 1.0)
	for y: float in [-41.0, 20.0]:
		_shell.draw_rect(Rect2(52, y, 14, 21), Colors.HULL_MID)
		_shell.draw_rect(Rect2(59, y + 2, 4, 17), Color(Colors.ORANGE, 0.8))
	_draw_scorch()
	_shell.draw_polyline(hull + PackedVector2Array([hull[0]]), Colors.HULL_LIGHT, 1.5)
	_shell.draw_line(Vector2(-30, -36), BEACON_AT, Colors.HULL_LIGHT, 2.0)
	var flip := PI if cos(global_rotation) < 0.0 else 0.0
	_shell.draw_set_transform(Vector2(10, 0), flip)
	_shell.draw_string(FONT, Vector2(-30, 2), "CALLOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Colors.CREAM, PAINT))
	_shell.draw_string(FONT, Vector2(-28, 15), Loc.t(&"PAINT_STORES_3"), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(Colors.MUSTARD_PALE, PAINT))
	_shell.draw_set_transform(Vector2.ZERO)


func _draw_scorch() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SCORCH_SEED
	for i in 16:
		var reach := rng.randf()
		var at := Vector2(lerpf(-56.0, -32.0, reach * reach), rng.randf_range(-28.0, 28.0))
		_shell.draw_circle(at, lerpf(8.0, 3.0, reach), Color(Colors.SPACE, 0.5))
	for y: float in [-14.0, 3.0, 20.0]:
		var bend := rng.randf_range(-7.0, 7.0)
		_shell.draw_polyline(PackedVector2Array([Vector2(-56, y), Vector2(-74, y + bend * 0.4), Vector2(-83, y + bend)]),
			Colors.HULL_LIGHT.darkened(0.3), 2.0)


func _draw_lamp() -> void:
	if _lit:
		_lamp.draw_circle(Vector2.ZERO, 11.0, Color(Colors.RUST_RED, 0.25))
	_lamp.draw_circle(Vector2.ZERO, 3.5, Colors.RUST_RED if _lit else Colors.RUST_RED.darkened(0.65))
