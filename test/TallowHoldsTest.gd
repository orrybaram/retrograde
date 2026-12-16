extends GdUnitTestSuite

## MV TALLOW's three holds (Derelict01, #294), each laid out in the hold puzzle workbench:
## the cargo floor and containers match its JSON, decoration on ship-only floor never moves,
## boarding lands in the middle hold, credit crates answer a ping with their worth and pay
## once, and the artifact can comes out of the left hold through the middle to the breach.

const SCENE := "res://scenes/interiors/Derelict01.tscn"
## The workbench's files (scratchpad v3/left.json, mid-leftdoor.json, right-v4.json), and
## each hold's top-left cell in the interior's grid.
const LEFT := '{"w":6,"h":8,"rows":["......","......","......","X..s..","X.s...","......","..c...","......"],"noArea":["4,1","5,1","5,0","4,0","3,0","2,0","1,0","0,0","0,1","1,6","1,7","0,7","0,6","2,7","3,7","4,7","5,7","5,6","2,6","3,6","4,6","3,1","2,1","1,1","4,2","5,2","2,2","1,2","0,2","0,5","1,5","3,5","4,5","5,5"],"doors":[[6,3,1],[6,4,1]]}'
const MIDDLE := '{"w":6,"h":8,"rows":["scCCBB",".AAEEs","......","......","......","....JJ","FG..II","FG..HH"],"noArea":["1,0","1,1","2,1","3,1","4,0","5,0","3,0","2,0","1,5","1,6","0,6","0,5","1,2","2,2","3,2","4,1","5,1","5,2","4,2","5,6","4,5","4,6","5,5","5,7","4,7","1,7","0,7"],"doors":[[3,8,1],[2,8,1],[6,4,1],[6,3,1],[-1,3,1],[-1,4,1]]}'
const RIGHT := '{"w":6,"h":8,"rows":["GGKKHH","FFJJII","......","......","......","......","CCAAEE","BB..DD"],"noArea":["0,0","1,1","2,1","1,2","0,2","0,1","4,2","5,2","1,0","2,0","3,0","4,0","5,0","0,7","0,6","0,5","5,1","4,1","3,1","4,3","5,3","5,4","5,5","5,7","5,6","1,7","1,6","1,5","4,4","4,5","4,6","4,7"],"doors":[[-1,4,1],[-1,3,1]]}'
const ORIGINS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(8, 1), Vector2i(15, 1)]

var _gs: GameState
var _in: Interior
var _ship: Ship

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)
	_in = load(SCENE).instantiate() as Interior
	add_child(auto_free(_in))
	await await_idle_frame()

func after_test() -> void:
	if _ship and is_instance_valid(_ship):
		_ship.free()
	_ship = null
	for a in ["action", "thrust", "reverse_thrust", "turn_left", "turn_right", "strafe_left", "strafe_right"]:
		Input.action_release(a)
	NavSystem.track_home()

func _json(k: int) -> Dictionary:
	return JSON.parse_string([LEFT, MIDDLE, RIGHT][k])

## The ship aboard this interior, flying, at rest at `cell`, nose `turn` rad.
func _board(cell: Vector2i, turn := -PI / 2.0) -> void:
	if _ship and is_instance_valid(_ship):
		_ship.free()
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_ship.mass = 3.0  # as in Main
	add_child(_ship)
	_ship.state_machine.change_state("BoardedState")
	_in.ship = _ship
	BoardedState.place_ship(_ship, Transform2D(turn, _in.to_global(_in.cell_center(cell))))
	await get_tree().physics_frame

## The cells container `c` covers now (the interior's grid).
func _cells(c: HoldCrate) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var half := (c.size * 0.5).rotated(c.rotation).abs()
	var at := _in.to_local(c.global_position)
	var r := Rect2(at - half, half * 2.0)
	for y in range(floori(r.position.y / _in.tile), ceili(r.end.y / _in.tile)):
		for x in range(floori(r.position.x / _in.tile), ceili(r.end.x / _in.tile)):
			if r.has_point(_in.cell_center(Vector2i(x, y))):
				out.append(Vector2i(x, y))
	return out

func _hold_crate_at(cell: Vector2i) -> HoldCrate:
	for c in _in.containers():
		if _cells(c).has(cell):
			return c
	return null


