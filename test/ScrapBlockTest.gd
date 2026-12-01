extends GdUnitTestSuite

## Scrap felled into a ScrapBlock: the timed cuts add value to the scrap instead of gems to
## the hold, and the last cut leaves one block of Freight in its place, worth what the cuts
## earned, for the ship to clamp and tow home.

const PERFECT := HarvestTiming.Grade.PERFECT
const GOOD := HarvestTiming.Grade.GOOD
const LATE := HarvestTiming.Grade.LATE

var _world: Node2D
var _ship: Ship
var _rng_state := 0


func before_test() -> void:
	_rng_state = RNG.rng.state
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(_ship)
	# These tests cut by hand; the cone would disown the scrap
	_ship.get_node("HarvestCone").free()
	_ship.global_position = Vector2(-400, 0)
	InventoryManager.clear_inventory()


func after_test() -> void:
	Freight.clear_all(get_tree())
	InventoryManager.clear_inventory()
	Gem.clear_all()
	RNG.rng.state = _rng_state
	Engine.time_scale = 1.0
	HarvestJuice._hitstop_restore = -1.0


func _scrap(trophy := false) -> ScrapNode:
	var node := load("res://entities/resources/Scrap1.tscn").instantiate() as ScrapNode
	_world.add_child(node)
	await get_tree().process_frame
	node.is_trophy = trophy
	node.hits_left = node.max_hits()
	node.block_value = 0
	node.amount = 1
	node.reveal(false)
	node._ship_in_range = _ship
	return node


## Land every cut on `node` at `grade`, as ScrapHarvestingState grades a release.
func _cut_all(node: ScrapNode, grade: HarvestTiming.Grade) -> void:
	var cuts := node._state_machine.states.get("ScrapHarvestingState") as ScrapHarvestingState
	while node.hits_left > 0:
		cuts._hit(grade)


func _blocks() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		if node is ScrapBlock and not node.is_queued_for_deletion():
			out.append(node)
	return out


func test_the_last_cut_fells_a_block_and_the_hold_gets_nothing() -> void:
	var node := await _scrap()
	node.global_position = Vector2(120, 40)
	var cuts := node._state_machine.states.get("ScrapHarvestingState") as ScrapHarvestingState
	cuts._hit(GOOD)
	assert_array(_blocks()).override_failure_message("only the last cut fells it").is_empty()
	assert_int(node.block_value).is_greater(0)
	_cut_all(node, GOOD)

	var blocks := _blocks()
	assert_int(blocks.size()).is_equal(1)
	var block := blocks[0]
	assert_int(block.value).is_equal(node.block_value)
	assert_object(block.get_parent()).override_failure_message("in the ship's world, like any Freight").is_same(_world)
	assert_vector(block.global_position).is_equal_approx(Vector2(120, 40), Vector2.ONE * 0.01)
	assert_vector(block.linear_velocity).is_equal_approx(node.get_orbital_velocity(), Vector2.ONE * 0.01)
	assert_dict(InventoryManager.get_inventory_dict()).is_empty()
	assert_array(Gem.active).override_failure_message("no gems knocked loose to pick up").is_empty()


func test_all_perfect_cuts_make_a_richer_block_than_edge_cuts() -> void:
	RNG.rng.seed = 255
	var totals := {}
	for grade in [PERFECT, GOOD, LATE]:
		totals[grade] = 0
		for i in 8:
			var node := await _scrap()
			_cut_all(node, grade)
			totals[grade] += node.block_value
	assert_int(totals[PERFECT]).is_greater(totals[GOOD])
	assert_int(totals[GOOD]).is_greater(totals[LATE])
	var blocks := _blocks()
	assert_int(blocks.size()).is_equal(24)


func test_a_trophy_fells_a_bigger_heavier_block() -> void:
	var plain := ScrapBlock.make(10, false, 0)
	var trophy := ScrapBlock.make(10, true, 0)
	assert_float(Freight.bounds(trophy.outline).get_area()).is_greater(Freight.bounds(plain.outline).get_area())
	assert_float(trophy.mass).is_greater(plain.mass)
	plain.free()
	trophy.free()


func test_a_block_clamps_like_any_freight() -> void:
	var block := ScrapBlock.spawn_block(_world, 40, false, 1, Vector2(300, 0))
	assert_bool(block.is_loose()).is_true()
	assert_bool(_ship.carry(block, true)).is_true()
	assert_bool(block.is_clamped()).is_true()
	assert_object(_ship.let_go()).is_same(block)
	assert_bool(block.is_loose()).is_true()


func test_a_loose_block_round_trips_through_a_save() -> void:
	var block := ScrapBlock.spawn_block(_world, 137, true, 2, Vector2(50, -60), 0.5, Vector2(3, 4))
	var outline := block.outline
	var rows := Freight.snapshot_all(get_tree())
	Freight.clear_all(get_tree())
	await get_tree().process_frame
	Freight.restore_all(_world, rows)
	var back := _blocks()
	assert_int(back.size()).is_equal(1)
	assert_int(back[0].value).is_equal(137)
	assert_bool(back[0].trophy).is_true()
	assert_int(back[0].shape).is_equal(2)
	assert_str(back[0].label).is_equal(ScrapBlock.TROPHY_LABEL)
	assert_vector(back[0].global_position).is_equal_approx(Vector2(50, -60), Vector2.ONE * 0.01)
	assert_array(back[0].outline).is_equal(outline)
