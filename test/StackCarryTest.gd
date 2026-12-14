extends GdUnitTestSuite

## Stack carry (#359): with a plain block on the nose, more plain blocks couple onto the
## front of the load (Ship.stack_on, hitched in CarryingState), with no cap; past
## Ship.STACK_EASY each block overloads the ship worse (Ship.overload).
## The stack is one body with the ship; letting go frees it all, a knock breaks the front
## off, and saves, the Void and a tow home keep every block.

const SAVE_FILE := "user://stack_carry_test_save.cfg"

var _world: Node2D
var _ship: Ship


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(_ship)
	_ship.get_node("HarvestCone").free()
	# The game's ship weighs 3 (Main.tscn); the bare scene's is a placeholder
	_ship.mass = 3.0
	_ship.base_mass = 3.0
	_ship.update_mass()
	await get_tree().process_frame


func after_test() -> void:
	Input.action_release("action")
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	if is_instance_valid(_ship):
		_ship.free()


func _block(value := 10) -> ScrapBlock:
	var b := ScrapBlock.make(value, false)
	_world.add_child(b)
	return b


## The ship carrying a block, and `more` blocks stacked on in front of it.
func _laden(more: int) -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = [_block(10)]
	assert_bool(_ship.carry(out[0], true)).is_true()
	for i in more:
		var b := _block(20 + i)
		assert_bool(_ship.stack_on(b, true)).is_true()
		out.append(b)
	return out


## A loose block lying just off the front of the load, its Lug `gap` px from it.
func _block_off_front(gap := 10.0) -> ScrapBlock:
	var b := _block(30)
	var front := _ship.to_global(_ship.stack_front())
	var ahead := Vector2.RIGHT.rotated(_ship.global_rotation)
	b.global_rotation = _ship.global_rotation
	b.global_position = front + ahead * (gap - ScrapBlock.LUG.x)
	return b


func _carrying() -> CarryingState:
	return _ship.state_machine.current_state as CarryingState


func test_a_block_off_the_front_offers_a_hitch_and_a_hold_couples_it_on() -> void:
	_laden(0)
	var b := _block_off_front()
	assert_object(_carrying().hitch_in_reach()).is_same(b)
	# The pilot holds the key (armed, as after letting it up): each step the magnet draws it on
	Input.action_press("action")
	_carrying()._action_armed = true
	for i in 120:
		if _ship.stack.has(b):
			break
		_carrying()._update_action()
		await get_tree().physics_frame
	Input.action_release("action")
	assert_array(_ship.stack).contains_exactly([b])
	assert_int(_ship.load_count()).is_equal(2)
	assert_bool(_ship.is_carrying()).override_failure_message("the hold that hitched never lets go").is_true()
	# It rides in front of the nose's block, along the nose
	var nose_block := _ship.freight
	assert_float(_ship.to_local(b.global_position).x).is_greater(_ship.to_local(nose_block.global_position).x + 20.0)
	assert_float(absf(_ship.to_local(b.global_position).y)).is_less(2.0)


func test_out_of_reach_there_is_no_hitch() -> void:
	_laden(0)
	_block_off_front(Freight.MAGNET_RANGE + 20.0)
	assert_object(_carrying().hitch_in_reach()).is_null()


func test_there_is_no_cap_but_past_five_it_overloads_worse_each_block() -> void:
	_laden(Ship.STACK_EASY - 1)
	assert_float(_ship.overload()).override_failure_message("five is plain laden handling").is_equal(1.0)
	assert_float(_ship.cruise_cap()).is_equal(_ship.cruise_speed)
	var turn_at_easy := _ship.turn_ratio()
	assert_bool(_ship.can_stack()).is_true()
	_block_off_front()
	assert_object(_carrying().hitch_in_reach()).override_failure_message("a sixth still hitches").is_not_null()
	var last := 1.0
	var last_drop := 0.0
	for n in range(Ship.STACK_EASY + 1, Ship.STACK_EASY + 6):
		assert_bool(_ship.stack_on(_block(), true)).is_true()
		assert_int(_ship.load_count()).is_equal(n)
		var o := _ship.overload()
		assert_float(o).is_less(last).is_greater(0.0)
		# Each block over adds more drag (1 / overload) than the one before it
		var drop := 1.0 / o - 1.0 / last
		assert_float(drop).is_greater(last_drop)
		last_drop = drop
		last = o
	assert_float(Ship.overload_for(Ship.STACK_EASY + 1)).is_less(0.5)
	assert_float(_ship.turn_ratio()).is_less(turn_at_easy * last + 0.0001)
	assert_float(_ship.cruise_cap()).is_less(_ship.cruise_speed * 0.4)


func test_every_block_adds_mass_and_slows_the_turn() -> void:
	_laden(0)
	var one := _ship.turn_ratio()
	var one_mass := _ship.mass
	_ship.stack_on(_block(), true)
	_ship.stack_on(_block(), true)
	var three := _ship.turn_ratio()
	assert_float(_ship.mass).is_equal_approx(one_mass + 2.0 * ScrapBlock.MASS, 0.001)
	_ship.stack_on(_block(), true)
	_ship.stack_on(_block(), true)
	var five := _ship.turn_ratio()
	prints("turn ratio 1/3/5 blocks:", one, three, five)
	assert_float(three).is_less(one * 0.6)
	assert_float(one).is_greater(three)
	assert_float(three).is_greater(five)
	assert_float(_ship.center_of_mass.x).override_failure_message("the load's weight is out front").is_greater(0.0)


