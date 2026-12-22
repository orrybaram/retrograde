extends Node2D
class_name OrbitalRingSpawner

@export var resource_scene: PackedScene
@export var scrap_scenes: Array[PackedScene] = [
	preload("res://entities/resources/Scrap1.tscn"),
	preload("res://entities/resources/Scrap2.tscn"),
	preload("res://entities/resources/Scrap3.tscn"),
	preload("res://entities/resources/Scrap4.tscn"),
	preload("res://entities/resources/Scrap5.tscn")
]
@export var debris_scenes: Array[PackedScene] = [
	preload("res://entities/resources/Debris1.tscn"),
	preload("res://entities/resources/Debris2.tscn"),
	preload("res://entities/resources/Debris3.tscn"),
	preload("res://entities/resources/Debris4.tscn"),
	preload("res://entities/resources/Debris5.tscn")
]
@export var max_resources: int = 50
@export_range(0.0, 1.0) var debris_ratio: float = 0.3
@export var inner_radius: float = 300.0
@export var outer_radius: float = 800.0
@export_range(0.1, 10.0) var density_gradient: float = 2.0
@export var auto_spawn: bool = true
@export var spawn_batch_size: int = 50

enum Layer { FIXED, ORBIT, DEEP }
@export var layer: Layer = Layer.FIXED
@export var clumps: int = 16
@export_range(0.0, 1.0) var hull_share := 0.0

const HULL_VARIANTS := ["HullWindows", "HullBoat", "HullRib", "HullNeck"]

const CARRY_MARGIN := 2600.0
const DEEP_FADE := 1.6

var _slots: Array[Dictionary] = []
var _slot_nodes: Array = []
var _slot_handlers: Array = []
var _generation := 0

var parent_planet: Planet = null
var _descent: PlanetDescent = null
var _untouchable := false
var _ship: Ship = null
var parent_station: SpaceStation = null
var scene_root: Node2D = null


func _ready() -> void:
	_find_parent_body()

	_find_scene_root()

	EventBus.day_started.connect(_on_day_started)
	if layer != Layer.FIXED and parent_planet:
		parent_planet.resized.connect(_on_resized)
		_find_descent.call_deferred()

	if auto_spawn:
		EventBus.planets_restored.connect(_on_planets_restored)
		# The world must be placed before the ring is.
		await EventBus.planets_restored
		await spawn_ring()

func _on_planets_restored() -> void:
	if _slots.is_empty():
		return
	await spawn_ring()

func _on_day_started(_day: int) -> void:
	refill()

func _find_parent_body() -> void:
	var current = get_parent()
	while current:
		if current is Planet:
			parent_planet = current as Planet
			return
		elif current is SpaceStation:
			parent_station = current as SpaceStation
			return
		current = current.get_parent()

func _find_scene_root() -> void:
	var current = get_parent()
	while current:
		var parent = current.get_parent()
		if parent == null or parent == get_tree().root:
			scene_root = current as Node2D
			return
		current = parent

	if not scene_root:
		var root = get_tree().root
		var main = root.get_child(0) as Node2D
		if main:
			scene_root = main

func _scrap_scenes_to_use() -> Array[PackedScene]:
	if resource_scene:
		return [resource_scene]
	return scrap_scenes

func _find_descent() -> void:
	_descent = parent_planet.get_node_or_null("Descent") as PlanetDescent
	if _descent and layer == Layer.ORBIT:
		_descent.scrap_ring = true

func _orbital_body() -> Node2D:
	return parent_planet if parent_planet else parent_station

func _body_radius() -> float:
	return parent_planet.authored_radius() if parent_planet else 1200.0

