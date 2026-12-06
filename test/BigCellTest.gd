extends GdUnitTestSuite

## The big cell (#326): with Gear.CELL owned the Aux cell holds Cell.BIG_CELL (a fifth) more,
## a rest fills it to that, a save restores it, and one bought mid-day comes charged with what
## it adds. A Cell made alone (no GameState) is a stock LENGTH. Day 3's signal waits for it
## (OddReturnTest), and Bex's one hint plays once while it isn't fitted. A bare ledger is
## POST_STORM and owns everything, so the stock cases start a new game (Gear.start) on a
## prologue stage.

const SAVE_FILE := "user://big_cell_test_save.cfg"

var _seen: PackedStringArray
var _radio_path: String


func before_test() -> void:
	_seen = RobotRadio.seen_ids()
	_radio_path = RobotRadio.save_path
	RobotRadio.save_path = ""  # never write the player's save
	Calendar.restore(Calendar.FIRST_DAY)


func after_test() -> void:
	RobotRadio.load_seen(_seen)
	RobotRadio.save_path = _radio_path
	Calendar.restore(Calendar.FIRST_DAY)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


## A GameState on a new game's `stage`: only bought gear counts.
func _gs(stage: Progress.Stage) -> GameState:
	var gs := auto_free(GameState.new()) as GameState
	gs.set_process(false)
	add_child(gs)
	gs.progress.set_stage(stage)
	Gear.start(gs.progress)
	gs.sync_cell()
	gs.cell.refill()
	return gs


func test_a_cell_alone_is_stock() -> void:
	var cell := Cell.new()
	assert_float(cell.capacity).is_equal(Cell.LENGTH)
	assert_float(cell.left).is_equal(Cell.LENGTH)
	assert_float(Cell.BIG_CELL).is_equal(1.2)


func test_the_big_cell_holds_a_fifth_more() -> void:
	var gs := _gs(Progress.Stage.DAY_3)
	assert_float(gs.cell.capacity).override_failure_message("stock").is_equal(Cell.LENGTH)
	assert_float(gs.cell.left).is_equal(Cell.LENGTH)
	Gear.grant(gs.progress, Gear.CELL)
	assert_float(gs.cell.capacity).is_equal_approx(Cell.LENGTH * 1.2, 0.001)
	# A rest fills it to the bigger cell
	gs.cell.set_left(10.0)
	Calendar.end_day()
	assert_float(gs.cell.left).is_equal_approx(Cell.LENGTH * 1.2, 0.001)
	assert_float(gs.cell.ratio()).is_equal_approx(1.0, 0.0001)
	# Shares are of the bigger cell: LOW below 30% of it
	gs.cell.set_left(Cell.LENGTH * 1.2 * 0.31)
	assert_int(gs.cell.level()).is_equal(Cell.Level.OK)
	gs.cell.set_left(Cell.LENGTH * 1.2 * 0.29)
	assert_int(gs.cell.level()).is_equal(Cell.Level.LOW)


## Bought mid-day it comes charged with what it adds: the seconds left grow by the fifth, so a
## full cell stays full, and the change is quiet (a jump, no level warning).
func test_a_cell_bought_mid_day_adds_its_fifth_quietly() -> void:
	var gs := _gs(Progress.Stage.DAY_3)
	gs.cell.set_left(Cell.LENGTH * 0.25)  # LOW
	var levels := []
	gs.cell.level_changed.connect(func(l: Cell.Level) -> void: levels.append(l))
	var jumps := gs.cell.jumps
	Gear.grant(gs.progress, Gear.CELL)
	assert_float(gs.cell.left).is_equal_approx(Cell.LENGTH * 0.25 + Cell.LENGTH * 0.2, 0.001)
	assert_int(gs.cell.level()).is_equal(Cell.Level.OK)
	assert_int(gs.cell.jumps).is_greater(jumps)
	assert_array(levels).is_empty()


func test_the_save_restores_the_big_cell() -> void:
	var gs := _gs(Progress.Stage.DAY_3)
	Gear.grant(gs.progress, Gear.CELL)
	gs.cell.restore(1300.0)
	Save.save(gs, null, SAVE_FILE)
	gs.cell.refill()
	Save.load_into(gs, null, SAVE_FILE)
	assert_float(gs.cell.capacity).is_equal_approx(Cell.LENGTH * 1.2, 0.001)
	assert_float(gs.cell.left).override_failure_message("past a stock cell's length").is_equal_approx(1300.0, 0.001)


## An old save past DAY_3 counts the cell owned (Gear.by_stage); a new game at DAY_4 is given it.
func test_past_day_3_the_cell_is_big() -> void:
	var gs := _gs(Progress.Stage.DAY_4)
	assert_float(gs.cell.capacity).is_equal_approx(Cell.LENGTH * 1.2, 0.001)
	var old := auto_free(GameState.new()) as GameState
	old.set_process(false)
	add_child(old)
	assert_float(old.cell.capacity).override_failure_message("a bare ledger: POST_STORM").is_equal_approx(Cell.LENGTH * 1.2, 0.001)


# --- The one hint ------------------------------------------------------------------------

func test_bex_hints_once_on_day_3_and_only_without_the_cell() -> void:
	RobotRadio.reset()
	var gs := _gs(Progress.Stage.DAY_2)
	var chatter := auto_free(CrewChatter.new()) as CrewChatter
	chatter.set_process(false)
	add_child(chatter)
	assert_bool(chatter.signal_hint_due()).override_failure_message("not on day 2").is_false()
	gs.progress.set_stage(Progress.Stage.DAY_3)
	assert_bool(chatter.signal_hint_due()).is_true()
	Gear.grant(gs.progress, Gear.CELL)
	assert_bool(chatter.signal_hint_due()).override_failure_message("the cell is in: nothing to hint").is_false()
	gs.progress.unmark(Progress.OWNED_GEAR, Gear.CELL)
	gs.progress.flag(Progress.SIGNAL_FOUND)
	assert_bool(chatter.signal_hint_due()).override_failure_message("the signal is up: nothing to hint").is_false()
	gs.progress.unmark(Progress.SIGNAL_FOUND, Progress.SIGNAL_FOUND)
	chatter.play_idle()
	assert_bool(RobotRadio.has_seen(CrewChatter.SIGNAL_HINT_KEY)).is_true()
	assert_bool(chatter.signal_hint_due()).override_failure_message("said once").is_false()
	var said: String = CrewLines.SIGNAL_HINT[0][1]
	assert_str(CrewLines.SIGNAL_HINT[0][0]).is_equal("BEX")
	for word in ["store", "cell", "buy", "signal", "derelict"]:
		assert_bool(said.to_lower().contains(word)).override_failure_message("subtle: never '%s'" % word).is_false()
	RobotRadio.reset()
