extends GdUnitTestSuite

## A planet's scrap/debris ring on the day model (entities/resources/OrbitalRingSpawner.gd,
## OrbitalNode.gd): its nodes hold still in flight unless knocked, are put back still when the
## day turns (following their body),
## a harvested slot stays empty until the next day starts, and the scope reads each node
## where it really is.

const PLANET_SCENE := preload("res://entities/Planet/Planet.tscn")
const RING_SIZE := 12

var _world: Node2D
var _moon: Planet
var _ring: OrbitalRingSpawner


func before_test() -> void:
	Calendar.restore(Calendar.FIRST_DAY)
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	var planet := _body(_world, "Veld", 0.0, 0)
	planet.enable_orbiting = false
	# A moon that moves when the day turns, so the ring has somewhere to follow it to
	_moon = _body(planet, "Rook", 20000.0, 4)
	_ring = auto_free(OrbitalRingSpawner.new()) as OrbitalRingSpawner
	_ring.auto_spawn = false
	_ring.max_resources = RING_SIZE
	_ring.debris_ratio = 0.25
	_moon.add_child(_ring)
	_ring.scene_root = _world
	await _ring.spawn_ring()


func after_test() -> void:
	if is_instance_valid(_ring):
		_ring.clear_ring()
	Calendar.restore(Calendar.FIRST_DAY)


func _body(parent: Node, body_name: String, distance: float, period: int) -> Planet:
	var body := auto_free(PLANET_SCENE.instantiate()) as Planet
	body.name = body_name
	body.radius = 200.0
	body.orbital_distance = distance
	body.period_days = period
	parent.add_child(body)
	for grown in body.get_ore_deposits():
		grown.free()
	return body


func _scrap() -> Array[ScrapNode]:
	var out: Array[ScrapNode] = []
	for node in _ring.nodes():
		if node is ScrapNode and not node is DebrisNode:
			out.append(node)
	return out


## Each node's offset from the moon, keyed by the slot it fills.
func _offsets() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for node in _ring._slot_nodes:
		out.append((node as Node2D).global_position - _moon.global_position if node else Vector2.INF)
	return out


func test_the_ring_spawns_every_slot() -> void:
	assert_int(_ring.filled_count()).is_equal(RING_SIZE)
	assert_int(_scrap().size()).is_equal(RING_SIZE - int(RING_SIZE * 0.25))


func test_untouched_nodes_hold_still_across_physics_frames() -> void:
	var before: Array[Vector2] = []
	for node in _ring.nodes():
		before.append(node.global_position)
	for i in 30:
		await get_tree().physics_frame
	var nodes := _ring.nodes()
	for i in nodes.size():
		assert_vector(nodes[i].global_position).is_equal(before[i])


func test_the_ring_follows_its_body_when_the_day_turns() -> void:
	var moon_before := _moon.global_position
	var offsets := _offsets()
	Calendar.end_day()
	assert_vector(_moon.global_position).is_not_equal(moon_before)
	var after := _offsets()
	for i in offsets.size():
		assert_float(after[i].distance_to(offsets[i])).is_less(0.01)


func test_a_harvested_slot_is_full_again_when_the_next_day_starts() -> void:
	var offsets := _offsets()
	var broken := _scrap()[0]
	var broken_slot := _ring._slot_nodes.find(broken)
	broken.resource_depleted.emit()
	# Anything else handing a node back to the pool empties its slot too
	var cleared := _ring.nodes()[1]
	ResourceNodePool.return_instance(cleared)
	assert_int(_ring.filled_count()).is_equal(RING_SIZE - 2)

	Calendar.end_day()
	assert_int(_ring.filled_count()).is_equal(RING_SIZE)
	# Filled exactly as the slot was rolled
	assert_float(_offsets()[broken_slot].distance_to(offsets[broken_slot])).is_less(0.01)
	ResourceNodePool.return_instance(broken)


func test_a_load_does_not_refill_the_ring() -> void:
	ResourceNodePool.return_instance(_ring.nodes()[0])
	# A load (or a new game) puts the day back without starting one
	Calendar.restore(Calendar.day)
	Calendar.restore(Calendar.day + 3)
	assert_int(_ring.filled_count()).is_equal(RING_SIZE - 1)


