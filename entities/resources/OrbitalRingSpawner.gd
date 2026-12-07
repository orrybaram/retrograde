extends Node2D
class_name OrbitalRingSpawner

## Spawns a ring of ScrapNodes and DebrisNodes around a parent Planet or SpaceStation.
## Supports inner/outer radius, density gradient, and a configurable debris_ratio.
## Nodes are drawn from ResourceNodePool for pooled reuse.
##
## The ring is a fixed set of slots, rolled once per new game or load (planets_restored):
## each slot keeps its angle, radius, variant, pose and spin. Nothing in it moves in flight
## unless the ship (or anything loose) knocks it (OrbitalNode's PieceBody); the Calendar
## carries every node along with its body when the day turns, back in its slot and still. A slot that is
## harvested (or handed back to the pool) stays empty for the rest of the day, and at the
## start of the next one (EventBus.day_started) every empty slot is filled again exactly as
## it was rolled. A load restores the day without starting one, so it refills nothing.

@export var resource_scene: PackedScene  # Optional: single resource scene (for backward compatibility)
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
@export var max_resources: int = 50  # Number of scrap nodes to spawn
@export_range(0.0, 1.0) var debris_ratio: float = 0.3  # Ratio of debris to scrap
@export var inner_radius: float = 300.0
@export var outer_radius: float = 800.0
@export_range(0.1, 10.0) var density_gradient: float = 2.0
@export var auto_spawn: bool = true
@export var spawn_batch_size: int = 50

## One entry per slot: {angle, radius, debris, variant, rotation, spin, scale}.
var _slots: Array[Dictionary] = []
## The node filling each slot, or null while it is empty.
var _slot_nodes: Array = []
## The listener each filled slot hangs on its node (returned_to_pool, resource_depleted).
var _slot_handlers: Array = []
## Bumped whenever the slots are thrown away (clear_ring): a spawn still filling in batches
## from before then stops instead of filling slots that are no longer there.
var _generation := 0

var parent_planet: Planet = null
var parent_station: SpaceStation = null
var scene_root: Node2D = null


func _ready() -> void:
	# Find parent planet or space station
	_find_parent_body()
	if parent_planet:
		parent_planet.resized.connect(_on_body_resized)

	# Find scene root (Main) to add spawned resources to
	_find_scene_root()

	# A new day refills the ring; a lost clone's relaunch is one (Session.relaunch)
	EventBus.day_started.connect(_on_day_started)

	if auto_spawn:
		# A new game or a load rolls the ring afresh
		EventBus.planets_restored.connect(_on_planets_restored)
		# The first one is awaited: the world has to be placed before the ring is
		await EventBus.planets_restored
		await spawn_ring()

func _on_planets_restored() -> void:
	# The first planets_restored is the one _ready awaits
	if _slots.is_empty():
		return
	await spawn_ring()

## A new day: every empty slot is full again.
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

func _orbital_body() -> Node2D:
	return parent_planet if parent_planet else parent_station

## The body's authored radius: the slots are rolled against it, and a planet grown by a descent
## (PlanetDescent) spreads its ring by the same factor (_growth), as it carries the ship, so a
## ship sinking inside the ring stays inside it.
func _body_radius() -> float:
	return parent_planet.authored_radius() if parent_planet else 1200.0

func _growth() -> float:
	return parent_planet.size_scale if parent_planet else 1.0

## The planet grew or shrank: every slot out now moves with its ground.
func _on_body_resized() -> void:
	for i in _slot_nodes.size():
		var node: Variant = _slot_nodes[i]
		if node == null or not is_instance_valid(node):
			continue
		_place(node, _slots[i])

func _place(node: Node2D, slot: Dictionary) -> void:
	var body := _orbital_body()
	var angle: float = slot["angle"]
	var radius: float = slot["radius"] * _growth()
	node.global_position = body.global_position + Vector2(cos(angle), sin(angle)) * radius
	var motion = node.get("_orbital_motion")
	if motion:
		motion.orbital_distance = radius
		motion.initial_angle = angle
		motion.initialize(body)

## Roll a fresh set of slots (handing back any ring already out) and fill every one of them.
## The fill runs in batches over several frames; a refill meanwhile only fills the slots
## not reached yet (which the batches then skip), and a clear_ring stops it.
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

	# Fill in batches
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

## Fill every empty slot, each exactly as it was rolled. Draws nothing from RNG.rng itself
## (a scrap piece rolls its own shape and trophy as the pool hands it out, as it always has).
func refill() -> void:
	for i in _slots.size():
		if _slot_nodes[i] == null:
			_fill_slot(i)

## Hand every node back to the pool and forget the slots.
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

## How many slots hold a node right now.
func filled_count() -> int:
	return _slot_nodes.size() - _slot_nodes.count(null)

## The nodes filling the ring right now.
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

	# debris_ratio controls what fraction of the slots are debris
	var total_count := max_resources
	var debris_count := int(total_count * debris_ratio)
	var scrap_count := total_count - debris_count

	# Shuffle the kinds so debris is interleaved evenly around the ring
	var node_types: Array[bool] = []  # true = debris, false = scrap
	for j in range(scrap_count):
		node_types.append(false)
	for j in range(debris_count):
		node_types.append(true)
	for j in range(node_types.size() - 1, 0, -1):
		var k = RNG.rng.randi() % (j + 1)
		var tmp = node_types[j]
		node_types[j] = node_types[k]
		node_types[k] = tmp

	# Every slot evenly spaced by angle, its radius biased toward the inner edge
	var angle_step := TAU / maxi(total_count, 1)
	var debris_variants := ["Debris1", "Debris2", "Debris3", "Debris4", "Debris5"]
	for i in total_count:
		var is_debris := node_types[i]
		var radius_range := absolute_outer_radius - absolute_inner_radius
		var radius := absolute_inner_radius + radius_range * pow(RNG.rng.randf(), 1.0 / density_gradient)
		var variant: String
		if is_debris:
			variant = debris_variants[RNG.rng.randi() % debris_variants.size()]
		else:
			var scene: PackedScene = scenes[RNG.rng.randi() % scenes.size()]
			variant = scene.resource_path.get_file().get_basename()
		var pose := RNG.rng.randf() * TAU
		var spin := RNG.rng.randf_range(-0.5, 0.5)
		var size := RNG.rng.randf_range(0.5, 1.0)
		_slots.append({
			"angle": i * angle_step,
			"radius": radius,
			"debris": is_debris,
			"variant": variant,
			"rotation": pose,
			"spin": spin,
			"scale": size,
		})
		_slot_nodes.append(null)
		_slot_handlers.append(null)

func _fill_slot(i: int) -> void:
	# Already filled (a refill got here before the spawn's batch did)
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
	# Held at its slot around the body, placed for today
	_place(node, slot)

	# The slot empties the moment it is harvested, or if anything hands the node back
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

## Slot `i` is empty: let go of its node (which carries on, e.g. breaking up, on its own).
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
