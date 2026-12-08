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
##
## Round a body you can descend into (PlanetDescent), a ring belongs to one of two layers
## (`layer`):
## - ORBIT: the body's orbital scrap, what the ship falls into step with to sink into its
##   orbit. It is strung in clumps through the descent band (a share of the body's current
##   radius), circles at the circular speed for its distance, and grows and shrinks with the
##   body: far below it is specks, and out of reach (OrbitalNode.untouchable) until the
##   ship is in orbit. In orbit it is real scrap: the ring carries each piece round only
##   until something knocks it, and from then on the piece falls round the body under the
##   same pull as the ship (pull_at), so a nudge bends its orbit and a hard knock throws it
##   out. Only a knocked piece near the ship (a live body) pays for that; the rest are just
##   placed on their circles. The ship rising out puts every piece back in its slot.
##   Far below it is hazed toward the night with the body and draws under deep space
##   (orbit_look).
## - DEEP: loose scrap in deep space, a random cloud round the far-below body outside its
##   gravity, at full size. As the ship sinks it rushes outward and grows with the zoom
##   (deep_zoom), so the ship seems to push through it, and fades; in orbit it is out of
##   reach.
## Neither layer can be touched while the ship is on its way between them (SINKING, RISING):
## the scrap rushing past is scenery, not something to crash into.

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

enum Layer { FIXED, ORBIT, DEEP }
## Which descent layer this ring is in (see the top). FIXED: the plain ring, rolled round
## the authored ground and holding still.
@export var layer: Layer = Layer.FIXED
## ORBIT: pieces strung in this many clumps.
@export var clumps: int = 16

## A body's scrap is only carried round its orbit while the ship is this near its field's
## edge: past it, every piece is out of the ship's range (OrbitalNode.ACTIVE_DISTANCE_SQ).
const CARRY_MARGIN := 2600.0
## Deep-space scrap fades as (1 - depth) to this power.
const DEEP_FADE := 1.6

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
var _descent: PlanetDescent = null
var _untouchable := false
var _ship: Ship = null
var parent_station: SpaceStation = null
var scene_root: Node2D = null


func _ready() -> void:
	# Find parent planet or space station
	_find_parent_body()

	# Find scene root (Main) to add spawned resources to
	_find_scene_root()

	# A new day refills the ring; a lost clone's relaunch is one (Session.relaunch)
	EventBus.day_started.connect(_on_day_started)
	if layer != Layer.FIXED and parent_planet:
		parent_planet.resized.connect(_on_resized)
		_find_descent.call_deferred()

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

func _find_descent() -> void:
	_descent = parent_planet.get_node_or_null("Descent") as PlanetDescent
	if _descent and layer == Layer.ORBIT:
		_descent.scrap_ring = true

func _orbital_body() -> Node2D:
	return parent_planet if parent_planet else parent_station

## The body's authored radius: the slots are rolled against it. A body shrunk far below
## (PlanetDescent) leaves its ring where it is, round its authored ground.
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

## How far out slot `slot` is now: FIXED its rolled radius; ORBIT its share of the band
## round the body as it is now; DEEP its far-below distance, spread with the zoom as the
## ship sinks.
func _slot_radius(slot: Dictionary) -> float:
	match layer:
		Layer.ORBIT:
			return band_radius(float(slot["radius"]), parent_planet.radius, parent_planet.descent_band)
		Layer.DEEP:
			return deep_radius(float(slot["radius"]), parent_planet.size_scale, _far())
	return slot["radius"]

func _far() -> float:
	return PlanetDescent.far_scale_of(parent_planet)

## A piece at `share` (0 inner, 1 outer) of the descent band round a body `body_radius` across:
## its own `band` (Planet.descent_band), or the default.
static func band_radius(share: float, body_radius: float, band := Vector2.ZERO) -> float:
	if band == Vector2.ZERO:
		return body_radius * lerpf(PlanetDescent.band_inner, PlanetDescent.band_outer, share)
	return body_radius * lerpf(band.x, band.y, share)

## A deep-space piece `far_dist` out from a body far below, as the body is at `size_scale`
## (`far` far below): the cloud spreads with the zoom as the ship sinks.
static func deep_radius(far_dist: float, size_scale: float, far: float) -> float:
	return far_dist * deep_zoom(size_scale, far)

## How much deep space has zoomed in round a body at `size_scale` (`far` far below): 1 far
## below, growing with the body as the ship sinks. Each piece spreads out and grows by it.
static func deep_zoom(size_scale: float, far: float) -> float:
	return size_scale / maxf(far, 0.0001)

## How orbital scrap looks at `depth`: [modulate, z]. Far below it is washed toward the night
## with its body (PlanetDescent.haze_for) and drawn under deep space, over the body's disc.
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

## How opaque deep-space scrap is at `depth`.
static func deep_alpha(depth: float) -> float:
	return pow(1.0 - clampf(depth, 0.0, 1.0), DEEP_FADE)

## Whether a ring in `ring_layer` is out of the ship's reach while its body's descent is at
## `at` (PlanetDescent.Layer): orbital scrap until the ship is in orbit, deep-space scrap
## once it starts to sink and until it has risen all the way out. Both are out of reach on
## the way between.
static func out_of_reach(ring_layer: Layer, at: PlanetDescent.Layer) -> bool:
	match ring_layer:
		Layer.ORBIT:
			return at != PlanetDescent.Layer.ORBIT
		Layer.DEEP:
			return at != PlanetDescent.Layer.FAR
	return false

## Where this ring's body's descent is now: FAR or ORBIT by its ghost before the descent is found.
func _descent_layer() -> PlanetDescent.Layer:
	if _descent:
		return _descent.layer
	return PlanetDescent.Layer.FAR if parent_planet.ghost else PlanetDescent.Layer.ORBIT

## The pull on knocked orbital scrap at `pos` (global): an acceleration, the one the body puts
## on the ship there (PlanetGravityField), so a piece knocked in step with the ship keeps the
## orbit the ring carried it on. None far below.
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
	# Every piece round at the circular speed for its distance, the way the dust ran
	var strength := parent_planet._get_gravity_strength()
	for i in _slots.size():
		var slot: Dictionary = _slots[i]
		var r := _slot_radius(slot)
		var speed := PlanetDescent.circular_speed(strength, r, ship.mass)
		var w := speed / r
		# Vector2.orthogonal() turns the angle backwards on screen, so prograde counts down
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

## Whether live body `body` was hit this step: moving off the velocity it was carried at.
## The piece knocks it loose at its own next physics frame; carried on to its slot first, the
## piece would re-seat it there and the hit would be lost.
static func _hit(body: PieceBody) -> bool:
	if body.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	var off := body.linear_velocity - body.carried
	return off.length_squared() > PieceBody.KNOCKED_SPEED * PieceBody.KNOCKED_SPEED

## The body grew or shrank: every piece still in its slot goes with it.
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
	match layer:
		Layer.ORBIT:
			# A share of the band, 0 to 1
			absolute_inner_radius = 0.0
			absolute_outer_radius = 1.0
		Layer.DEEP:
			# From the far-below body's centre
			absolute_inner_radius = inner_radius
			absolute_outer_radius = outer_radius
	var clump_angles: Array[float] = []
	for c in maxi(clumps, 1):
		clump_angles.append(RNG.rng.randf() * TAU)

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
	if layer != Layer.FIXED and parent_planet:
		node.untouchable = out_of_reach(layer, _descent_layer())
	if node.body:
		node.body.well = pull_at if layer == Layer.ORBIT else Callable()
	_look(node)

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
