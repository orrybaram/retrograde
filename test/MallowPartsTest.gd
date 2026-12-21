extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")


const SAVE_FILE := "user://mallow_parts_test_save.cfg"
const MAIN_SOURCE := """extends Node
enum MainGameState { MENU, PLAYING, GAME_OVER }
var current_game_state := MainGameState.PLAYING
var force_crew_chatter := true
func is_playing() -> bool:
	return current_game_state == MainGameState.PLAYING
"""

var _world: Node2D
var _gs: GameState
var _station: SpaceStation
var _intake: ScrapIntake
var _ship: Ship
var _planet: Node2D
var _rook: Node2D
var _parts: MallowParts
var _was_active: bool
var _was_file: String
var _heard: Array[String] = []
var _stored := 0


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_FILE))
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	add_child(_gs)
	_gs.set_process(false)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(_ship)
	_ship.get_node("HarvestCone").free()
	_planet = Node2D.new()
	_world.add_child(_planet)
	_planet.global_position = Vector2(60000, 0)
	_rook = Node2D.new()
	_planet.add_child(_rook)
	_rook.global_position = Vector2(40000, 0)
	_parts = MallowParts.new()
	_rook.add_child(_parts)
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	_heard.clear()
	_stored = 0
	EventBus.scrap_delivered.connect(_on_delivered)
	EventBus.credits_gained.connect(_on_credits)
	EventBus.artifact_stored.connect(_on_artifact)
	EventBus.globe_part_stored.connect(_on_part)
	RobotRadio.reset()
	await get_tree().process_frame
	_intake = ScrapIntake.find(get_tree())
	_gs.progress.set_stage(Progress.Stage.OPEN)
	Calendar.reset()


func after_test() -> void:
	EventBus.scrap_delivered.disconnect(_on_delivered)
	EventBus.credits_gained.disconnect(_on_credits)
	EventBus.artifact_stored.disconnect(_on_artifact)
	EventBus.globe_part_stored.disconnect(_on_part)
	DerelictShip.clear_all(get_tree())
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	RobotRadio.reset()
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	Calendar.reset()
	_ship.free()
	_station.free()


func _on_delivered(_value: int) -> void:
	_heard.append("scrap_delivered")


func _on_credits(_amount: int, _at: Vector2) -> void:
	_heard.append("credits_gained")


func _on_artifact(_tallow := false) -> void:
	_heard.append("artifact_stored")


func _on_part(_id: String) -> void:
	_stored += 1


func _count(id: String) -> int:
	var n := 0
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.part == id and not block.is_queued_for_deletion():
			n += 1
	return n


func _assert_out(ids: Array, why: String) -> void:
	for id in GlobeParts.ALL:
		assert_int(_count(id)).override_failure_message("%s: %s" % [why, id]).is_equal(1 if id in ids else 0)


func _globe() -> Observatory:
	return Observatory.find(get_tree())


func _carry(id: String) -> ScrapBlock:
	var piece := MallowParts.find_part(get_tree(), id)
	assert_bool(_ship.carry(piece, true)).is_true()
	_ship.global_position += _intake.intake_point(piece) - piece.global_position
	return piece


func _deliver(id: String) -> void:
	var piece := _carry(id)
	assert_object(ScrapIntake.accepting(get_tree(), piece)).override_failure_message("the arm takes %s" % id).is_same(_intake)
	_intake.seat_all(_ship.let_go_all())


func _saved_parts() -> Array:
	var out := []
	for row in Save.snapshot(SAVE_FILE).freight():
		if str(row.get("scrap_part", "")) != "":
			out.append(row["scrap_part"])
	return out


func test_a_new_game_has_one_of_each_at_its_spot_unmarked() -> void:
	EventBus.planets_restored.emit()
	_assert_out(GlobeParts.ALL, "a new game")
	for id in GlobeParts.ALL:
		var piece := MallowParts.find_part(get_tree(), id)
		assert_float(piece.global_position.distance_to(_rook.global_position)).is_equal_approx((MallowParts.PLACES[id]["off"] as Vector2).length(), 1.0)
		assert_bool(piece.is_big()).override_failure_message("%s is the arm's work" % id).is_true()
		assert_bool(piece.stacks()).is_false()
		assert_bool(piece.is_essential()).is_true()
		assert_bool(piece.handled).is_false()
		assert_int(piece.value).is_equal(0)
	EventBus.planets_restored.emit()
	_assert_out(GlobeParts.ALL, "settled twice")


