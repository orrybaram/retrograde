extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## The crew on the broken ring (#403): the first sight of it, once a save, by who is there; the
## lines for each piece going in, in any order; and the morning after a pilot brings the TALLOW's
## stone out before the Foreman ever gave the heading.

const MAIN_SOURCE := """extends Node
enum MainGameState { MENU, PLAYING, GAME_OVER }
var current_game_state := MainGameState.PLAYING
var force_crew_chatter := true
func is_playing() -> bool:
	return current_game_state == MainGameState.PLAYING
"""
const ODD_SOURCE := """extends Node
var along := false
func with_dalla() -> bool:
	return along
func holds_channel() -> bool:
	return false
"""

var _world: Node2D
var _gs: GameState
var _gate: Gate
var _ship: Node2D
var _odd: Node
var _chatter: CrewChatter
var _heard: Array = []


func _scripted(source: String, group: StringName) -> Node:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	var node := auto_free(Node.new()) as Node
	node.set_script(script)
	node.add_to_group(group)
	add_child(node)
	return node


func before_test() -> void:
	RobotRadio.reset()
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	var veld := load("res://entities/Planet/Planet.tscn").instantiate() as Planet
	veld.name = "Veld"
	veld.radius = 400.0
	veld.enable_orbiting = false
	_world.add_child(veld)
	_gate = load("res://entities/structures/Gate.tscn").instantiate() as Gate
	_gate.broken = true
	_gate.enable_orbiting = false
	veld.add_child(_gate)
	_scripted(MAIN_SOURCE, &"main")
	_odd = _scripted(ODD_SOURCE, &"odd_return")
	_chatter = auto_free(CrewChatter.new()) as CrewChatter
	add_child(_chatter)
	_chatter.set_process(false)
	_ship = Node2D.new()
	_world.add_child(_ship)
	_ship.add_to_group("ship")
	_ship.global_position = _gate.global_position + Vector2(50000, 0)
	RobotRadio.silence()
	_heard.clear()
	RobotRadio.crew_line_started.connect(_on_line)


func after_test() -> void:
	RobotRadio.crew_line_started.disconnect(_on_line)
	RobotRadio.reset()
	Freight.clear_all(get_tree())
	NavSystem.track_home()


func _on_line(line: RadioLine, _vars: Dictionary) -> void:
	_heard.append([line.callsign, line.display_text()])


## Whatever the crew have said since the last call.
func _said() -> Array:
	while RobotRadio.crew_channel.is_active():
		RobotRadio.crew_advance()
	var out := _heard.duplicate()
	_heard.clear()
	return out


func _come_by() -> void:
	_ship.global_position = _gate.global_position + Vector2(500, 0)
	_gate.identify_if_near(_ship.global_position)
	_chatter._tick_ring()


# --- The first sight ---

func test_alone_the_first_sight_gets_one_reaction_a_save() -> void:
	_come_by()
	assert_array(_said()).is_equal(Said.t(CrewLines.RING_ALONE))
	_come_by()
	assert_array(_said()).is_empty()
	RobotRadio.load_seen(RobotRadio.seen_ids())
	_come_by()
	assert_array(_said()).is_empty()


func test_with_dalla_the_first_sight_is_hers_and_only_that() -> void:
	_odd.set("along", true)
	_come_by()
	assert_array(_said()).is_equal(Said.t(CrewLines.RING_WITH_DALLA))
	_come_by()
	assert_array(_said()).is_empty()


func test_dalla_knows_a_pilot_who_had_already_found_it_once() -> void:
	_come_by()
	_said()
	_odd.set("along", true)
	_come_by()
	assert_array(_said()).is_equal(Said.t(CrewLines.RING_KNEW))
	_come_by()
	assert_array(_said()).is_empty()


## A save from before anyone said anything has the ring marked as seen and no flag of ours.
func test_an_old_save_with_the_ring_seen_only_hears_that_dalla_knows() -> void:
	_gs.progress.mark(Progress.IDENTIFIED_GATES, _gate.save_key())
	_come_by()
	assert_array(_said()).is_empty()
	_odd.set("along", true)
	_come_by()
	assert_array(_said()).is_equal(Said.t(CrewLines.RING_KNEW))


func test_nobody_says_anything_far_off_or_after_the_storm() -> void:
	_gs.progress.mark(Progress.IDENTIFIED_GATES, _gate.save_key())
	_odd.set("along", true)
	_chatter._tick_ring()
	assert_array(_said()).is_empty()
	_gs.progress.flag(Progress.STORM_HIT)
	_come_by()
	assert_array(_said()).is_empty()


# --- The pieces ---

## Fit `id` as the ring does once it is home: in the ledger, then announced.
func _fit(id: int, powered := false) -> Array:
	_gs.progress.mark(Progress.FITTED_STONES, str(id))
	EventBus.stone_fitted.emit(id, powered)
	return _said()


func test_the_floater_first_then_the_rest() -> void:
	assert_array(_fit(GateChunks.FLOATER)).is_equal(Said.t(CrewLines.FLOATER_FITTED_FIRST))
	assert_array(_fit(GateChunks.STONE_1)).is_equal(Said.t(CrewLines.STONE_1_FITTED))
	assert_array(_fit(GateChunks.STONE_2)).is_equal(Said.t(CrewLines.STONE_2_FITTED))
	assert_array(_fit(GateChunks.STONE_3, true)).is_empty()