func test_a_refill_draws_nothing_from_the_shared_rng_for_debris() -> void:
	# Only debris slots empty: scrap rolls its own shape and trophy as the pool hands it out
	for node in _ring.nodes():
		if node is DebrisNode:
			ResourceNodePool.return_instance(node)
	var state := RNG.rng.state
	_ring.refill()
	assert_int(RNG.rng.state).is_equal(state)
	assert_int(_ring.filled_count()).is_equal(RING_SIZE)


func test_a_slot_lets_go_of_its_node_once_emptied() -> void:
	var node := _ring.nodes()[0]
	ResourceNodePool.return_instance(node)
	# The pool may hand the node to someone else: its old slot no longer listens to it
	assert_int(node.returned_to_pool.get_connections().size()).is_equal(1)


func test_the_scope_reads_each_node_where_it_is() -> void:
	Calendar.end_day()
	var scrap := _scrap()[0]
	scrap.reveal(false)
	var found := ResourceMinimapTarget.new(scrap)
	assert_vector(found.get_minimap_position()).is_equal(scrap.global_position)
	for node in _ring.nodes():
		var echo := DebrisMinimapTarget.new(node)
		assert_vector(echo.get_minimap_position()).is_equal(node.global_position)
	# No prediction left in either: they only ever read the node
	for path in ["res://ui/minimap/ResourceMinimapTarget.gd", "res://ui/minimap/DebrisMinimapTarget.gd"]:
		var source := FileAccess.get_file_as_string(path)
		assert_str(source).not_contains("predict")
		assert_str(source).not_contains("_orbital_motion")


## A second ring on the moon that fills in batches of 5 over several frames.
func _slow_ring() -> OrbitalRingSpawner:
	var ring := auto_free(OrbitalRingSpawner.new()) as OrbitalRingSpawner
	ring.auto_spawn = false
	ring.max_resources = 20
	ring.spawn_batch_size = 5
	_moon.add_child(ring)
	ring.scene_root = _world
	return ring


func _await_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func test_a_refill_during_the_spawn_fills_each_slot_once() -> void:
	var ring := _slow_ring()
	ring.spawn_ring()  # not awaited: still filling when the day turns
	assert_int(ring.filled_count()).is_less(20)
	Calendar.end_day()
	await _await_frames(6)
	assert_int(ring.filled_count()).is_equal(20)
	var seen := {}
	for node in ring.nodes():
		seen[node] = true
		# The pool's listener and the slot's: none left over from a node filled twice
		assert_int(node.returned_to_pool.get_connections().size()).is_equal(2)
	assert_int(seen.size()).is_equal(20)
	# And a slot emptied afterwards is the one its node was in
	var node: OrbitalNode = ring._slot_nodes[7]
	ResourceNodePool.return_instance(node)
	assert_object(ring._slot_nodes[7]).is_null()
	assert_int(ring.filled_count()).is_equal(19)
	ring.clear_ring()


func test_a_clear_during_the_spawn_stops_it() -> void:
	var ring := _slow_ring()
	ring.spawn_ring()
	ring.clear_ring()
	await _await_frames(6)
	assert_int(ring.filled_count()).is_equal(0)
	assert_int(ring._slots.size()).is_equal(0)


func test_a_respawn_during_the_spawn_leaves_one_full_ring() -> void:
	var ring := _slow_ring()
	ring.spawn_ring()
	ring.spawn_ring()  # planets_restored mid-spawn: the first fill gives way
	await _await_frames(8)
	assert_int(ring.filled_count()).is_equal(20)
	assert_int(ring._slots.size()).is_equal(20)
	ring.clear_ring()


## Past the ring's first physics step, where each node seats its body.
func _seated() -> void:
	# physics_frame fires before the nodes' own step: the second one is past the first
	for i in 2:
		await get_tree().physics_frame


