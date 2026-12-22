extends GdUnitTestSuite


func _debris() -> DebrisNode:
	var debris := ResourceNodePool.get_instance("Debris1", self) as DebrisNode
	return debris


func test_debris_takes_a_cut_without_a_sweep() -> void:
	var debris := _debris()
	await get_tree().process_frame
	assert_bool(debris.revealed).is_true()
	assert_bool(debris.is_in_group("resource_nodes")).is_true()
	assert_bool(debris.is_in_group("debris_nodes")).is_true()
	assert_bool(debris.is_trophy).is_false()
	assert_object(debris.get_node_or_null("CollisionShape2D")).is_not_null()
	ResourceNodePool.return_instance(debris)


func test_debris_keeps_its_plain_echo_and_finds_no_scrap() -> void:
	var debris := _debris()
	await get_tree().process_frame
	assert_bool(DebrisMinimapTarget.new(debris).is_minimap_visible()).is_true()
	var swept := [0]
	var count := func() -> void: swept[0] += 1
	EventBus.scrap_swept.connect(count)
	debris.on_swept()
	EventBus.scrap_swept.disconnect(count)
	assert_int(swept[0]).is_equal(0)
	ResourceNodePool.return_instance(debris)


func test_a_crew_beam_never_picks_debris() -> void:
	var debris := _debris()
	await get_tree().process_frame
	assert_bool(CrewShip.workable(debris)).is_false()
	ResourceNodePool.return_instance(debris)


func test_junk_is_only_shards_and_worth_less_than_any_scrap_break() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 200:
		var grade: HarvestTiming.Grade = [HarvestTiming.Grade.PERFECT, HarvestTiming.Grade.GOOD][i % 2]
		var block := 0
		for hit in ScrapNode.NORMAL_HITS:
			var drops := GemData.junk_drops(grade, hit == ScrapNode.NORMAL_HITS - 1, rng)
			for id in drops:
				assert_str(id).is_equal(GemData.item_id(GemData.Tier.SHARD))
			block += GemData.ids_value(drops)
		var shard := GemData.ids_value([GemData.item_id(GemData.Tier.SHARD)])
		var extra := ScrapNode.NORMAL_HITS if grade == HarvestTiming.Grade.PERFECT else 0
		var poorest_scrap := (GemData.CHIP_MIN * (ScrapNode.NORMAL_HITS - 1) + GemData.BREAK_MIN + extra) * shard
		assert_int(block).is_less(poorest_scrap)
		assert_int(block).is_greater(0)


func test_ship_hull_pays_more_than_scrap_and_less_than_a_trophy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for grade: HarvestTiming.Grade in [HarvestTiming.Grade.GOOD, HarvestTiming.Grade.PERFECT]:
		var hull := 0
		var scrap := 0
		var trophy := 0.0
		var best_junk := 0
		var poorest_hull := 1000000
		for i in 400:
			var junk_block := 0
			var hull_block := 0
			for hit in ScrapNode.NORMAL_HITS:
				var final := hit == ScrapNode.NORMAL_HITS - 1
				junk_block += GemData.ids_value(GemData.junk_drops(grade, final, rng))
				hull_block += GemData.ids_value(GemData.hull_drops(grade, final, rng))
				scrap += GemData.ids_value(GemData.drops_for_hit(grade, final, false, rng))
			for hit in ScrapNode.TROPHY_HITS:
				trophy += ScrapNode.TROPHY_VALUE_SHARE * GemData.ids_value(
					GemData.drops_for_hit(grade, hit == ScrapNode.TROPHY_HITS - 1, true, rng))
			hull += hull_block
			best_junk = maxi(best_junk, junk_block)
			poorest_hull = mini(poorest_hull, hull_block)
		assert_int(poorest_hull).is_greater(best_junk)
		assert_int(hull).is_greater(scrap)
		assert_float(trophy).is_greater(float(hull))


func test_only_the_wreck_pieces_count_as_ship_hull() -> void:
	for variant: String in ResourceNodePool.RESOURCE_SCENES:
		var node := auto_free(ResourceNodePool.RESOURCE_SCENES[variant].instantiate()) as DebrisNode
		if node:
			assert_bool(node.ship_hull).is_equal(variant in OrbitalRingSpawner.HULL_VARIANTS)
