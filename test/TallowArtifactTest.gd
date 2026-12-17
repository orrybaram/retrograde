extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The TALLOW's artifact can out of the derelict and home (#295): towed out through the
## breach it comes into the world clamped on the ship's nose as Freight (ScrapBlock.tallow),
## still in the artifact group, laden like any large load; the interior never puts it back
## (Progress.ARTIFACT_OUT); it saves and loads like any Freight, clamped or let go; any other
## way out leaves it in its hold. A plain crate or can towed out comes out as junk scrap
## (ScrapBlock.make_crate) that the hold never puts back (Progress.CRATES_OUT); an unopened
## credit crate goes back in its hold. Delivered (ScrapIntakeTest), the crew react to a second
## artifact (CrewLines.SECOND_ARTIFACT).

var _gs: GameState
var _world: Node2D
var _veld: Planet
var _derelict: BigDerelict
var _ship: Ship
var _host: InteriorHost
var _heard: Array = []

func before_test() -> void:
	RobotRadio.reset()
	_gs = auto_free(GameState.new())
	add_child(_gs)
	_world = auto_free(Node2D.new())
	add_child(_world)
	_veld = load("res://entities/Planet/Planet.tscn").instantiate() as Planet
	_veld.name = "Veld"
	_veld.radius = 2400.0
	_veld.enable_orbiting = false
	_world.add_child(_veld)
	_derelict = load("res://entities/structures/BigDerelict.tscn").instantiate() as BigDerelict
	_veld.add_child(_derelict)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_ship.name = "Ship"
	_world.add_child(_ship)
	_host = InteriorHost.new()
	_host.name = "InteriorHost"
	_world.add_child(_host)
	_heard.clear()
	RobotRadio.crew_line_started.connect(_on_line)
	await await_idle_frame()

func after_test() -> void:
	RobotRadio.crew_line_started.disconnect(_on_line)
	RobotRadio.reset()
	_host.leave()
	Freight.clear_all(get_tree())
	NavSystem.track_home()

func _on_line(line: RadioLine, _vars: Dictionary) -> void:
	_heard.append([line.callsign, line.display_text()])

## Aboard, the hold's artifact can clamped on the nose by its Lug `side`.
func _board_with_artifact(side := 2) -> HoldCrate:
	assert_bool(_host.board(_derelict)).is_true()
	var can := ArtifactJam.find_aboard(get_tree()) as HoldCrate
	assert_object(can).is_not_null()
	can.take_lug(side)
	assert_bool(_ship.carry(can, true)).is_true()
	assert_object(_ship.freight).is_same(can)
	return can

func _world_can() -> ScrapBlock:
	for node in get_tree().get_nodes_in_group(&"freight"):
		if node is ScrapBlock and (node as ScrapBlock).tallow:
			return node
	return null


func test_towed_out_through_the_breach_it_is_world_freight_on_the_nose() -> void:
	var held := _board_with_artifact(2)
	_host.leave(true)
	assert_bool(_host.is_inside()).is_false()
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("CarryingState")
	var can := _ship.freight as ScrapBlock
	assert_object(can).override_failure_message("a world block on the nose").is_not_null()
	assert_bool(can.tallow).is_true()
	assert_bool(can.artifact).is_true()
	assert_int(can.chunk).override_failure_message("chunk STONE_1 of the Veld Gate").is_equal(GateChunks.STONE_1)
	assert_bool(can.is_in_group(&"freight")).is_true()
	assert_bool(can.is_in_group(ArtifactJam.GROUP)).is_true()
	assert_bool(ArtifactJam.carried_by(_ship)).is_true()
	assert_vector(can.lug_facing).override_failure_message("by the same Lug").is_equal(HoldCrate.LUG_SIDES[2])
	assert_str(can.label).is_equal("ARTIFACT")
	# The hold's can is gone with the hold; only the world's is in the group
	assert_bool(held.is_queued_for_deletion()).is_true()
	assert_bool(held.is_in_group(ArtifactJam.GROUP)).is_false()
	assert_bool(_gs.progress.holds(Progress.ARTIFACT_OUT, _derelict.key)).is_true()
	# Parked nose straight out, so the load clears the hull
	assert_float(Vector2.RIGHT.rotated(_ship.global_rotation).dot(_derelict.breach_outward())).is_greater(0.99)
	var box := Freight.bounds(can.outline)
	for corner in [box.position, box.end, Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.position.y)]:
		var p := _derelict.to_local(can.to_global(corner))
		assert_bool(Geometry2D.is_point_in_polygon(p, PackedVector2Array(BigDerelict.HULL))).override_failure_message("in the hull").is_false()