func test_a_far_node_is_hidden_with_its_body_out_of_the_space() -> void:
	await _seated()
	for node in _ring.nodes():
		var scrap := node
		assert_object(scrap.body).is_not_null()
		scrap._apply_tier(false)
		assert_bool(scrap.visible).is_false()
		assert_bool(scrap.body.can_process()).is_false()
		assert_bool(PhysicsServer2D.body_get_space(scrap.body.get_rid()).is_valid()).is_false()
		# The harvest cone can still find scrap the moment it is in reach, however it got there
		if scrap is ScrapNode:
			assert_bool(scrap.monitorable).is_true()
		scrap._apply_tier(true)
		assert_bool(scrap.visible).is_true()
		assert_bool(PhysicsServer2D.body_get_space(scrap.body.get_rid()).is_valid()).is_true()


## Orbital scrap seen from deep space is drawn but has no live body (it would meet nothing,
## and the ring moves it every step), and no echo on the scope; in orbit both come back.
func test_an_untouchable_node_is_drawn_with_no_body_and_no_echo() -> void:
	await _seated()
	var node := _ring.nodes()[0]
	node.untouchable = true
	await _seated()
	assert_bool(node.visible).is_true()
	assert_bool(node.body.can_process()).is_false()
	assert_bool(PhysicsServer2D.body_get_space(node.body.get_rid()).is_valid()).is_false()
	var echo := DebrisMinimapTarget.new(node)
	assert_bool(echo.is_minimap_visible()).is_false()
	node.untouchable = false
	await _seated()
	assert_bool(PhysicsServer2D.body_get_space(node.body.get_rid()).is_valid()).is_true()
	assert_bool(echo.is_minimap_visible()).is_equal(not (node is ScrapNode) or (node as ScrapNode).echoes_as_debris())


func test_a_knocked_node_drifts_and_its_velocity_is_what_it_reports() -> void:
	await _seated()
	var node := _ring.nodes()[0]
	var start := node.global_position
	node.body.linear_velocity = Vector2(120, 0)
	for i in 10:
		await get_tree().physics_frame
	assert_float(node.global_position.x - start.x).is_greater(10.0)
	assert_bool(node.body.knocked).is_true()
	# The harvest gem burst rides along with a drifting piece
	assert_vector(node.get_orbital_velocity()).is_equal(node.body.linear_velocity)
	assert_vector(node.body.global_position).is_equal(node.global_position)


func test_a_knocked_node_is_back_in_its_slot_and_still_when_the_day_turns() -> void:
	await _seated()
	var node := _ring.nodes()[0]
	var slot := _ring._slot_nodes.find(node)
	var offsets := _offsets()
	node.body.linear_velocity = Vector2(80, -60)
	node.body.angular_velocity = 6.0
	for i in 10:
		await get_tree().physics_frame
	assert_float(_offsets()[slot].distance_to(offsets[slot])).is_greater(5.0)
	Calendar.end_day()
	assert_float(_offsets()[slot].distance_to(offsets[slot])).is_less(0.01)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_vector(node.body.linear_velocity).is_equal(Vector2.ZERO)
	assert_float(node.body.angular_velocity).is_equal(node._rotation_speed)
	assert_bool(node.body.knocked).is_false()
	assert_float(_offsets()[slot].distance_to(offsets[slot])).is_less(0.01)
	assert_vector(node.body.global_position).is_equal(node.global_position)


func test_a_pooled_node_comes_back_still() -> void:
	await _seated()
	var node := _ring.nodes()[0]
	var variant: String = node.get_meta("pool_variant")
	node.body.linear_velocity = Vector2(200, 0)
	for i in 3:
		await get_tree().physics_frame
	ResourceNodePool.return_instance(node)
	assert_vector(node.body.linear_velocity).is_equal(Vector2.ZERO)
	assert_bool(node.body.knocked).is_false()
	var again := ResourceNodePool.get_instance(variant, _world)
	assert_object(again).is_same(node)
	again.global_position = Vector2(5000, 5000)
	for i in 3:
		await get_tree().physics_frame
	assert_vector(again.global_position).is_equal(Vector2(5000, 5000))
	assert_vector(again.body.global_position).is_equal(Vector2(5000, 5000))
	assert_vector(again.body.linear_velocity).is_equal(Vector2.ZERO)
	ResourceNodePool.return_instance(again)