func _place(node: Node2D, slot: Dictionary) -> void:
	var body := _orbital_body()
	var angle: float = slot["angle"]
	var radius := _slot_radius(slot)
	match layer:
		Layer.ORBIT:
			node.scale = Vector2.ONE * float(slot["scale"]) * parent_planet.size_scale
		Layer.DEEP:
			node.scale = Vector2.ONE * float(slot["scale"]) * deep_zoom(parent_planet.size_scale, _far())
	node.global_position = body.global_position + Vector2(cos(angle), sin(angle)) * radius
	var motion = node.get("_orbital_motion")
	if motion:
		motion.orbital_distance = radius
		motion.initial_angle = angle
		motion.initialize(body)

func _slot_radius(slot: Dictionary) -> float:
	match layer:
		Layer.ORBIT:
			return band_radius(float(slot["radius"]), parent_planet.radius, parent_planet.descent_band)
		Layer.DEEP:
			return deep_radius(float(slot["radius"]), parent_planet.size_scale, _far())
	return slot["radius"]

func _far() -> float:
	return PlanetDescent.far_scale_of(parent_planet)

static func band_radius(share: float, body_radius: float, band := Vector2.ZERO) -> float:
	if band == Vector2.ZERO:
		return body_radius * lerpf(PlanetDescent.band_inner, PlanetDescent.band_outer, share)
	return body_radius * lerpf(band.x, band.y, share)

static func deep_radius(far_dist: float, size_scale: float, far: float) -> float:
	return far_dist * deep_zoom(size_scale, far)

static func deep_zoom(size_scale: float, far: float) -> float:
	return size_scale / maxf(far, 0.0001)

static func orbit_look(depth: float) -> Array:
	var keep := 1.0 - PlanetDescent.haze_for(depth) * PlanetDescent.SCRAP_HAZE
	return [Color(keep, keep, keep, 1.0), PlanetDescent.FAR_Z + 1 if depth < 1.0 else 0]

func _look(piece: Node2D) -> void:
	match layer:
		Layer.ORBIT:
			var look := orbit_look(_descent.depth if _descent else 0.0)
			piece.modulate = look[0]
			piece.z_index = look[1]
		Layer.DEEP:
			piece.modulate = Color(1, 1, 1, deep_alpha(_descent.depth if _descent else 0.0))
			piece.z_index = 0
		_:
			piece.modulate = Color.WHITE
			piece.z_index = 0

static func deep_alpha(depth: float) -> float:
	return pow(1.0 - clampf(depth, 0.0, 1.0), DEEP_FADE)

static func out_of_reach(ring_layer: Layer, at: PlanetDescent.Layer) -> bool:
	match ring_layer:
		Layer.ORBIT:
			return at != PlanetDescent.Layer.ORBIT
		Layer.DEEP:
			return at != PlanetDescent.Layer.FAR
	return false

func _descent_layer() -> PlanetDescent.Layer:
	if _descent:
		return _descent.layer
	return PlanetDescent.Layer.FAR if parent_planet.ghost else PlanetDescent.Layer.ORBIT

func pull_at(pos: Vector2) -> Vector2:
	if parent_planet == null or parent_planet.ghost or _ship == null or not is_instance_valid(_ship):
		return Vector2.ZERO
	var to := parent_planet.global_position - pos
	var d := to.length()
	if d < 1.0 or d > parent_planet.field_radius() or parent_planet.pull_scale <= 0.0:
		return Vector2.ZERO
	var force := PlanetGravityField.pull(parent_planet._get_gravity_strength(), d, parent_planet.radius, false) \
		/ maxf(parent_planet.parallax, 0.01) * parent_planet.pull_scale
	return to / d * force / maxf(_ship.mass, 0.001)

