extends GdUnitTestSuite

## Cargo nothing needs, left loose in space, is gone when a new day starts. What the story
## needs (Sections, Components, artifacts, Gate chunks, the seed drawer, anything lodged or
## buried) and whatever is on a nose stays.

var _world: Node2D

func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)

func after_test() -> void:
	Freight.clear_all(get_tree())

func _new_day() -> void:
	EventBus.day_started.emit(Calendar.day)
	await get_tree().process_frame

func _block(b: ScrapBlock, pos := Vector2(800, 0)) -> ScrapBlock:
	_world.add_child(b)
	b.global_position = pos
	return b

func test_a_loose_scrap_block_is_gone_next_day() -> void:
	var block := _block(ScrapBlock.make(40, false))
	await _new_day()
	assert_bool(is_instance_valid(block)).is_false()

func test_a_loose_plain_piece_and_a_crate_are_gone_next_day() -> void:
	var piece := Freight.spawn(_world, Vector2(500, 0))
	var crate := _block(ScrapBlock.make_crate(Vector2(40, 30), false, 20))
	await _new_day()
	assert_bool(is_instance_valid(piece)).is_false()
	assert_bool(is_instance_valid(crate)).is_false()

func test_story_pieces_stay() -> void:
	var kept: Array[Freight] = [
		Freight.spawn_section(_world, Sections.FUEL_TANK, Vector2(500, 0)),
		_block(ScrapBlock.make_artifact()),
		_block(ScrapBlock.make_tallow_stone(), Vector2(900, 0)),
		_block(ScrapBlock.make_chunk(0), Vector2(1000, 0)),
		_block(ScrapBlock.make_seeds(), Vector2(1100, 0)),
	]
	await _new_day()
	for f in kept:
		assert_bool(is_instance_valid(f) and not f.is_queued_for_deletion()) \
			.override_failure_message("%s should stay" % f.label).is_true()

func test_a_lodged_piece_stays() -> void:
	var host := Node2D.new()
	_world.add_child(host)
	var piece := Freight.spawn(_world, Vector2(500, 0))
	piece.lodge_in(host, Vector2(500, 0))
	await _new_day()
	assert_bool(is_instance_valid(piece) and not piece.is_queued_for_deletion()).is_true()

func test_a_load_on_the_nose_stays() -> void:
	var ship := load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(ship)
	var block := _block(ScrapBlock.make(40, false))
	block.reparent(ship)
	assert_bool(block.is_clamped()).is_true()
	assert_bool(block.is_lost_cargo()).is_false()
	ship.queue_free()

func test_only_loose_unneeded_cargo_counts_as_lost() -> void:
	var block := _block(ScrapBlock.make(40, false))
	assert_bool(block.is_lost_cargo()).is_true()
	block.remove_from_group("freight")  # taken by the bay's intake
	assert_bool(block.is_lost_cargo()).is_false()