func test_a_piece_mass_stays_in_its_range() -> void:
	await _seated()
	for node in _ring.nodes():
		assert_float(node.body.mass).is_between(OrbitalNode.MASS_FLOOR, DebrisNode.MASS_CAP + 0.001)


func test_a_node_fresh_from_the_pool_beside_the_ship_shows_on_its_first_frame() -> void:
	# A cell rebuilt on a new day hands out pooled nodes right next to the ship: they must
	# not wait for the slow far-tier look before they are drawn.
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	_world.add_child(ship)
	var scrap := _scrap()[0]
	ship.global_position = scrap.global_position + Vector2(200, 0)
	OrbitalNode._cached_ship = null
	scrap.on_spawn()
	scrap.visible = false
	# Half an interval away from its next scheduled look
	scrap._update_offset = posmod(30 - Engine.get_physics_frames(), OrbitalNode.DISTANT_UPDATE_INTERVAL)
	# physics_frame fires before the nodes' own step: the second one is past the first look
	for i in 2:
		await get_tree().physics_frame
	assert_bool(scrap.visible).is_true()
	ship.queue_free()
	OrbitalNode._cached_ship = null


## Each ring is out of reach in the other layer: orbital scrap from far below, deep-space
## scrap from in orbit, and both on the way between.
func test_each_layer_is_out_of_reach_from_the_other() -> void:
	var L := OrbitalRingSpawner.Layer
	var D := PlanetDescent.Layer
	assert_bool(OrbitalRingSpawner.out_of_reach(L.ORBIT, D.FAR)).is_true()
	assert_bool(OrbitalRingSpawner.out_of_reach(L.ORBIT, D.ORBIT)).is_false()
	assert_bool(OrbitalRingSpawner.out_of_reach(L.DEEP, D.FAR)).is_false()
	assert_bool(OrbitalRingSpawner.out_of_reach(L.DEEP, D.ORBIT)).is_true()
	assert_bool(OrbitalRingSpawner.out_of_reach(L.FIXED, D.ORBIT)).is_false()


## Nothing can be hit on the way between layers: the scrap rushing past is scenery.
func test_neither_layer_is_in_reach_between_layers() -> void:
	var L := OrbitalRingSpawner.Layer
	var D := PlanetDescent.Layer
	for at in [D.SINKING, D.RISING]:
		assert_bool(OrbitalRingSpawner.out_of_reach(L.ORBIT, at)).is_true()
		assert_bool(OrbitalRingSpawner.out_of_reach(L.DEEP, at)).is_true()


## Deep space zooms in as the ship sinks: whole size far below, grown with the body after.
func test_deep_space_zooms_with_the_body() -> void:
	var far := 0.05
	assert_float(OrbitalRingSpawner.deep_zoom(far, far)).is_equal_approx(1.0, 0.0001)
	assert_float(OrbitalRingSpawner.deep_zoom(1.0, far)).is_equal_approx(20.0, 0.0001)


## Knocked orbital scrap falls round its body: its velocity bends toward the well instead of
## running on straight, and it keeps its speed (no damping to bleed the orbit away).
func test_a_knocked_piece_with_a_well_falls_round_it() -> void:
	await _seated()
	var node := _ring.nodes()[0]
	var centre := node.global_position + Vector2(0, 400)
	node.body.well = func(pos: Vector2) -> Vector2: return (centre - pos).normalized() * 100.0
	node.body.linear_velocity = Vector2(200, 0)
	for i in 10:
		await get_tree().physics_frame
	assert_bool(node.body.knocked).is_true()
	assert_float(node.body.linear_damp).is_equal(0.0)
	assert_float(node.body.linear_velocity.y).is_greater(5.0)


## Knocked loose in orbit, a piece rising out with the ship is put back in its slot.
func test_an_untouchable_piece_is_no_longer_knocked() -> void:
	await _seated()
	var node := _ring.nodes()[0]
	node.body.linear_velocity = Vector2(120, 0)
	for i in 3:
		await get_tree().physics_frame
	assert_bool(node.body.knocked).is_true()
	node.untouchable = true
	assert_bool(node.body.knocked).is_false()
