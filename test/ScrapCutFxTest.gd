extends GdUnitTestSuite

## Scrap coming apart under the torch (ScrapCutFx): a cut takes a part off, and the last one
## stacks every part up as the block.

const PERFECT := HarvestTiming.Grade.PERFECT
const GOOD := HarvestTiming.Grade.GOOD
const LATE := HarvestTiming.Grade.LATE
const SCENES := ["Scrap1", "Debris1", "Debris2", "Debris3", "Debris4", "Debris5", "Container"]

var _world: Node2D
var _ship: Node2D
var _rng_state := 0


func before_test() -> void:
	_rng_state = RNG.rng.state
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_ship = Node2D.new()
	_world.add_child(_ship)
	_ship.global_position = Vector2(-50, 0)


func after_test() -> void:
	Freight.clear_all(get_tree())
	RNG.rng.state = _rng_state


func _piece(scene := "Scrap1") -> ScrapNode:
	var node := load("res://entities/resources/%s.tscn" % scene).instantiate() as ScrapNode
	_world.add_child(node)
	node.amount = 1
	node.hits_left = node.max_hits()
	node.reveal(false)
	return node


func _area(fx: ScrapCutFx) -> float:
	var sum := 0.0
	for layer in fx._body:
		if layer.base:
			sum += absf(ScrapCutFx._area(layer.poly))
	return sum


func test_every_cut_takes_a_part_off_every_shape() -> void:
	for scene in SCENES:
		for shape in 6 if scene == "Scrap1" else 1:
			var node := _piece(scene)
			var hits := node.max_hits()
			assert_bool(node._engage_cut_fx()).is_true()
			var fx := node.cut_fx
			var whole := _area(fx)
			for i in hits:
				var before := _area(fx)
				node.hits_left -= 1
				node.land_cut(GOOD)
				assert_float(_area(fx)).override_failure_message("%s cut %d" % [scene, i]).is_less(before)
			assert_int(fx.lengths.size()).is_equal(hits + 1)
			assert_float(whole).is_greater(0.0)
			# Every log has something to become it
			var ids := {}
			for part in fx._parts:
				ids[part.id] = true
			assert_int(ids.size()).override_failure_message("%s left a log with no piece" % scene).is_equal(hits + 1)
			node.free()


func test_the_torch_is_through_as_the_zone_opens() -> void:
	var node := _piece()
	var timing := HarvestTiming.new(null)
	timing.progress = timing.zone_start * 0.5
	node.sync_harvest_visual(timing, _ship)
	assert_float(node.cut_fx._through()).is_equal_approx(0.5, 0.01)
	timing.progress = timing.zone_start
	node.sync_harvest_visual(timing, _ship)
	assert_float(node.cut_fx._through()).is_equal_approx(1.0, 0.01)


func test_the_pieces_build_the_block_and_then_it_shows_itself() -> void:
	var node := _piece()
	for grade in [GOOD, LATE, PERFECT]:
		node.hits_left -= 1
		node.land_cut(grade)
	var fx := node.cut_fx
	var block := node.fell(_world)
	assert_object(node.cut_fx).is_null()
	assert_bool(block._visual.visible).is_false()
	assert_int(block.logs.size()).is_equal(4)
	for i in 60:
		fx._process(0.02)
	assert_int(fx._landed).is_equal(4)
	assert_bool(block._visual.visible).is_true()
	assert_float(ScrapCutFx.BUILD_TIME).is_greater(fx._land_time(3) + ScrapCutFx.STRAP_WAIT + ScrapCutFx.STRAP_GAP * 2.0)
	# And looks the same after a save
	var again: ScrapBlock = auto_free(ScrapBlock.blank_from_row(block.to_row()))
	assert_array(again.logs).is_equal(block.logs)


func test_an_older_blocks_row_still_makes_a_whole_stack() -> void:
	var row := {"scrap_value": 10, "scrap_trophy": true, "scrap_shape": 2, "scrap_cuts": [GOOD, LATE]}
	var block: ScrapBlock = auto_free(ScrapBlock.blank_from_row(row))
	var parts := ScrapArt.log_parts(block._log_count(), block.logs, block.cuts)
	assert_int(parts.size()).is_equal(ScrapBlock.TROPHY_CUTS + 1)


func test_a_piece_back_from_the_pool_draws_itself_again() -> void:
	var node := _piece()
	node.land_cut(GOOD)
	assert_array(Readout.drawn_polygons(node)).is_empty()
	node.on_despawn()
	assert_object(node.cut_fx).is_null()
	assert_array(Readout.drawn_polygons(node)).is_not_empty()


func test_cutting_never_draws_from_the_game_rng() -> void:
	var node := _piece()
	var before := RNG.rng.state
	for i in 3:
		node.hits_left -= 1
		node.land_cut(LATE)
	var fx := node.cut_fx
	node.fell(_world)
	for i in 60:
		fx._process(0.02)
	assert_int(RNG.rng.state).is_equal(before)


func test_the_dust_stays_behind_when_the_block_moves_off() -> void:
	var node := _piece()
	for i in 3:
		node.hits_left -= 1
		node.land_cut(PERFECT)
	var fx := node.cut_fx
	var dust := fx._dust
	var block := node.fell(_world)
	assert_object(dust.get_parent()).is_same(_world)
	assert_array(dust._chips).is_not_empty()
	var before := dust.to_global(dust._chips[0].p)
	block.global_position += Vector2(500, 0)
	block.global_rotation += 1.0
	assert_vector(dust.to_global(dust._chips[0].p)).is_equal_approx(before, Vector2.ONE * 0.01)
	# Built on the move: nothing but the block's own art is left on it, and the dust fades out
	for i in 60:
		fx._process(0.02)
	assert_bool(fx.is_queued_for_deletion()).is_true()
	for i in 200:
		dust.torch._process(0.02)
		dust._process(0.02)
	assert_bool(dust.is_queued_for_deletion()).is_true()


func test_dust_outlives_a_block_lost_while_it_is_built() -> void:
	var node := _piece()
	for i in 3:
		node.hits_left -= 1
		node.land_cut(PERFECT)
	var dust := node.cut_fx._dust
	node.fell(_world).free()
	for i in 300:
		dust.torch._process(0.02)
		dust._process(0.02)
	assert_bool(dust.is_queued_for_deletion()).is_true()