func test_without_the_breach_or_the_artifact_containers_go_back_in_the_hold() -> void:
	# A load or a warp taken aboard: the artifact stays in the Tallow
	_board_with_artifact()
	_host.leave()
	assert_bool(_ship.is_carrying()).is_false()
	assert_object(_world_can()).is_null()
	assert_bool(_gs.progress.holds(Progress.ARTIFACT_OUT, _derelict.key)).is_false()
	# An unopened credit crate would go back in its hold too; paid out, it comes out
	var credit := auto_free(HoldCrate.make(HoldCrate.Kind.CREDIT, 45.0)) as HoldCrate
	assert_bool(credit.leaves_as_scrap()).is_false()
	credit.opened = true
	assert_bool(credit.leaves_as_scrap()).is_true()
	credit.fixed = true
	assert_bool(credit.leaves_as_scrap()).override_failure_message("decoration never").is_false()


## The first movable container of `kind` aboard.
func _aboard(kind: HoldCrate.Kind) -> HoldCrate:
	for c in _host.interior.containers():
		if c.kind == kind and not c.fixed:
			return c
	return null


func test_a_crate_towed_out_is_junk_scrap_on_the_nose_and_stays_out() -> void:
	assert_bool(_host.board(_derelict)).is_true()
	var crate := _aboard(HoldCrate.Kind.CRATE)
	var key := _host.interior.crate_key(crate)
	var size := crate.size
	crate.take_lug(1)
	assert_bool(_ship.carry(crate, true)).is_true()
	_host.leave(true)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("CarryingState")
	var block := _ship.freight as ScrapBlock
	assert_object(block).is_not_null()
	assert_bool(block.is_crate()).is_true()
	assert_bool(block.junk).is_true()
	assert_bool(block.artifact).is_false()
	assert_bool(ScrapIntake.takes(block)).override_failure_message("the bay buys it").is_true()
	assert_vector(block.crate_size).is_equal(size)
	assert_vector(block.lug_facing).is_equal(HoldCrate.LUG_SIDES[1])
	assert_str(block.label).is_equal("CRATE")
	assert_int(block.value).is_between(1, 20)
	assert_bool(_gs.progress.holds(Progress.CRATES_OUT, key)).is_true()
	assert_object(_world_can()).is_null()
	# Saved and loaded, it is the same crate
	var rows := Freight.snapshot_all(get_tree())
	assert_int(rows.size()).is_equal(1)
	_ship.discard_freight()
	block.free()
	var back := Freight.from_row(_world, rows[0]) as ScrapBlock
	assert_bool(back.is_crate()).is_true()
	assert_vector(back.crate_size).is_equal(size)
	assert_int(back.value).is_equal(int(rows[0]["scrap_value"]))
	back.free()
	# Boarded again, that crate isn't in its hold
	assert_bool(_host.board(_derelict)).is_true()
	for c in _host.interior.containers():
		assert_str(_host.interior.crate_key(c)).is_not_equal(key)


func test_a_can_sells_for_two_debris_blocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 50:
		var crate := InteriorHost.roll_crate_value(false, rng)
		var can := InteriorHost.roll_crate_value(true, rng)
		# A debris block's 3 cuts crack off 2 to 5 shards (GemData.junk_drops)
		assert_int(crate).is_between(2 * GemData.value_of("shard"), 5 * GemData.value_of("shard"))
		assert_int(can).is_between(4 * GemData.value_of("shard"), 10 * GemData.value_of("shard"))


func test_once_out_the_interior_never_puts_it_back() -> void:
	_board_with_artifact()
	_host.leave(true)
	assert_bool(_host.board(_derelict)).is_false()  # laden: no boarding
	_ship.let_go()
	assert_bool(_host.board(_derelict)).is_true()
	assert_object(ArtifactJam.find_aboard(get_tree())).is_null()
	var kinds := _host.interior.containers().map(func(c: HoldCrate) -> int: return c.kind)
	assert_bool(kinds.has(HoldCrate.Kind.ARTIFACT)).is_false()
	assert_bool(kinds.has(HoldCrate.Kind.CREDIT)).is_true()
	# Aboard, the world's can (frozen outside) jams nothing
	assert_float(ArtifactJam.signal_for(_ship)).is_equal(1.0)
	# The dev panel's reset puts it back
	_host.leave()
	Playtest.reset_derelict()
	assert_bool(_gs.progress.holds(Progress.ARTIFACT_OUT, _derelict.key)).is_false()