func test_three_holds_side_by_side_from_the_workbench() -> void:
	var holds := _in.holds()
	assert_int(holds.size()).is_equal(3)
	for k in 3:
		assert_vector(Vector2(holds[k].origin)).is_equal(Vector2(ORIGINS[k]))
		assert_vector(Vector2(holds[k].size)).is_equal(Vector2(6, 8))
		assert_array(holds[k].rows).is_equal(_json(k)["rows"])
		# Every hold cell is open deck
		for y in 8:
			for x in 6:
				assert_bool(_in.is_open(ORIGINS[k] + Vector2i(x, y))).is_true()


func test_cargo_floor_matches_each_holds_json() -> void:
	for k in 3:
		var j := _json(k)
		var no := HoldLayout.parse_cells(PackedStringArray(j["noArea"]))
		for y in 8:
			for x in 6:
				var cell := ORIGINS[k] + Vector2i(x, y)
				assert_bool(_in.is_cargo(cell)).override_failure_message("hold %d cell %d,%d" % [k, x, y]).is_equal(not no.has(Vector2i(x, y)))
		for d: Array in j["doors"]:
			assert_bool(_in.is_cargo(ORIGINS[k] + Vector2i(int(d[0]), int(d[1])))).is_true()
	# The cargo doors are the doorways and the breach
	for cell: Vector2i in [Vector2i(7, 4), Vector2i(7, 5), Vector2i(14, 4), Vector2i(14, 5), Vector2i(10, 9), Vector2i(11, 9)]:
		assert_bool(_in.is_cargo(cell)).is_true()
	assert_array(_in.cells_of(Interior.BREACH)).contains_exactly([Vector2i(10, 9), Vector2i(11, 9)])


func test_containers_match_each_holds_json() -> void:
	var holds := _in.holds()
	for k in 3:
		var rows: Array = _json(k)["rows"]
		var want := {}  # letter -> cells
		var crates := 0
		for y in rows.size():
			for x in (rows[y] as String).length():
				var ch: String = rows[y][x]
				if ch == ".":
					continue
				if ch == "s" or ch == "c":
					crates += 1
					want["%s%d_%d" % [ch, x, y]] = [ORIGINS[k] + Vector2i(x, y)]
				else:
					if not want.has(ch):
						want[ch] = []
					want[ch].append(ORIGINS[k] + Vector2i(x, y))
		var got := _in.containers_in(holds[k])
		assert_int(got.size()).override_failure_message("hold %d" % k).is_equal(want.size())
		for key: String in want:
			var cells: Array = want[key]
			var c := _hold_crate_at(cells[0])
			assert_object(c).override_failure_message("hold %d %s" % [k, key]).is_not_null()
			var have := _cells(c)
			assert_array(have).override_failure_message("hold %d %s" % [k, key]).contains_exactly_in_any_order(cells)
			var kind := HoldCrate.Kind.CAN
			match key[0]:
				"s": kind = HoldCrate.Kind.CRATE
				"c": kind = HoldCrate.Kind.CREDIT
				"X": kind = HoldCrate.Kind.ARTIFACT
			assert_int(c.kind).override_failure_message("hold %d %s" % [k, key]).is_equal(kind)
	# Two credit crates, middle and left; one artifact can, in the left hold
	var credits := _in.containers().filter(func(c: HoldCrate) -> bool: return c.kind == HoldCrate.Kind.CREDIT)
	assert_int(credits.size()).is_equal(2)
	var artifact := _in.containers().filter(func(c: HoldCrate) -> bool: return c.kind == HoldCrate.Kind.ARTIFACT)
	assert_int(artifact.size()).is_equal(1)
	assert_bool(holds[0].has_cell((artifact[0] as HoldCrate).home_cell)).is_true()
	assert_bool((artifact[0] as HoldCrate).is_in_group(ArtifactJam.GROUP)).is_true()
	assert_object(ArtifactJam.find(get_tree())).is_same(artifact[0])