func _physics_process(dt: float) -> void:
	if layer == Layer.FIXED or parent_planet == null or _slots.is_empty():
		return
	_ship = get_tree().get_first_node_in_group("ship") as Ship
	if _ship == null:
		return
	var ship := _ship
	var out := out_of_reach(layer, _descent_layer())
	if out != _untouchable:
		_untouchable = out
		for node in _slot_nodes:
			if node != null:
				node.untouchable = _untouchable
	if layer != Layer.ORBIT:
		return
	var dist := ship.global_position.distance_to(parent_planet.global_position)
	if dist > parent_planet.field_radius() + CARRY_MARGIN:
		return
	var strength := parent_planet._get_gravity_strength()
	for i in _slots.size():
		var slot: Dictionary = _slots[i]
		var r := _slot_radius(slot)
		var speed := PlanetDescent.circular_speed(strength, r, ship.mass)
		var w := speed / r
		slot["angle"] = wrapf(float(slot["angle"]) + (w if parent_planet.retrograde else -w) * dt, 0.0, TAU)
		var node: Variant = _slot_nodes[i]
		if node == null or not is_instance_valid(node):
			continue
		var piece := node as OrbitalNode
		if piece.body and (piece.body.knocked or _hit(piece.body)):
			continue
		var offset := Vector2.from_angle(slot["angle"]) * r
		piece.carried_velocity = parent_planet.linear_velocity + PlanetDescent.dust_velocity(offset, speed, parent_planet.retrograde)
		piece.global_position = parent_planet.global_position + offset

# Check before re-seating a piece in its slot, or the hit is lost.
static func _hit(body: PieceBody) -> bool:
	if body.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	var off := body.linear_velocity - body.carried
	return off.length_squared() > PieceBody.KNOCKED_SPEED * PieceBody.KNOCKED_SPEED

func _on_resized() -> void:
	for i in _slots.size():
		var node: Variant = _slot_nodes[i]
		if node == null or not is_instance_valid(node):
			continue
		var piece := node as OrbitalNode
		_look(piece)
		if piece.body and piece.body.knocked:
			continue
		_place(piece, _slots[i])

func spawn_ring() -> void:
	var scenes := _scrap_scenes_to_use()
	if scenes.is_empty():
		push_error("No resource scenes configured in OrbitalRingSpawner!")
		return

	if not parent_planet and not parent_station:
		push_error("OrbitalRingSpawner must be a child of a Planet or SpaceStation!")
		return

	if not scene_root:
		push_error("Could not find scene root to spawn resources!")
		return

	if inner_radius >= outer_radius:
		push_error("OrbitalRingSpawner: inner_radius must be less than outer_radius!")
		return

	clear_ring()
	_roll_slots(scenes)
	var generation := _generation

	var filled := 0
	while filled < _slots.size():
		var batch_end := mini(filled + spawn_batch_size, _slots.size())
		for i in range(filled, batch_end):
			_fill_slot(i)
		filled = batch_end
		if filled < _slots.size():
			await get_tree().process_frame
			if generation != _generation or not is_inside_tree():
				return

func refill() -> void:
	for i in _slots.size():
		if _slot_nodes[i] == null:
			_fill_slot(i)

func clear_ring() -> void:
	for i in _slots.size():
		var node: Variant = _slot_nodes[i]
		_vacate(i)
		if is_instance_valid(node):
			ResourceNodePool.return_instance(node)
	_slots.clear()
	_slot_nodes.clear()
	_slot_handlers.clear()
	_generation += 1

func filled_count() -> int:
	return _slot_nodes.size() - _slot_nodes.count(null)

func nodes() -> Array[OrbitalNode]:
	var out: Array[OrbitalNode] = []
	for node in _slot_nodes:
		if node != null:
			out.append(node)
	return out

