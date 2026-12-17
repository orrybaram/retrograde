extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## Bex refuses a gate chunk at SRV-7's bay (#386): a chunk of the Veld Gate (stone 1 or the
## floater) on the pilot's nose near either bay, crew talk on, has Bex give her whole refusal
## the first time in a save (CrewLines.CHUNK_REFUSED) and puts the tracker on the chunk's hole
## in the Veld Gate, shown as `???`. The same day she says nothing more; a later day gets the
## short reminder (CHUNK_REFUSED_AGAIN) and the tracker back, once that day.

const SAVE_FILE := "user://chunk_refusal_test_save.cfg"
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
var _gate: Gate
var _chatter: CrewChatter
var _heard: Array = []
var _was_active: bool
var _was_file: String
var _was_day: int


func before_test() -> void:
	RobotRadio.reset()
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_world.add_child(_ship)
	_ship.get_node("HarvestCone").free()
	var veld := load("res://entities/Planet/Planet.tscn").instantiate() as Planet
	veld.name = "Veld"
	veld.radius = 400.0
	veld.enable_orbiting = false
	veld.position = Vector2(40000, 0)
	_world.add_child(veld)
	_gate = load("res://entities/structures/Gate.tscn").instantiate() as Gate
	_gate.broken = true
	_gate.enable_orbiting = false
	veld.add_child(_gate)
	_was_active = Playtest.active
	_was_file = Pilots.save_file
	Playtest.active = true
	Pilots.save_file = SAVE_FILE
	_was_day = Calendar.day
	Calendar.day = 5
	var script := GDScript.new()
	script.source_code = MAIN_SOURCE
	script.reload()
	var main := auto_free(Node.new()) as Node
	main.set_script(script)
	main.add_to_group("main")
	add_child(main)
	_chatter = auto_free(CrewChatter.new()) as CrewChatter
	add_child(_chatter)
	_chatter.set_process(false)  # after: ready turns it back on
	_heard.clear()
	RobotRadio.crew_line_started.connect(_on_line)
	await get_tree().process_frame
	_intake = ScrapIntake.find(get_tree())


func after_test() -> void:
	RobotRadio.crew_line_started.disconnect(_on_line)
	RobotRadio.reset()
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	Calendar.day = _was_day
	Playtest.active = _was_active
	Pilots.save_file = _was_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	_ship.free()
	_station.free()


func _on_line(line: RadioLine, _vars: Dictionary) -> void:
	_heard.append([line.callsign, line.display_text()])


func _drain() -> void:
	while RobotRadio.crew_channel.is_active():
		RobotRadio.crew_advance()


## Chunk `id` clamped on the ship's nose, `off` px from the bay's intake point, the tracker
## taken off it (as if the pilot had set their own waypoint).
func _carry_chunk(id := GateChunks.STONE_1, off := Vector2.ZERO) -> ScrapBlock:
	var block := ScrapBlock.make_tallow_stone() if id == GateChunks.STONE_1 else ScrapBlock.make_chunk(id)
	_world.add_child(block)
	assert_bool(_ship.carry(block, true)).is_true()
	_ship.global_position += _intake.intake_point(block) + off - block.global_position
	NavSystem.track_home()
	return block


## A pass of the chatter's frame, and whatever it said.
func _tick() -> Array:
	_heard.clear()
	_chatter._tick_refusal()
	_drain()
	return _heard.duplicate()


func _assert_tracking_hole(id: int) -> void:
	var target := NavSystem.get_target() as NodeTrackingTarget
	assert_object(target).override_failure_message("tracking the gate").is_not_null()
	assert_object(target.node).is_same(_gate.hole_for(id))
	assert_object(target.node.get_parent()).is_same(_gate)
	assert_str(target.label).is_equal("???")


func _lines(pool: Array) -> Array:
	var out := []
	for line in pool:
		out.append([line[0], line[1]])
	return out


func test_bex_refuses_stone_1_at_the_bay_and_puts_the_gate_on_the_board() -> void:
	_carry_chunk()
	assert_array(_tick()).is_equal(_lines(Said.t(CrewLines.CHUNK_REFUSED)))
	_assert_tracking_hole(GateChunks.STONE_1)


func test_the_same_day_she_says_nothing_more_even_after_a_reload() -> void:
	_carry_chunk()
	_tick()
	NavSystem.track_home()
	assert_array(_tick()).is_empty()
	# The flags come back from the save as they were
	RobotRadio.load_seen(RobotRadio.seen_ids())
	assert_array(_tick()).is_empty()
	assert_bool(NavSystem.is_tracking_home()).is_true()


func test_a_later_day_gets_the_short_line_and_the_tracker_back_once() -> void:
	_carry_chunk()
	_tick()
	Calendar.day += 1
	NavSystem.track_home()
	assert_array(_tick()).is_equal(_lines(Said.t(CrewLines.CHUNK_REFUSED_AGAIN)))
	_assert_tracking_hole(GateChunks.STONE_1)
	NavSystem.track_home()
	assert_array(_tick()).is_empty()
	Calendar.day += 3
	assert_array(_tick()).is_equal(_lines(Said.t(CrewLines.CHUNK_REFUSED_AGAIN)))


## Until she has said it, the TALLOW's stone heads home like any find; after, for its hole. The
## other chunks always knew.
func test_the_stone_heads_for_the_gate_only_once_bex_has_said_so() -> void:
	var block := _carry_chunk()
	assert_object(block.destination()).is_same(NavSystem.home_target())
	_tick()
	assert_object(block.destination()).is_same(_gate.hole_for(GateChunks.STONE_1).tracking_target())


func test_the_floater_counts_too() -> void:
	_carry_chunk(GateChunks.FLOATER)
	assert_array(_tick()).is_equal(_lines(Said.t(CrewLines.CHUNK_REFUSED)))
	_assert_tracking_hole(GateChunks.FLOATER)


func test_out_of_sight_of_the_bay_nothing_is_said() -> void:
	_carry_chunk(GateChunks.STONE_1, Vector2(0, -CrewChatter.REFUSE_SIGHT - 50.0))
	assert_array(_tick()).is_empty()
	assert_bool(RobotRadio.has_seen(ScrapBlock.REFUSED_KEY)).is_false()


func test_a_plain_block_at_the_bay_gets_no_refusal() -> void:
	var block := ScrapBlock.make(20, false)
	_world.add_child(block)
	assert_bool(_ship.carry(block, true)).is_true()
	_ship.global_position += _intake.intake_point(block) - block.global_position
	assert_array(_tick()).is_empty()


func test_no_refusal_after_the_storm_or_the_prologue() -> void:
	_carry_chunk()
	_gs.progress.flag(Progress.STORM_HIT)
	assert_array(_tick()).is_empty()
	_gs.progress.set_stage(Progress.Stage.POST_STORM)
	assert_array(_tick()).is_empty()
	assert_bool(RobotRadio.has_seen(ScrapBlock.REFUSED_KEY)).is_false()