func test_decoration_on_ship_only_floor_never_moves() -> void:
	# The right hold: can A (on the grate's pit) moves, can C beside it is decoration
	var a := _hold_crate_at(Vector2i(17, 7))
	var c := _hold_crate_at(Vector2i(15, 7))
	assert_bool(a.fixed).is_false()
	assert_bool(a.is_in_group(HoldCrate.GROUP)).is_true()
	assert_bool(c.fixed).is_true()
	assert_bool(c.freeze).is_true()
	assert_bool(c.is_in_group(HoldCrate.GROUP)).override_failure_message("the magnet never takes it").is_false()
	# The middle hold's top-left crate is on cargo floor (it moves); the one top-right is not
	assert_bool(_hold_crate_at(Vector2i(8, 1)).fixed).is_false()
	assert_bool(_hold_crate_at(Vector2i(13, 2)).fixed).is_true()
	# Every fixed container has a cell off the cargo floor; every loose one is all on it
	for k in _in.containers():
		var off := _cells(k).any(func(cell: Vector2i) -> bool: return not _in.is_cargo(cell))
		assert_bool(k.fixed).is_equal(off)


func test_boarding_lands_in_the_middle_hold_over_the_breach() -> void:
	var middle := _in.holds()[1]
	var spawn := _in.cell_of(_in.spawn_position())
	assert_bool(middle.has_cell(spawn)).is_true()
	assert_float(_in.spawn_position().x).is_equal(11.0 * _in.tile)  # between lane columns 2 and 3
	assert_vector(_in.inward()).is_equal(Vector2.UP)
	for b in _in.cells_of(Interior.BREACH):
		assert_bool(middle.has_cell(b + Vector2i.UP)).is_true()


func test_a_credit_crate_glows_when_pinged_and_fades() -> void:
	var crate := _hold_crate_at(Vector2i(3, 7))  # the left hold's, on the floor
	assert_int(crate.kind).is_equal(HoldCrate.Kind.CREDIT)
	assert_bool(crate.revealed).is_false()
	var glow := crate.get_node("Glow") as CrateGlow
	assert_bool(glow.is_lit()).is_false()
	crate.on_sonar_touched(1.0, 1.0)
	assert_bool(crate.revealed).is_true()
	assert_bool(glow.is_lit()).is_true()
	glow._process(CrateGlow.RISE)
	assert_float(glow.amount()).is_equal(1.0)
	# Fades slowly away over a few seconds
	glow._process(CrateGlow.FADE * 0.5)
	assert_float(glow.amount()).is_equal_approx(0.5, 0.001)
	glow._process(CrateGlow.FADE * 0.5)
	assert_bool(glow.is_lit()).is_false()
	assert_bool(crate.revealed).override_failure_message("still marked after the glow").is_true()
	# The next ping lights it again; opening puts it out quickly
	crate.on_sonar_touched(1.0, 1.0)
	glow._process(CrateGlow.RISE)
	crate.set_opened()
	glow._process(CrateGlow.PUT_OUT)
	assert_bool(glow.is_lit()).is_false()
	crate.on_sonar_touched(1.0, 1.0)
	assert_bool(glow.is_lit()).override_failure_message("opened: no glow").is_false()
	# Plain crates have nothing to show
	var plain := _hold_crate_at(Vector2i(4, 4))
	plain.on_sonar_touched(1.0, 1.0)
	assert_bool(plain.revealed).is_false()


func test_space_beside_a_credit_crate_opens_it_and_pays_once() -> void:
	var crate := _hold_crate_at(Vector2i(3, 7))
	# Parked to its left on the ship-only floor
	await _board(Vector2i(2, 7), 0.0)
	assert_object(_in.credit_crate_at_hand()).is_same(crate)
	_in._physics_process(1.0 / 60.0)
	assert_str(_in.prompt).contains("OPEN")
	var before := _gs.stores
	_in._unhandled_input(_press())
	assert_int(crate.paid).is_between(HoldCrate.CREDIT_RANGE.x, HoldCrate.CREDIT_RANGE.y)
	assert_int(_gs.stores).is_equal(before + crate.paid)
	assert_bool(crate.opened).is_true()
	assert_bool(crate.tag_showing()).override_failure_message("OPEN shows as it opens").is_true()
	assert_bool(_gs.progress.holds(Progress.OPENED_CRATES, _in.crate_key(crate))).is_true()
	# The press was the crate's: no ping charges and the magnet isn't armed off it
	assert_bool(_ship.sonar.charging).is_false()
	# Again: nothing
	assert_object(_in.credit_crate_at_hand()).is_null()
	_in._unhandled_input(_press())
	assert_bool(_in.open_credit_crate(crate)).is_false()
	assert_int(_gs.stores).is_equal(before + crate.paid)
	# Loaded again, it is open from the start
	var again := load(SCENE).instantiate() as Interior
	add_child(auto_free(again))
	await await_idle_frame()
	var opened := again.containers().filter(func(c: HoldCrate) -> bool: return c.kind == HoldCrate.Kind.CREDIT and c.opened)
	assert_int(opened.size()).is_equal(1)
	assert_vector(Vector2((opened[0] as HoldCrate).home_cell)).is_equal(Vector2(crate.home_cell))
	assert_bool((opened[0] as HoldCrate).tag_showing()).override_failure_message("no OPEN on a crate loaded open").is_false()


