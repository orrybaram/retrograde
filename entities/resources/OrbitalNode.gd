extends Area2D
class_name OrbitalNode

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")

signal returned_to_pool

@export var color: Color = Colors.HULL_LIGHT
@export var min_scale: float = 0.8

const ACTIVE_DISTANCE_SQ: float = 2500.0 * 2500.0
const DISTANT_UPDATE_INTERVAL: int = 60
static var _cached_ship: Ship = null
var _update_offset: int = 0
var _cached_in_range: bool = false
var _tier: int = -1

const MASS_FLOOR := 0.08

const DAMAGE_SPEED_THRESHOLD: float = 150.0
const DAMAGE_PER_SPEED: float = 0.50
const COLLISION_SLOWDOWN: float = 0.3
const BUMP_FULL_SPEED: float = 300.0

var _orbital_motion = null
var _rotation_speed: float = 0.0
var _collision_area_cached: Area2D = null
var body: PieceBody = null
var _body_shapes: Array = []
var _seat_scale := Vector2.ZERO
var minimap_target: ResourceMinimapTarget = null
var debris_target: DebrisMinimapTarget = null
var spawner_key: String = ""
var carried_velocity := Vector2.ZERO
var untouchable := false: set = set_untouchable
var skip_minimap_registration: bool = false

var _uses_harvest_detection: bool = false

func _ready() -> void:
	_update_offset = randi() % DISTANT_UPDATE_INTERVAL

	_setup_orbital_motion()

	_collision_area_cached = get_node_or_null("CollisionArea")
	if not _collision_area_cached:
		for child in get_children():
			if child is Node2D:
				var ca = child.get_node_or_null("CollisionArea")
				if ca:
					_collision_area_cached = ca
					break

	if _collision_area_cached and _wants_body():
		_build_body()
	elif _collision_area_cached:
		_collision_area_cached.body_shape_entered.connect(_on_collision_area_entered)
		_collision_area_cached.body_exited.connect(_on_collision_area_exited)

	if not EventBus.ship_respawned.is_connected(_on_ship_respawned):
		EventBus.ship_respawned.connect(_on_ship_respawned)

	_update_visual()

	_register_with_minimap.call_deferred()

func _setup_orbital_motion() -> void:
	_orbital_motion = OrbitalMotionClass.attach(self, OrbitalMotionClass.PositionMode.GLOBAL)

func _wants_body() -> bool:
	return true

func _density() -> float:
	return 0.0001

func _mass_range() -> Vector2:
	return Vector2(MASS_FLOOR, 0.6)

func _build_body() -> void:
	body = PieceBody.new()
	for child in _collision_area_cached.get_children():
		var source := child as CollisionPolygon2D
		if source == null:
			continue
		var shape := CollisionPolygon2D.new()
		shape.polygon = source.polygon
		shape.build_mode = source.build_mode
		body.add_child(shape)
		_body_shapes.append([shape, source.get_relative_transform_to_parent(self)])
	body.follower = self
	body.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(body)
	_collision_area_cached.free()
	_collision_area_cached = null

func _fit_body_to_scale() -> void:
	_seat_scale = scale
	var scaled := Transform2D(0.0, scale, 0.0, Vector2.ZERO)
	var area := 0.0
	for pair in _body_shapes:
		var shape := pair[0] as CollisionPolygon2D
		shape.transform = scaled * (pair[1] as Transform2D)
		area += Polygons.unsigned_area(shape.transform * shape.polygon)
	var limits := _mass_range()
	body.mass = clampf(area * _density(), limits.x, limits.y)

func _seat_body() -> void:
	if scale != _seat_scale:
		_fit_body_to_scale()
	body.seat(Transform2D(global_rotation, global_position), _rotation_speed, carried_velocity)
	if untouchable:
		_untouch_body()

func _follow_body() -> void:
	if not body.holds_follower() or scale != _seat_scale:
		_seat_body()
		return
	var v := body.linear_velocity
	body.velocity_before_step = v
	var off := v - body.carried
	if not untouchable and not body.knocked and off.length_squared() > PieceBody.KNOCKED_SPEED * PieceBody.KNOCKED_SPEED:
		body.knock()
		Sfx.play_at(&"bump", body.global_position, clampf(v.length() / BUMP_FULL_SPEED, 0.0, 1.0))

func _on_collision_area_entered(_body_rid: RID, hit: Node2D, body_shape: int, _local_shape: int) -> void:
	var ship := hit as Ship
	if ship == null and not (hit is Freight):
		return
	var on_load := ship != null and ship.is_freight_shape(body_shape)
	var hit_at := ship.freight_center() if on_load else hit.global_position
	var rigid := hit as RigidBody2D
	var orbital_vel = get_orbital_velocity()
	var relative_velocity = rigid.linear_velocity - orbital_vel
	var relative_speed = relative_velocity.length()

	if relative_speed > 50.0:
		var collision_normal = (hit_at - global_position).normalized()
		var velocity_along_normal = relative_velocity.dot(collision_normal)
		if on_load:
			ship.knock_load(-velocity_along_normal)

		if velocity_along_normal < 0:
			var bounce = relative_velocity - 2.0 * velocity_along_normal * collision_normal
			rigid.linear_velocity = orbital_vel + bounce * COLLISION_SLOWDOWN

	if ship and not on_load and relative_speed > DAMAGE_SPEED_THRESHOLD:
		var damage = int((relative_speed - DAMAGE_SPEED_THRESHOLD) * DAMAGE_PER_SPEED)
		if damage > 0:
			ship.take_damage(damage, false)

func _on_collision_area_exited(_body: Node2D) -> void:
	pass