func test_only_plain_blocks_stack() -> void:
	var stone := ScrapBlock.make_artifact()
	_world.add_child(stone)
	assert_bool(stone.stacks()).is_false()
	var plain := Freight.spawn(_world, Vector2(500, 0))
	assert_bool(plain.stacks()).is_false()
	var trophy := ScrapBlock.make(50, true)
	_world.add_child(trophy)
	assert_bool(trophy.stacks()).is_true()
	# An artifact on the nose takes nothing in front of it
	assert_bool(_ship.carry(stone, true)).is_true()
	assert_bool(_ship.can_stack()).is_false()
	assert_bool(_ship.stack_on(_block(), true)).is_false()


func test_letting_go_frees_every_block_moving_with_the_ship() -> void:
	var blocks := _laden(2)
	_ship.linear_velocity = Vector2(60, 0)
	var out := _ship.let_go_all()
	assert_int(out.size()).is_equal(3)
	assert_object(out[0]).override_failure_message("front first").is_same(blocks[2])
	assert_object(out[2]).override_failure_message("the nose's block last").is_same(blocks[0])
	assert_bool(_ship.is_carrying()).is_false()
	assert_array(_ship.stack).is_empty()
	for b in blocks:
		assert_bool(b.is_loose()).is_true()
		assert_float(b.linear_velocity.x).is_between(50.0, 80.0)
	assert_float(_ship.mass).is_equal_approx(_ship.base_mass, 0.001)


func test_a_knock_breaks_off_only_the_front_block() -> void:
	var blocks := _laden(2)
	var f := _ship.shed_front()
	assert_object(f).is_same(blocks[2])
	assert_bool(f.is_loose()).is_true()
	assert_array(_ship.stack).contains_exactly([blocks[1]])
	assert_bool(_ship.is_carrying()).is_true()
	# A lone block on the nose stays on
	_ship.shed_front()
	assert_object(_ship.shed_front()).is_null()
	assert_bool(_ship.is_carrying()).is_true()


func test_a_saved_stack_comes_back_in_order() -> void:
	var blocks := _laden(2)
	var nose_value := blocks[0].value
	var rows := Freight.snapshot_all(get_tree())
	assert_int(rows.size()).is_equal(3)
	Freight.clear_all(get_tree())
	await get_tree().process_frame
	var clamped := Freight.restore_all(_world, rows) as ScrapBlock
	assert_object(clamped).is_not_null()
	assert_int(clamped.value).is_equal(nose_value)
	assert_bool(_ship.carry(clamped, true)).is_true()
	assert_int(_ship.load_count()).is_equal(3)
	assert_int((_ship.stack[0] as ScrapBlock).value).is_equal(20)
	assert_int((_ship.stack[1] as ScrapBlock).value).is_equal(21)


func test_the_void_gives_back_every_block() -> void:
	var blocks := _laden(2)
	_ship.surrender_to_void()
	for b in blocks:
		assert_bool(b.is_loose()).is_true()
		assert_bool(b.is_in_group("freight")).is_true()
	assert_float(blocks[0].global_position.distance_to(blocks[2].global_position)).is_less(100.0)


func test_a_discard_leaves_no_stack_behind() -> void:
	_laden(2)
	_ship.discard_freight()
	assert_array(_ship.stack).is_empty()
	assert_bool(_ship.is_carrying()).is_false()
	assert_float(_ship.mass).is_equal_approx(_ship.base_mass, 0.001)


func test_a_hand_over_lets_the_stack_go_loose() -> void:
	var blocks := _laden(2)
	var holder := auto_free(Node2D.new()) as Node2D
	_world.add_child(holder)
	var f := _ship.hand_over(holder)
	assert_object(f).is_same(blocks[0])
	assert_array(_ship.stack).is_empty()
	assert_bool(blocks[1].is_loose()).is_true()
	assert_bool(blocks[2].is_loose()).is_true()


func test_a_packed_stack_no_one_clamps_goes_loose() -> void:
	var f := _block()
	var blocks: Array[ScrapBlock] = [_block(20), _block(21)]
	for b in blocks:
		b.process_mode = Node.PROCESS_MODE_DISABLED  # waiting on the load, as a save keeps it
	f.set_meta(Freight.STACK_META, blocks)
	Freight.unpack_stack(f)
	assert_bool(f.has_meta(Freight.STACK_META)).is_false()
	for b in blocks:
		assert_int(b.process_mode).is_equal(Node.PROCESS_MODE_INHERIT)


## The Log's SHIP tab guesses at the whole haul, not the nose's block alone, and the guess holds
## still while the haul does.
func test_the_ship_tab_estimates_the_whole_haul() -> void:
	_laden(5)  # 10, then 20 to 24
	var tab := auto_free(ShipTab.new()) as ShipTab
	tab.ship = _ship
	var values := tab._load_values()
	assert_array(values).is_equal([10, 20, 21, 22, 23, 24])
	assert_int(ShipTab.estimate(values)).is_between(114, 126)
	assert_int(ShipTab.estimate(values)).is_equal(ShipTab.estimate(values))
	assert_array(tab.readings()).contains([["EST. WORTH", "~%d CR" % ShipTab.estimate(values)]])


func test_an_estimate_is_never_out_by_more_than_the_drift() -> void:
	var seen := {}
	for i in 50:
		var guess := ShipTab.estimate([10000, i])
		assert_float(absf(guess - 10000.0 - i)).is_less_equal((10000 + i) * ShipTab.WORTH_DRIFT + 1.0)
		seen[guess] = true
	assert_int(seen.size()).is_greater(10)


func test_loads_past_the_third_are_counted_on_its_crate() -> void:
	assert_int(ShipFigure.extra(0)).is_equal(0)
	assert_int(ShipFigure.extra(3)).is_equal(0)
	assert_int(ShipFigure.extra(6)).is_equal(3)