func test_the_open_tag_fades_after_opening() -> void:
	var crate := _hold_crate_at(Vector2i(3, 7))
	crate.set_opened(true, true)
	assert_bool(crate.tag_showing()).is_true()
	await get_tree().create_timer(HoldCrate.TAG_HOLD + HoldCrate.TAG_FADE + 0.2).timeout
	assert_bool(crate.tag_showing()).override_failure_message("OPEN stuck on").is_false()


func test_credit_rolls_stay_in_range_on_the_step_and_vary() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seen := {}
	for i in 200:
		var v := HoldCrate.roll_credits(rng)
		assert_int(v).is_between(HoldCrate.CREDIT_RANGE.x, HoldCrate.CREDIT_RANGE.y)
		assert_int(v % HoldCrate.CREDIT_STEP).is_equal(0)
		seen[v] = true
	assert_int(seen.size()).is_greater(5)


func test_a_crate_needs_the_ship_parked_beside_it() -> void:
	await _board(Vector2i(2, 4), 0.0)  # across the hold
	assert_object(_in.credit_crate_at_hand()).is_null()
	await _board(Vector2i(2, 7), 0.0)
	_ship.linear_velocity = Vector2(Interior.CONSOLE_STILL * 2.0, 0)
	assert_object(_in.credit_crate_at_hand()).override_failure_message("not while moving").is_null()


## The middle hold's credit crate is boxed in: a crate on its left, cans right and below.
## Off its corner, past the crate beside it, it won't open; with that crate pulled down
## out of the way, parked where it was, it will.
func test_a_boxed_in_credit_crate_needs_its_neighbour_moved() -> void:
	var credit := _hold_crate_at(Vector2i(9, 1))
	assert_int(credit.kind).is_equal(HoldCrate.Kind.CREDIT)
	var neighbour := _hold_crate_at(Vector2i(8, 1))
	assert_int(neighbour.kind).is_equal(HoldCrate.Kind.CRATE)
	# Tucked into the corner below the neighbour, as close as the ship gets
	await _board(Vector2i(8, 2), 0.0)
	_ship.global_position = _in.to_global(_in.cell_rect(Vector2i(8, 2)).position + Vector2(_in.tile - 12, 11))
	assert_float(Interior.crate_distance(credit, _ship.global_position)).is_less(Interior.CRATE_REACH)
	assert_object(_in.credit_crate_at_hand()).override_failure_message("not past its neighbour").is_null()
	neighbour.global_position = _in.to_global(_in.cell_center(Vector2i(8, 4)))
	await _board(Vector2i(8, 1), 0.0)
	assert_object(_in.credit_crate_at_hand()).is_same(credit)


