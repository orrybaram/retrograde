extends GdUnitTestSuite

## Debris in an orbital ring is cuttable junk (DebrisNode extends ScrapNode): it needs no
## Sweep, never hides or turns trophy, keeps its plain debris echo, its cuts only crack off
## shards (GemData.junk_drops) so a block of it is worth far less than scrap, and a Sweep
## over it counts as finding nothing.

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
		# Under the poorest block of scrap there is: all shards, the fewest a chip and a break give
		var shard := GemData.ids_value([GemData.item_id(GemData.Tier.SHARD)])
		var poorest_scrap := (GemData.CHIP_MIN * (ScrapNode.NORMAL_HITS - 1) + GemData.BREAK_MIN) * shard
		assert_int(block).is_less(poorest_scrap)
		assert_int(block).is_greater(0)