func test_the_parts_ring_the_scrap_the_same_way_every_day() -> void:
	EventBus.planets_restored.emit()
	for day in [1, 2, 5]:
		Calendar.set_day(day)
		_rook.position = Vector2.from_angle(day) * 20000.0
		_parts.settle()
		for id in GlobeParts.ALL:
			var off := MallowParts.find_part(get_tree(), id).global_position - _rook.global_position
			assert_float(off.distance_to(MallowParts.PLACES[id]["off"])).override_failure_message("%s on day %d" % [id, day]).is_less(1.0)
			assert_float(off.length()).is_between(2200.0, 2500.0)


func test_a_far_answer_is_still_lit_when_it_reaches_the_ship() -> void:
	EventBus.planets_restored.emit()
	var piece := MallowParts.find_part(get_tree(), GlobeParts.AFT)
	var far := ScrapBlock.PART_ANSWER_RANGE * 0.95
	var clarity := piece.answer_clarity(far, SonarPulse.END_RADIUS * 2.0)
	assert_float(clarity).is_greater(0.0)
	piece.on_sonar_touched(SonarPulse.long_answer_strength(far, 2.0), clarity)
	var echo: SonarEcho = piece.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is SonarEcho)[0]
	assert_float(echo.end_radius).override_failure_message("it goes on past the ship").is_greater(far * 1.2)
	assert_bool(echo.steady).is_true()


func test_a_part_comes_back_off_its_row() -> void:
	for id in GlobeParts.ALL:
		var piece := ScrapBlock.make_part(id)
		_world.add_child(piece)
		var back := ScrapBlock.blank_from_row(piece.to_row())
		assert_str(back.part).is_equal(id)
		assert_str(back.label).is_equal(piece.label)
		assert_array(Array(back.outline)).is_equal(Array(piece.outline))
		back.free()


func test_none_for_a_save_with_the_globe_nor_after_the_storm() -> void:
	StationGoods.record(_gs.progress, StationGoods.OBSERVATORY, 2)
	EventBus.planets_restored.emit()
	_assert_out([], "a globe off MOSS")
	assert_bool(_globe().built).is_true()
	assert_bool(Records.is_earned(_record(), _gs)).override_failure_message("no MALLOW record for a bought one").is_false()


func test_the_storm_takes_the_ones_still_out() -> void:
	EventBus.planets_restored.emit()
	_gs.progress.mark(Progress.GLOBE_PARTS_IN, GlobeParts.AFT)
	_gs.progress.flag(Progress.STORM_HIT)
	Calendar.set_day(2)
	_assert_out([], "after the storm")
	assert_int(_gs.progress.count(Progress.GLOBE_PARTS_UP)).override_failure_message("nobody left to put it up").is_equal(0)


func test_a_part_never_handled_goes_back_to_its_spot_on_a_load() -> void:
	EventBus.planets_restored.emit()
	var fore := MallowParts.find_part(get_tree(), GlobeParts.FORE)
	var gallery := MallowParts.find_part(get_tree(), GlobeParts.GALLERY)
	fore.global_position += Vector2(2500, 900)
	gallery.global_position += Vector2(2500, 900)
	gallery.handled = true
	var left := gallery.global_position
	EventBus.planets_restored.emit()
	_assert_out(GlobeParts.ALL, "one of each")
	assert_float(fore.global_position.distance_to(_parts.place_of(GlobeParts.FORE))).is_less(1.0)
	assert_float(gallery.global_position.distance_to(left)).override_failure_message("a handled one stays").is_less(1.0)


func test_a_part_let_go_of_is_there_the_next_day() -> void:
	EventBus.planets_restored.emit()
	var piece := MallowParts.find_part(get_tree(), GlobeParts.FORE)
	piece.handled = true
	var at := _rook.global_position + Vector2(300, -3000)
	piece.global_position = at
	Calendar.set_day(2)
	assert_float(piece.global_position.distance_to(at)).is_less(1.0)
	assert_int(_count(GlobeParts.FORE)).is_equal(1)
	assert_bool(piece.handled).is_true()


func test_the_arm_takes_a_part_unpaid_and_the_beam_never() -> void:
	EventBus.planets_restored.emit()
	var piece := _carry(GlobeParts.AFT)
	_ship.global_position += _intake.catch_point() - piece.global_position
	assert_object(ScrapIntake.accepting(get_tree(), piece)).override_failure_message("not the beam").is_null()
	_ship.global_position += _intake.intake_point(piece) - piece.global_position
	for node in get_tree().get_nodes_in_group("scrap_intakes"):
		if (node as ScrapIntake).underside:
			assert_bool((node as ScrapIntake).takes_here(piece)).override_failure_message("not the underside").is_false()
	Save.save(_gs, _ship)
	assert_int(_saved_parts().size()).is_equal(3)
	var stores := _gs.stores
	_intake.seat_all(_ship.let_go_all())
	assert_bool(_gs.progress.holds(Progress.GLOBE_PARTS_IN, GlobeParts.AFT)).override_failure_message("held at once").is_true()
	assert_array(_saved_parts()).override_failure_message("the save has the other two").contains_exactly_in_any_order([GlobeParts.FORE, GlobeParts.GALLERY])
	assert_int(_gs.stores).is_equal(stores)
	assert_array(_heard).is_empty()
	assert_int(_gs.progress.blocks_banked()).is_equal(0)
	EventBus.planets_restored.emit()
	assert_int(_count(GlobeParts.AFT)).override_failure_message("a load mid-claw makes no second one").is_equal(0)