## Movable containers are lighter than decoration, every container stands above the deck,
## and the deck (the walkway the ship flies over) above the sunk cargo floor, so all read in
## the dark. Fixed containers are painted from the interior's palette, no two touching alike.
func test_what_moves_reads_lighter_than_what_doesnt() -> void:
	var movable := _hold_crate_at(Vector2i(4, 4))
	var fixed: HoldCrate = null
	for c in _in.get_tree().get_nodes_in_group(HoldCrate.FIXED_GROUP):
		fixed = c
	assert_bool(movable.fixed).is_false()
	assert_object(fixed).is_not_null()
	assert_float(movable.body_tint().get_luminance()).is_greater(fixed.body_tint().get_luminance())
	assert_float(Interior.DECK_FILL.get_luminance()).is_greater(Interior.CARGO_FLOOR.get_luminance())
	var fixed_all: Array[HoldCrate] = []
	for c in _in.get_tree().get_nodes_in_group(HoldCrate.FIXED_GROUP):
		var crate := c as HoldCrate
		if crate.kind == HoldCrate.Kind.CAN or crate.kind == HoldCrate.Kind.CRATE:
			fixed_all.append(crate)
			assert_bool(Interior.PAINTS.has(crate.body_tint())).is_true()
			assert_float(crate.body_tint().get_luminance()).is_greater(Interior.DECK_FILL.get_luminance())
	for a in fixed_all:
		for b in fixed_all:
			if a != b and Interior._touching(a, b):
				assert_object(a.paint).is_not_equal(b.paint)


## The hold's work lights go to the lamp with their own colour. The gate stone is
## its own stone and quiet until a ring reaches it: then it tears, with a soft
## purple pool on the deck, and both die away.
func test_work_lights_and_the_artifact_can_answering_a_ping() -> void:
	var artifact: HoldCrate = ArtifactJam.find(get_tree())
	assert_int(artifact.outline.size()).is_greater(4)
	assert_object(artifact.body_tint()).is_equal(ScrapArt.GATE_STONE)
	var lamp := _in.get_node("Art").material as ShaderMaterial
	var purple := Vector3(HoldCrate.GLOW.r, HoldCrate.GLOW.g, HoldCrate.GLOW.b)
	_in._light_lamps()
	var colors: PackedVector3Array = lamp.get_shader_parameter("light_colors")
	var works := 0
	for c in colors:
		if c.is_equal_approx(Vector3(0.95, 0.9, 0.78)):
			works += 1
	assert_int(works).is_equal(3)
	assert_bool(colors.has(purple)).override_failure_message("no glow until pinged").is_false()
	assert_bool(artifact.tear().is_tearing()).is_false()
	artifact.on_sonar_touched(1.0, 1.0)
	assert_bool(artifact.tear().is_tearing()).is_true()
	_in._light_lamps()
	colors = lamp.get_shader_parameter("light_colors")
	var lights: PackedVector4Array = lamp.get_shader_parameter("lights")
	assert_bool(colors.has(purple)).is_true()
	assert_vector(Vector2(lights[colors.find(purple)].x, lights[colors.find(purple)].y)).is_equal(artifact.global_position)
	artifact.tear()._process(ArtifactTear.TEAR + 0.1)
	assert_bool(artifact.tear().is_tearing()).is_false()
	assert_object(artifact.glow_light()).is_equal(Vector4.ZERO)


func _press() -> InputEventAction:
	var e := InputEventAction.new()
	e.action = &"action"
	e.pressed = true
	return e


## The gate stone (chunk STONE_1, #372) stowed on end in the left hold, on cargo floor clear
## of the wall: its whole outline over cargo cells, its long side across the band (it fits
## the 90 px band, door and lane, and never turns aboard).
func test_the_gate_stone_is_stowed_on_end_on_cargo_floor() -> void:
	var stone: HoldCrate = ArtifactJam.find(get_tree())
	assert_int(stone.kind).is_equal(HoldCrate.Kind.ARTIFACT)
	assert_float(stone.rotation).is_equal(0.0)
	assert_array(Array(stone.outline)).is_equal(Array(GateChunks.outline(GateChunks.STONE_1)))
	assert_float(stone.size.y).is_greater(stone.size.x)
	assert_float(stone.size.y).is_less_equal(2.0 * _in.tile - HoldCrate.GAP)
	assert_array(_cells(stone)).contains_exactly_in_any_order([Vector2i(1, 4), Vector2i(1, 5)])
	for p in stone.outline:
		var cell := _in.cell_of(_in.to_local(stone.to_global(p)))
		assert_bool(_in.is_cargo(cell)).override_failure_message("%s over %s, not cargo" % [p, cell]).is_true()
	var box := Freight.bounds(stone.outline)
	box.position += _in.to_local(stone.global_position)
	assert_float(box.position.x).is_greater_equal(_in.tile + HoldCrate.GAP * 0.5 - 0.01)
	# Clear of the crate beside it in the band
	assert_bool(box.intersects(_hold_crate_at(Vector2i(3, 5)).footprint())).is_false()