func _physics_process(delta: float) -> void:
	if _tier < 0 or _cached_in_range or (Engine.get_physics_frames() + _update_offset) % DISTANT_UPDATE_INTERVAL == 0:
		_cached_in_range = _get_distance_squared_to_ship() <= ACTIVE_DISTANCE_SQ

	var in_range := _cached_in_range
	var tier := (1 if untouchable else 2) if in_range else 0
	if tier != _tier:
		_tier = tier
		_apply_tier(in_range, tier == 2)

	if not in_range:
		return
	if body and tier == 2:
		_follow_body()
	elif _rotation_speed != 0.0:
		rotation += _rotation_speed * delta

func _apply_tier(near: bool, live := true) -> void:
	visible = near
	if body:
		live = live and near
		body.process_mode = Node.PROCESS_MODE_INHERIT if live else Node.PROCESS_MODE_DISABLED
		if live:
			_seat_body()
		else:
			body.linear_velocity = Vector2.ZERO
			body.angular_velocity = 0.0
			body.settle()
	if _collision_area_cached:
		_collision_area_cached.monitoring = near
		_collision_area_cached.monitorable = near

func _get_distance_squared_to_ship() -> float:
	if not _cached_ship or not is_instance_valid(_cached_ship):
		_cached_ship = get_tree().get_first_node_in_group("ship") as Ship
	if not _cached_ship:
		return 0.0
	return global_position.distance_squared_to(_cached_ship.global_position)

func get_orbital_velocity() -> Vector2:
	if body and body.process_mode != Node.PROCESS_MODE_DISABLED:
		return body.linear_velocity
	return carried_velocity

func set_untouchable(v: bool) -> void:
	if untouchable == v:
		return
	untouchable = v
	if _uses_harvest_detection:
		monitorable = not v
	if body == null:
		return
	if v:
		body.settle()
		_untouch_body()
	elif not body.knocked:
		body.settle()

func _untouch_body() -> void:
	body.collision_layer = 0
	body.collision_mask = 0

func on_spawn() -> void:
	_cached_in_range = false
	_tier = -1

	if _uses_harvest_detection:
		monitorable = true

	_collision_area_cached = get_node_or_null("CollisionArea")
	if not _collision_area_cached:
		for child in get_children():
			if child is Node2D:
				var ca = child.get_node_or_null("CollisionArea")
				if ca:
					_collision_area_cached = ca
					break
	if _collision_area_cached:
		_collision_area_cached.monitoring = false
		_collision_area_cached.monitorable = false
	if body:
		body.process_mode = Node.PROCESS_MODE_DISABLED
		body.left_position = Vector2.INF

	if not _orbital_motion:
		_setup_orbital_motion()

	_register_with_minimap.call_deferred()

	_update_offset = randi() % DISTANT_UPDATE_INTERVAL

func on_despawn() -> void:
	_unregister_from_minimap()

	_cached_in_range = false
	spawner_key = ""
	carried_velocity = Vector2.ZERO
	untouchable = false
	modulate = Color.WHITE
	skip_minimap_registration = false

	if _orbital_motion:
		_orbital_motion.initialized = false
		_orbital_motion.orbital_body = null
		_orbital_motion.orbital_angle = 0.0
		_orbital_motion.period_days = 0

	_reset_visual_state()

	rotation = 0.0
	scale = Vector2.ONE
	if body:
		body.process_mode = Node.PROCESS_MODE_DISABLED
		body.linear_velocity = Vector2.ZERO
		body.angular_velocity = 0.0
		body.settle()
		body.left_position = Vector2.INF
		body.well = Callable()

func _update_visual() -> void:
	pass

func _find_visual_node() -> Node2D:
	for child in get_children():
		if child is ColorRect or child is Sprite2D or child is Polygon2D:
			return child as Node2D
		if child.name.contains("Visual") or child.name.contains("Sprite") or child.name.contains("Color"):
			return child as Node2D

	for child in get_children():
		if child is Node2D:
			if not child.visible:
				child.visible = true
			for grandchild in child.get_children():
				if grandchild is ColorRect or grandchild is Sprite2D or grandchild is Polygon2D:
					return grandchild as Node2D
				if grandchild.name.contains("Visual") or grandchild.name.contains("Sprite") or grandchild.name.contains("Color"):
					return grandchild as Node2D

	return null

func _reset_visual_state() -> void:
	var visual = _find_visual_node()
	if not visual:
		return

	if visual is Polygon2D:
		var polygon = visual as Polygon2D
		if polygon.has_meta("original_scale"):
			polygon.scale = polygon.get_meta("original_scale") as Vector2
			polygon.remove_meta("original_scale")
		var c = polygon.color
		polygon.color = Color(c.r, c.g, c.b, 1.0)
	elif visual is ColorRect:
		var color_rect = visual as ColorRect
		color_rect.modulate = Color(1, 1, 1, 1)
		color_rect.scale = Vector2.ONE
	elif "scale" in visual:
		if visual.has_meta("original_scale"):
			visual.scale = visual.get_meta("original_scale") as Vector2
			visual.remove_meta("original_scale")
		if "modulate" in visual:
			visual.modulate = Color(1, 1, 1, 1)

	if "visible" in visual:
		visual.visible = true

func _register_with_minimap() -> void:
	pass

func _register_debris_echo() -> void:
	var minimap = Minimap.get_instance(get_tree())
	if not minimap:
		return
	if debris_target:
		minimap.unregister_target(debris_target)
	debris_target = DebrisMinimapTarget.new(self)
	minimap.register_target(debris_target)

func _unregister_from_minimap() -> void:
	var minimap = Minimap.get_instance(get_tree())
	for target in [minimap_target, debris_target]:
		if target and minimap:
			minimap.unregister_target(target)
	minimap_target = null
	debris_target = null

static func _on_ship_respawned() -> void:
	_cached_ship = null