func test_the_floater_later_says_nothing() -> void:
	assert_array(_fit(GateChunks.STONE_1)).is_equal(Said.t(CrewLines.STONE_1_FITTED))
	assert_array(_fit(GateChunks.STONE_3)).is_empty()
	assert_array(_fit(GateChunks.FLOATER)).is_empty()
	assert_array(_fit(GateChunks.STONE_2, true)).is_empty()


func test_the_tallows_stone_last_leaves_it_to_the_ring_waking() -> void:
	for id in [GateChunks.STONE_2, GateChunks.FLOATER, GateChunks.STONE_3]:
		_fit(id)
	assert_array(_fit(GateChunks.STONE_1, true)).is_empty()


# --- The job already done ---

func _morning(stage: Progress.Stage) -> Array:
	_gs.progress.set_stage(stage)
	_said()
	_chatter.morning_owed = stage
	_chatter.play_morning()
	return _said()


func test_the_foreman_finds_the_job_already_done_once() -> void:
	for stage: Progress.Stage in [Progress.Stage.STONE_OUT, Progress.Stage.OPEN]:
		RobotRadio.reset()
		_gs.progress = Progress.new()
		var fitted := stage == Progress.Stage.OPEN
		if fitted:
			_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))
		assert_array(_morning(stage)).is_equal(Said.t(CrewLines.JOB_SCOOPED) + Said.t(CrewLines.tow_lines(fitted)))
		assert_bool(_gs.progress.flagged(Progress.JOB_TOLD)).is_true()
		assert_array(_morning(stage)).is_not_equal(Said.t(CrewLines.JOB_SCOOPED))


func test_a_pilot_he_did_send_gets_the_usual_morning() -> void:
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	assert_array(_morning(Progress.Stage.STONE_OUT)).is_not_equal(Said.t(CrewLines.JOB_SCOOPED))


func test_every_morning_with_the_stone_loose_says_where_it_goes() -> void:
	for take in CrewLines.MORNING[Progress.Stage.STONE_OUT]:
		assert_str(str(Said.t(take))).contains("Horseshoe")


# --- What the Horseshoe did (TOW) ---

func test_the_first_morning_with_the_stone_out_says_the_goal_once() -> void:
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	var first := _morning(Progress.Stage.STONE_OUT)
	assert_array(first).is_equal(Said.t(CrewLines.tow_lines(false)))
	assert_str(first[2][1]).is_equal(Said.t(CrewLines.TOW_PUT_BACK))
	assert_str(str(first)).not_contains("%s")
	assert_str(str(_morning(Progress.Stage.OPEN))).not_contains("full tow")


func test_fitting_the_stone_once_they_know_is_no_longer_a_guess() -> void:
	RobotRadio.mark_seen(CrewChatter.LOG_KEY)
	assert_array(_fit(GateChunks.STONE_1)).is_equal(Said.t(CrewLines.STONE_1_FITTED_KNOWN))


func test_the_horseshoe_is_pointed_out_once_and_not_to_one_who_has_been() -> void:
	_chatter.horseshoe_owed = true
	_chatter._tick_horseshoe(CrewChatter.HORSESHOE_QUIET + 1.0)
	assert_array(_said()).is_equal(Said.t(CrewLines.HORSESHOE))
	RobotRadio.reset()
	RobotRadio.mark_seen(CrewChatter.RING_KEY)
	_chatter.horseshoe_owed = true
	_chatter._tick_horseshoe(CrewChatter.HORSESHOE_QUIET + 1.0)
	assert_array(_said()).is_empty()


# --- Dalla on the CALLOW's pod (POD_RUMOUR) ---

func test_the_first_open_morning_adds_the_pod_rumour_once() -> void:
	RobotRadio.mark_seen(CrewChatter.TOW_KEY)
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	var first := _morning(Progress.Stage.OPEN)
	assert_array(first.slice(first.size() - CrewLines.POD_RUMOUR.size())).is_equal(Said.t(CrewLines.POD_RUMOUR))
	assert_int(first.size()).is_greater(CrewLines.POD_RUMOUR.size())  # after the usual morning
	assert_str(str(_morning(Progress.Stage.OPEN))).not_contains("beacon")


func test_no_pod_rumour_once_the_drawer_has_been_found() -> void:
	RobotRadio.mark_seen(CrewChatter.TOW_KEY)
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	_gs.progress.flag(Progress.SEEDS_FOUND)
	assert_str(str(_morning(Progress.Stage.OPEN))).not_contains("beacon")


func test_no_pod_rumour_before_the_stone_is_in() -> void:
	RobotRadio.mark_seen(CrewChatter.TOW_KEY)
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	_gs.progress.flag(Progress.JOB_TOLD)
	for stage: Progress.Stage in [Progress.Stage.ORDINARY, Progress.Stage.STONE_OUT, Progress.Stage.REMIND]:
		assert_str(str(_morning(stage))).not_contains("beacon")


func test_the_scooped_job_morning_leaves_the_rumour_for_the_next() -> void:
	assert_array(_morning(Progress.Stage.OPEN).slice(0, CrewLines.JOB_SCOOPED.size())).is_equal(Said.t(CrewLines.JOB_SCOOPED))
	var next := _morning(Progress.Stage.OPEN)
	assert_array(next.slice(next.size() - CrewLines.POD_RUMOUR.size())).is_equal(Said.t(CrewLines.POD_RUMOUR))


func test_the_rumour_never_says_who_wants_the_seeds() -> void:
	var said := str(CrewLines.POD_RUMOUR).to_lower()
	for word in ["moss", "seed", "trade", "callow"]:
		assert_str(said).not_contains(word)
