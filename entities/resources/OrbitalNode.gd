extends Area2D
class_name OrbitalNode

## Base class for all pooled orbital resource nodes (ScrapNode, DebrisNode).
## Manages OrbitalMotion, the piece's physical body, and minimap registration. Its orbit
## holds it in place in flight and the Calendar re-places it when the day turns
## (OrbitalMotion.place_for_day); the only thing that moves it in between is being hit.
##
## A piece is a real, light body (PieceBody, a top-level child carrying its collision
## polygon): the ship knocks it tumbling off and feels the weight of it, and it drifts on until the
## day turns, when it is seated back at its place, still. Untouched it only turns its gentle
## idle spin. While its body is live the piece follows it (`_follow_body`); anything else
## placing the piece (a spawner, the day's orbit, a warp) re-seats the body there.
##
## One distance tier is left, and it is not about orbits: only a node near the ship spins,
## is drawn, and has its body in the physics space. A ring holds hundreds of these, and a
## live body is fitted into the broadphase every frame it turns. Far out the body is
## removed from the space altogether (a piece knocked out there just stops where it is).
## Far out is well past the camera's view; nothing reads a node's `visible` (the scope asks
## MinimapTarget.is_minimap_visible, and only big things carry a SonarSurface).
##
## The root area the harvest cone finds stays monitorable at any distance: it only moves
## when knocked, so it costs the broadphase nothing at rest, and turning it on while the
## cone already overlaps it (a warp, a Gate transit) never fires the cone's area_entered.
##
## A node without a body (DerelictShip: it drifts by hand) keeps the old bump instead: its
## CollisionArea throws the ship back off it and dents it above DAMAGE_SPEED_THRESHOLD.

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")

signal returned_to_pool

@export var color: Color = Colors.HULL_LIGHT
@export var min_scale: float = 0.8

## Within this of the ship a node spins, shows and has its body live; further out none of them.
const ACTIVE_DISTANCE_SQ: float = 2500.0 * 2500.0
## How often (physics frames) a node out of range looks again; staggered by `_update_offset`.
const DISTANT_UPDATE_INTERVAL: int = 60
static var _cached_ship: Ship = null
var _update_offset: int = 0
var _cached_in_range: bool = false
## The tier last applied by _apply_tier: 2 near and live, 1 near but untouchable (no live
## body), 0 far, -1 not yet (fresh from the pool).
var _tier: int = -1

## A piece's mass: its collision polygon's area (px², scale included) times `_density()`,
## held to `_mass_range()`. Far under the ship's 3.0 (Main.tscn).
const MASS_FLOOR := 0.08

# Bump constants for a node without a body (DerelictShip)
const DAMAGE_SPEED_THRESHOLD: float = 150.0
const DAMAGE_PER_SPEED: float = 0.50
const COLLISION_SLOWDOWN: float = 0.3
## The knock speed (px/s) that gets the deepest, loudest bump; slower knocks thunk lighter.
const BUMP_FULL_SPEED: float = 300.0

var _orbital_motion = null
var _rotation_speed: float = 0.0
var _collision_area_cached: Area2D = null
## The piece's physical body, or null (a node that moves itself: DerelictShip).
var body: PieceBody = null
## Each collision polygon on `body`, with its transform from the piece at scale 1.
var _body_shapes: Array = []
## The scale the body's shapes and mass were built for.
var _seat_scale := Vector2.ZERO
var minimap_target: ResourceMinimapTarget = null
## The plain debris echo: a DebrisNode's only target, and unfound scrap's until a Sweep lights it.
var debris_target: DebrisMinimapTarget = null
var spawner_key: String = ""
## Carried round its body's orbit at this velocity (OrbitalRingSpawner's orbital scrap);
## zero for a piece that holds still.
var carried_velocity := Vector2.ZERO
## Out of reach: out of the ship's layer (PlanetDescent). Orbital scrap seen from far below is
## only specks; deep-space scrap is spread off and faded out while the ship is in orbit. No
## body to bump, no ping reaches it (SonarPulse.out_of_layer), and the harvest cone can't
## find it.
var untouchable := false: set = set_untouchable
var skip_minimap_registration: bool = false