func test_it_saves_and_loads_like_any_freight() -> void:
	_board_with_artifact(1)
	_host.leave(true)
	# Clamped: back on the nose after a load
	var rows := Freight.snapshot_all(get_tree())
	assert_int(rows.size()).is_equal(1)
	assert_bool(rows[0]["scrap_tallow"]).is_true()
	assert_bool(rows[0]["clamped"]).is_true()
	Freight.clear_all(get_tree())
	await await_idle_frame()
	var back := Freight.restore_all(_world, rows) as ScrapBlock
	assert_object(back).is_not_null()
	assert_bool(back.tallow).is_true()
	assert_bool(back.artifact).is_true()
	assert_vector(back.lug_facing).is_equal(HoldCrate.LUG_SIDES[1])
	assert_vector(back.lug_position).is_equal(back.lug_at(1))
	assert_float(back.mass).is_equal(ScrapBlock.TALLOW_MASS)
	assert_bool(back.is_in_group(ArtifactJam.GROUP)).is_true()
	back.process_mode = Node.PROCESS_MODE_INHERIT
	assert_bool(_ship.carry(back, true)).is_true()
	assert_bool(ArtifactJam.carried_by(_ship)).is_true()
	# Let go in space: saved loose, and can be clamped again by any Lug
	var loose := _ship.let_go() as ScrapBlock
	assert_bool(loose.is_loose()).is_true()
	rows = Freight.snapshot_all(get_tree())
	assert_bool(rows[0]["clamped"]).is_false()
	Freight.clear_all(get_tree())
	await await_idle_frame()
	assert_object(Freight.restore_all(_world, rows)).override_failure_message("loose, not clamped").is_null()
	var again := _world_can()
	assert_object(again).is_not_null()
	again.offer_lug(again.to_global(again.lug_at(3)) + Vector2(0, 5).rotated(again.global_rotation))
	assert_vector(again.lug_facing).is_equal(HoldCrate.LUG_SIDES[3])
	# Rook's artifact is not this one
	assert_object(BuriedArtifact.find(get_tree())).is_null()


func test_it_looks_as_it_did_in_the_hold() -> void:
	var can := ScrapBlock.make_tallow_stone()
	var held := HoldCrate.make(HoldCrate.Kind.ARTIFACT, 45.0)
	# The same chunk of the Veld Gate, the same way up, its box the crate's size
	assert_int(can.chunk).is_equal(GateChunks.STONE_1)
	assert_array(Array(can.outline)).is_equal(Array(held.outline))
	assert_vector(Freight.bounds(can.outline).size).is_equal_approx(held.size, Vector2.ONE * 0.01)
	assert_float(maxf(held.size.x, held.size.y)).override_failure_message("through a 90 px door").is_less_equal(86.0)
	assert_float(can.mass).is_equal(HoldCrate.ARTIFACT_MASS)
	assert_object(can.edge_color).is_equal(held.edge_color)
	# The ring's own rock out in the world (ScrapArt.CHUNK_STONE); its lit stone in the dark hold
	assert_object(can.body_tint()).is_equal(ScrapArt.CHUNK_STONE)
	assert_str(can.art).is_equal(held.art)
	# A Lug on each face, where it was aboard
	for i in HoldCrate.LUG_SIDES.size():
		assert_vector(can.lug_at(i)).is_equal(held.lug_at(i))
		assert_vector(can.lug_at(i)).is_equal(GateChunks.face_point(GateChunks.STONE_1, HoldCrate.LUG_SIDES[i]))
	can.free()
	held.free()


func test_the_crew_react_to_the_second_artifact() -> void:
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	chatter.set_process(false)
	add_child(chatter)
	_gs.progress.set_stage(Progress.Stage.HEADING)
	EventBus.artifact_stored.emit(true)
	while RobotRadio.crew_channel.is_active():
		RobotRadio.crew_advance()
	var want := []
	for line in CrewLines.SECOND_ARTIFACT:
		want.append(Said.t(line))
	assert_array(_heard).is_equal(want)
	assert_bool(_heard.any(func(l: Array) -> bool: return l[0] == "BEX" and "just one" in l[1])).is_true()
	assert_bool(_heard.any(func(l: Array) -> bool: return l[0] == "NEW HAND")).is_false()