## The left hold's 3 moves, the crates put aside by hand, then the artifact can clamped by
## its right Lug and pulled out through the (opened) left door, along the middle hold's band;
## let go, clamped again by its bottom Lug and pulled down the lane, the ship backing into
## the breach first (Interior.left_through_breach) with it still on the nose: every step
## on cargo floor.
func test_the_artifact_can_comes_out_through_the_middle_to_the_breach() -> void:
	_in.door(1).open(false)
	var artifact: HoldCrate = ArtifactJam.find(get_tree())
	# Moves 1 and 2: the crates in its way pushed aside (up one, down one)
	_hold_crate_at(Vector2i(4, 4)).global_position = _in.to_global(_in.cell_center(Vector2i(4, 3)))
	_hold_crate_at(Vector2i(3, 5)).global_position = _in.to_global(_in.cell_center(Vector2i(3, 6)))
	await get_tree().physics_frame
	# Move 3: clamp its right Lug and pull it east
	await _board(Vector2i(3, 4), PI)
	await _clamp_by(artifact, Vector2.RIGHT)
	# East to the middle of the middle hold's lane (columns 10 and 11: the stone is wider
	# than one)
	var lane_x := _in.to_global(Vector2(11.0 * _in.tile, 0.0)).x
	for i in 600:
		var at := artifact.global_position.x
		if at >= lane_x - 1.0:
			break
		_ship.linear_velocity = Vector2(minf(90.0, (lane_x - at) * 4.0 + 10.0), 0)
		await get_tree().physics_frame
	assert_float(artifact.global_position.x).is_equal_approx(lane_x, 3.0)
	# Let go and take its bottom Lug, to back down the lane nose first
	_ship.linear_velocity = Vector2.ZERO
	_ship.let_go()
	await _clamp_by(artifact, Vector2.DOWN)
	# Pulled down the lane, the ship backing out first: into the breach, still laden
	var left := [false]
	_in.left_through_breach.connect(func() -> void: left[0] = true)
	for i in 600:
		if left[0]:
			break
		_ship.linear_velocity = Vector2(0, 90.0)
		await get_tree().physics_frame
	assert_bool(left[0]).override_failure_message("never reached the breach").is_true()
	assert_object(_ship.freight).is_same(artifact)
	assert_float(artifact.global_position.x).is_equal_approx(lane_x, 3.0)


## The same way out, but pushed: clamped by its top Lug and shoved down the lane load first.
## The stone stops at the lip and the ship behind it never reaches the breach, so the stone
## reaching it is what lets the ship out (Interior.load_at_breach), still laden.
func test_the_artifact_can_comes_out_pushed_load_first() -> void:
	_in.door(1).open(false)
	var artifact: HoldCrate = ArtifactJam.find(get_tree())
	_hold_crate_at(Vector2i(4, 4)).global_position = _in.to_global(_in.cell_center(Vector2i(4, 3)))
	_hold_crate_at(Vector2i(3, 5)).global_position = _in.to_global(_in.cell_center(Vector2i(3, 6)))
	await get_tree().physics_frame
	await _board(Vector2i(3, 4), PI)
	await _clamp_by(artifact, Vector2.RIGHT)
	var lane_x := _in.to_global(Vector2(11.0 * _in.tile, 0.0)).x
	for i in 600:
		var at := artifact.global_position.x
		if at >= lane_x - 1.0:
			break
		_ship.linear_velocity = Vector2(minf(90.0, (lane_x - at) * 4.0 + 10.0), 0)
		await get_tree().physics_frame
	_ship.linear_velocity = Vector2.ZERO
	_ship.let_go()
	# Take its top Lug: the ship above it, nose down, pushing
	await _clamp_by(artifact, Vector2.UP)
	var left := [false]
	_in.left_through_breach.connect(func() -> void: left[0] = true)
	for i in 600:
		if left[0]:
			break
		_ship.linear_velocity = Vector2(0, 90.0)
		await get_tree().physics_frame
	assert_bool(left[0]).override_failure_message("pushed, never got out").is_true()
	assert_object(_ship.freight).is_same(artifact)
	assert_float(_ship.global_position.y).is_less(artifact.global_position.y)