## Whether this node type uses harvest detection via root Area2D monitoring.
## ScrapNode sets true, DebrisNode sets false.
var _uses_harvest_detection: bool = false

func _ready() -> void:
	_update_offset = randi() % DISTANT_UPDATE_INTERVAL

	_setup_orbital_motion()

	# Collision Area2D (polygon) - for damage/slowdown
	_collision_area_cached = get_node_or_null("CollisionArea")
	if not _collision_area_cached:
		# Check one level deeper (Node2D/CollisionArea structure)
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

	# Clear cached ship when ship respawns
	if not EventBus.ship_respawned.is_connected(_on_ship_respawned):
		EventBus.ship_respawned.connect(_on_ship_respawned)

	# Initialize visual
	_update_visual()

	# Register with minimap
	_register_with_minimap.call_deferred()

func _setup_orbital_motion() -> void:
	_orbital_motion = OrbitalMotionClass.new()
	_orbital_motion.auto_initialize = false
	_orbital_motion.position_mode = OrbitalMotionClass.PositionMode.GLOBAL
	add_child(_orbital_motion)

## Whether this node is a physical piece. Off for anything that moves itself.
func _wants_body() -> bool:
	return true

## Density (mass per px²) and the mass range: overridden per kind.
func _density() -> float:
	return 0.0001

func _mass_range() -> Vector2:
	return Vector2(MASS_FLOOR, 0.6)

## Move the CollisionArea's polygons onto a PieceBody and drop the area: the body is the
## piece's collision from here on.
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

## Shapes and mass for the piece's current scale.
func _fit_body_to_scale() -> void:
	_seat_scale = scale
	var scaled := Transform2D(0.0, scale, 0.0, Vector2.ZERO)
	var area := 0.0
	for pair in _body_shapes:
		var shape := pair[0] as CollisionPolygon2D
		shape.transform = scaled * (pair[1] as Transform2D)
		area += PieceBody.polygon_area(shape.polygon, shape.transform)
	var limits := _mass_range()
	body.mass = clampf(area * _density(), limits.x, limits.y)

## Put the body at the piece's pose, still but for its idle spin.
func _seat_body() -> void:
	if scale != _seat_scale:
		_fit_body_to_scale()
	body.seat(Transform2D(global_rotation, global_position), _rotation_speed, carried_velocity)
	if untouchable:
		_untouch_body()

## Before each step. The body takes the piece along after the step (PieceBody._lead); found
## placed somewhere else since (a spawner, the day's orbit, a warp), the piece seats its
## body there instead. A body set moving (by a hit) is knocked loose.
func _follow_body() -> void:
	if not body.holds_follower() or scale != _seat_scale:
		_seat_body()
		return
	var v := body.linear_velocity
	body.velocity_before_step = v
	var off := v - body.carried
	if not untouchable and not body.knocked and off.length_squared() > PieceBody.KNOCKED_SPEED * PieceBody.KNOCKED_SPEED:
		body.knock()
		# Heard where it happened (pieces knock each other too); a harder knock thunks deeper.
		Sfx.play_at(&"bump", body.global_position, clampf(v.length() / BUMP_FULL_SPEED, 0.0, 1.0))

# Bodiless nodes only (DerelictShip): the collision area's polygon bounces and dents what
# hits it. Per shape, so a knock on Freight clamped to the ship bounces the ship without
# reaching its hull, and loose Freight bounces off the same way the ship does.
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
		# Reflect the body's velocity off the collision normal
		var collision_normal = (hit_at - global_position).normalized()
		var velocity_along_normal = relative_velocity.dot(collision_normal)
		if on_load:
			ship.knock_load(-velocity_along_normal)

		# Only bounce if moving toward the debris
		if velocity_along_normal < 0:
			var bounce = relative_velocity - 2.0 * velocity_along_normal * collision_normal
			rigid.linear_velocity = orbital_vel + bounce * COLLISION_SLOWDOWN

	if ship and not on_load and relative_speed > DAMAGE_SPEED_THRESHOLD:
		var damage = int((relative_speed - DAMAGE_SPEED_THRESHOLD) * DAMAGE_PER_SPEED)
		if damage > 0:
			ship.take_damage(damage, false)  # debris dents, it never kills