func _roll_slots(scenes: Array[PackedScene]) -> void:
	_slots.clear()
	_slot_nodes.clear()
	_slot_handlers.clear()

	var absolute_inner_radius := _body_radius() + inner_radius
	var absolute_outer_radius := _body_radius() + outer_radius
	match layer:
		Layer.ORBIT:
			absolute_inner_radius = 0.0
			absolute_outer_radius = 1.0
		Layer.DEEP:
			absolute_inner_radius = inner_radius
			absolute_outer_radius = outer_radius
	var clump_angles: Array[float] = []
	for c in maxi(clumps, 1):
		clump_angles.append(RNG.rng.randf() * TAU)

	var total_count := max_resources
	var debris_count := int(total_count * debris_ratio)
	var scrap_count := total_count - debris_count

	var node_types: Array[bool] = []
	for j in range(scrap_count):
		node_types.append(false)
	for j in range(debris_count):
		node_types.append(true)
	for j in range(node_types.size() - 1, 0, -1):
		var k = RNG.rng.randi() % (j + 1)
		var tmp = node_types[j]
		node_types[j] = node_types[k]
		node_types[k] = tmp

	# Not RNG.rng, or the look of a piece would change what the ring rolls
	var looks := RandomNumberGenerator.new()
	looks.seed = hash("%s#hull%d" % [_orbital_body().name, layer])
	var hulls := looks.randi() % HULL_VARIANTS.size()
	var angle_step := TAU / maxi(total_count, 1)
	var debris_variants := ["Debris1", "Debris2", "Debris3", "Debris4", "Debris5"]
	for i in total_count:
		var is_debris := node_types[i]
		var radius_range := absolute_outer_radius - absolute_inner_radius
		var radius := absolute_inner_radius + radius_range * pow(RNG.rng.randf(), 1.0 / density_gradient)
		var variant: String
		var hull := false
		if is_debris:
			variant = debris_variants[RNG.rng.randi() % debris_variants.size()]
			if looks.randf() < hull_share:
				variant = HULL_VARIANTS[hulls % HULL_VARIANTS.size()]
				hulls += 1
				hull = true
		else:
			var scene: PackedScene = scenes[RNG.rng.randi() % scenes.size()]
			variant = scene.resource_path.get_file().get_basename()
		var pose := RNG.rng.randf() * TAU
		var spin := RNG.rng.randf_range(-0.5, 0.5)
		var size := RNG.rng.randf_range(0.5, 1.0)
		var angle := i * angle_step
		match layer:
			Layer.ORBIT:
				angle = clump_angles[i % clump_angles.size()] + RNG.rng.randf_range(-0.25, 0.25)
			Layer.DEEP:
				angle = RNG.rng.randf() * TAU
		_slots.append({
			"angle": angle,
			"radius": radius,
			"debris": is_debris,
			"variant": variant,
			"rotation": pose,
			"spin": spin,
			# Hull pieces keep the scale of the wreck they came off
			"scale": 1.0 if hull else size,
		})
		_slot_nodes.append(null)
		_slot_handlers.append(null)

func _fill_slot(i: int) -> void:
	if i >= _slots.size() or _slot_nodes[i] != null:
		return
	var slot: Dictionary = _slots[i]
	var node := ResourceNodePool.get_instance(slot["variant"], scene_root)
	if not node:
		push_warning("Failed to get node from pool")
		return

	node.rotation = slot["rotation"]
	node._rotation_speed = slot["spin"]
	node.scale = Vector2.ONE * float(slot["scale"])
	_place(node, slot)
	if layer != Layer.FIXED and parent_planet:
		node.untouchable = out_of_reach(layer, _descent_layer())
	if node.body:
		node.body.well = pull_at if layer == Layer.ORBIT else Callable()
	_look(node)

	var handler := _vacate.bind(i)
	node.returned_to_pool.connect(handler)
	var scrap := node as ScrapNode
	if scrap:
		scrap.amount = 1
		scrap.max_amount = 1
		scrap.resource_depleted.connect(handler)
	_slot_nodes[i] = node
	_slot_handlers[i] = handler

	node._update_visual()

func _vacate(i: int) -> void:
	var node: Variant = _slot_nodes[i]
	var handler: Variant = _slot_handlers[i]
	_slot_nodes[i] = null
	_slot_handlers[i] = null
	if not is_instance_valid(node) or not handler is Callable:
		return
	if node.returned_to_pool.is_connected(handler):
		node.returned_to_pool.disconnect(handler)
	if node is ScrapNode and node.resource_depleted.is_connected(handler):
		node.resource_depleted.disconnect(handler)