## The ship parked off container `c`'s Lug on its `side` (global), nose facing it, held there
## until the magnet clamps it.
func _clamp_by(c: HoldCrate, side: Vector2) -> void:
	var i := 0  # LUG_SIDES is the can's own frame (on end: rotated)
	for k in HoldCrate.LUG_SIDES.size():
		if HoldCrate.LUG_SIDES[k].rotated(c.rotation).dot(side) > 0.9:
			i = k
	var turn := (-side).angle()
	var lug := c.to_global(c.lug_at(i))
	BoardedState.place_ship(_ship, Transform2D(turn, lug + side * 14.0 - Ship.NOSE.rotated(turn)))
	Input.action_release("action")
	await get_tree().physics_frame
	Input.action_press("action")
	for k in 120:
		await get_tree().physics_frame
		if _ship.is_carrying():
			break
	Input.action_release("action")
	assert_object(_ship.freight).is_same(c)


## The right hold's puzzle can't be skipped: a ring from anywhere with can A still over the
## pit doesn't reach the cabin switch (GrateLock.boxed_in); from the pit under it, it does.
func test_can_a_must_come_off_the_pit_before_the_switch_hears_a_ring() -> void:
	var lock := _in.locks.values()[0] as GrateLock
	await _board(Vector2i(17, 3))
	assert_bool(lock.boxed_in(_ship)).override_failure_message("can A is in the way").is_true()
	lock.on_sonar_touched(3.0)
	assert_bool(lock.is_answering()).is_false()
	await _board(Vector2i(17, 8))
	assert_bool(lock.boxed_in(_ship)).override_failure_message("nothing between the pit and the switch").is_false()
	lock.on_sonar_touched(1.0)
	assert_bool(lock.is_answering()).is_true()


## Red marks what matters: one light in the crew cabin by the switch, one over the shut door.
## The door's light and the switch's beacon go green once the switch hears a ring.
func test_the_door_light_and_the_switch_beacon_go_green_when_the_switch_is_heard() -> void:
	var lock := _in.lock(1)
	var door_light := _in.get_node("DoorLight") as EmergencyLight
	assert_object(door_light.door_node).is_same(_in.door(1))
	assert_object(door_light.current_color()).is_equal(Colors.RUST_RED)
	assert_object(lock.beacon_color()).is_equal(Colors.RUST_RED)
	assert_int(_in.find_children("*", "EmergencyLight", false, false).filter(
		func(l: EmergencyLight) -> bool: return l.color == Colors.RUST_RED and l.bar).size()).is_equal(2)
	lock.set_heard_quietly()
	assert_object(lock.beacon_color()).is_equal(Colors.SIGNAL_GREEN)
	assert_float(lock.beacon()).is_equal(1.0)
	_in.door(1).open(false)
	assert_object(door_light.current_color()).is_equal(Colors.SIGNAL_GREEN)


## The conduit from the switch to the left door shows only inside the walls, reaches from the
## switch to the door, and sends a pulse down when the computer lets the door go.
func test_the_conduit_runs_in_the_walls_from_the_switch_to_the_door() -> void:
	var conduit := _in.get_node("Conduit1") as Conduit
	assert_object(conduit.lock).is_same(_in.lock(1))
	assert_bool(conduit.runs.is_empty()).is_false()
	for r in conduit.runs:
		for p in [r[0], r[1], (r[0] + r[1]) * 0.5]:
			var c := _in.cell_char(_in.cell_of(p))
			assert_bool(c == Interior.WALL or Interior.LOCKS.contains(c)).override_failure_message("%s is on %s" % [p, c]).is_true()
	assert_object(_in.cell_of(conduit.points[0])).is_equal(_in.cells_of("a")[0])
	var end := _in.cell_of(conduit.points[conduit.points.size() - 1])
	assert_object(end).is_equal(_in.cells_of("1").back() + Vector2i.DOWN)
	assert_bool(conduit.is_pulsing()).is_false()
	await _board(Vector2i(17, 8))
	_in.lock(1).unlock()
	assert_bool(conduit.is_pulsing()).is_true()