func _on_collision_area_exited(_body: Node2D) -> void:
	pass

func _physics_process(delta: float) -> void:
	# In range: look every frame. Out of it: every DISTANT_UPDATE_INTERVAL frames. Fresh from
	# the pool, look at once: a node spawned beside the ship (a cell rebuilt on a new day)
	# would otherwise sit hidden for up to a second before its first look.
	if _tier < 0 or _cached_in_range or (Engine.get_physics_frames() + _update_offset) % DISTANT_UPDATE_INTERVAL == 0:
		_cached_in_range = _get_distance_squared_to_ship() <= ACTIVE_DISTANCE_SQ

	var in_range := _cached_in_range
	# 0 far; 1 near but out of reach (untouchable, so no live body); 2 near and live
	var tier := (1 if untouchable else 2) if in_range else 0
	if tier != _tier:
		_tier = tier
		_apply_tier(in_range, tier == 2)

	if not in_range:
		return
	if body and tier == 2:
		_follow_body()
	# Cosmetic self-spin for a node without a body, only where it can be seen
	elif _rotation_speed != 0.0:
		rotation += _rotation_speed * delta

## Near: drawn, its body (or collision polygon) live. Far: hidden, the body out of the
## physics space - knocked or not, it stops where it is. An untouchable piece (orbital scrap
## seen from deep space) is drawn but keeps its body out of the space too: it would meet
## nothing, and the ring moves it every step.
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

## Nothing orbits in flight (the Calendar moves bodies only when the day turns) but orbital
## scrap (carried_velocity): a piece moves only when knocked, at its body's velocity.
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
		# Knocked loose or not, it goes back to its slot: the ring carries it from here
		body.settle()
		_untouch_body()
	elif not body.knocked:
		body.settle()

func _untouch_body() -> void:
	body.collision_layer = 0
	body.collision_mask = 0

## Called when retrieved from pool. Re-register with systems.
func on_spawn() -> void:
	_cached_in_range = false
	_tier = -1

	if _uses_harvest_detection:
		monitorable = true

	# Recache collision area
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
	# Out of the space until its first look puts it near; seated from wherever it is put
	if body:
		body.process_mode = Node.PROCESS_MODE_DISABLED
		body.left_position = Vector2.INF

	if not _orbital_motion:
		_setup_orbital_motion()

	_register_with_minimap.call_deferred()

	_update_offset = randi() % DISTANT_UPDATE_INTERVAL

## Called when returning to pool. Unregister and reset all state.
func on_despawn() -> void:
	_unregister_from_minimap()

	# Reset state variables
	_cached_in_range = false
	spawner_key = ""
	carried_velocity = Vector2.ZERO
	untouchable = false
	modulate = Color.WHITE
	skip_minimap_registration = false

	# Reset orbital motion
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
	# Base implementation - subclasses can override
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
	# Virtual - subclasses override
	pass

## Put this node on the scope as plain debris (DebrisMinimapTarget).
func _register_debris_echo() -> void:
	var minimap = Minimap.get_instance(get_tree())
	if not minimap:
		return
	if debris_target:
		minimap.unregister_target(debris_target)
	debris_target = DebrisMinimapTarget.new(self)
	minimap.register_target(debris_target)

## Take every echo this node has off the scope.
func _unregister_from_minimap() -> void:
	var minimap = Minimap.get_instance(get_tree())
	for target in [minimap_target, debris_target]:
		if target and minimap:
			minimap.unregister_target(target)
	minimap_target = null
	debris_target = null

static func _on_ship_respawned() -> void:
	_cached_ship = null