func test_the_frame_fills_in_overnight_in_any_order() -> void:
	for order: Array in [[GlobeParts.GALLERY, GlobeParts.FORE, GlobeParts.AFT], [GlobeParts.AFT, GlobeParts.GALLERY, GlobeParts.FORE],
			[GlobeParts.FORE, GlobeParts.AFT, GlobeParts.GALLERY]]:
		for kind in [Progress.GLOBE_PARTS_IN, Progress.GLOBE_PARTS_UP, Progress.STATION_GOODS]:
			_gs.progress.clear(kind)
		Calendar.reset()
		EventBus.planets_restored.emit()
		_assert_out(GlobeParts.ALL, "afresh")
		for i in order.size():
			_gs.progress.mark(Progress.GLOBE_PARTS_IN, order[i])
			EventBus.planets_restored.emit()
			assert_int(_globe().up.size()).override_failure_message("not before the morning").is_equal(i)
			assert_bool(_globe().built).is_false()
			Calendar.set_day(Calendar.day + 1)
			_assert_out(order.slice(i + 1), "after %d" % (i + 1))
			if i < 2:
				assert_array(Array(_globe().up)).contains_exactly_in_any_order(order.slice(0, i + 1))
				assert_bool((_globe().get_node("Interior") as CanvasItem).visible).is_equal(GlobeParts.GALLERY in order.slice(0, i + 1))
				assert_bool(Records.is_earned(_record(), _gs)).is_false()
		assert_bool(_globe().built).override_failure_message("whole").is_true()
		assert_int(StationGoods.day_bought(_gs.progress, StationGoods.OBSERVATORY)).is_equal(4)
		assert_bool(Records.is_earned(_record(), _gs)).is_true()


func _record() -> Dictionary:
	for record in Records.ALL:
		if record["key"] == Records.LINER:
			return record
	return {}


func _chatter() -> CrewChatter:
	var main := auto_free(Node.new()) as Node
	var script := GDScript.new()
	script.source_code = MAIN_SOURCE
	script.reload()
	main.set_script(script)
	main.add_to_group("main")
	add_child(main)
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	chatter.set_process(false)
	add_child(chatter)
	return chatter


func test_kit_speaks_up_once_as_each_part_nears_the_arm() -> void:
	var chatter := _chatter()
	EventBus.planets_restored.emit()
	for i in GlobeParts.ALL.size():
		var id := GlobeParts.ALL[i]
		RobotRadio.silence()
		var piece := _carry(id)
		_ship.global_position += Vector2(5000, 0)
		chatter._tick_globe_part_near()
		assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("too far out").is_false()
		_ship.global_position -= Vector2(5000, 0)
		chatter._tick_globe_part_near()
		assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.GLOBE_PART_NEAR[i][1]))
		RobotRadio.silence()
		chatter._tick_globe_part_near()
		assert_bool(RobotRadio.crew_channel.is_active()).override_failure_message("once").is_false()
		_ship.let_go_all()
		_gs.progress.mark(Progress.GLOBE_PARTS_IN, id)
		MallowParts.clear_part(get_tree(), id)


func test_kit_has_a_line_for_each_by_count() -> void:
	var chatter := _chatter()
	for i in GlobeParts.ALL.size():
		RobotRadio.reset()
		_gs.progress.mark(Progress.GLOBE_PARTS_IN, GlobeParts.ALL[i])
		RobotRadio.crew("DALLA", "Over here.")
		EventBus.globe_part_stored.emit(GlobeParts.ALL[i])
		chatter._tick_globe_part()
		assert_bool(chatter.globe_part_owed).override_failure_message("she waits for a quiet channel").is_true()
		RobotRadio.reset()
		chatter._tick_globe_part()
		assert_bool(chatter.globe_part_owed).is_false()
		assert_str(RobotRadio.crew_channel.current_line().display_text()).is_equal(Said.t(CrewLines.GLOBE_PART_STORED[i][1]))
