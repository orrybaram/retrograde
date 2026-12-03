extends GdUnitTestSuite

## An Automaton's Record: meeting UNIT-7 on the first transmission, that meeting
## surviving a save, and the A U T O M A T O N S section of the Log's Records tab
## (ui/log/RecordsTab.gd). The Bodies section has its own tests; what is tested here is
## the one cursor running through both.
##
## The Log lists only what the player reached, so the empty state has to stay
## reachable.

const RADIO_SCRIPT := preload("res://scripts/RobotRadio.gd")
const SAVE_FILE := "user://automaton_test_save.cfg"
const GUIDE := Automatons.GUIDE

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


# --- Meeting an Automaton ----------------------------------------------------

## The radio is a link to UNIT-7 at SRV-7, so the first transmission is the meeting.
func test_the_guide_is_met_on_the_first_transmission() -> void:
	var radio := _radio()
	assert_bool(_gs.progress.holds(Progress.MET_AUTOMATONS, Names.GUIDE)).is_false()
	radio.request(_conv(&"hello"))
	assert_bool(_gs.progress.holds(Progress.MET_AUTOMATONS, Names.GUIDE)).is_true()


func test_the_guide_is_filed_under_the_designation_its_record_uses() -> void:
	var radio := _radio()
	radio.request(_conv(&"hello"))
	assert_array(Array(_gs.progress.list(Progress.MET_AUTOMATONS))).contains_exactly([GUIDE.record_key()])
	assert_str(GUIDE.record_key()).is_equal(Names.GUIDE)


## The Log only ever gains Records: a second transmission changes nothing.
func test_meeting_the_guide_again_adds_nothing() -> void:
	var radio := _radio()
	radio.request(_conv(&"hello"))
	radio.silence()
	radio.request(_conv(&"again"))
	assert_int(_gs.progress.count(Progress.MET_AUTOMATONS)).is_equal(1)


# --- The save ----------------------------------------------------------------

## A continue brings back the Automatons the player met, from wherever the ledger writes.
func test_the_guide_is_still_met_on_a_continue() -> void:
	_radio().request(_conv(&"hello"))
	_gs.progress = _gs.progress.resumed()
	assert_bool(_gs.progress.holds(Progress.MET_AUTOMATONS, Names.GUIDE)).is_true()


## The save file keeps met Automatons where saves before the ledger did, and a meeting is
## written into it at once, keeping everything else.
func test_met_automatons_round_trip_through_the_save_file() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 42)
	cfg.save(SAVE_FILE)
	Progress.new(Progress.FileStore.new(SAVE_FILE)).mark(Progress.MET_AUTOMATONS, Names.GUIDE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_array(Array(ledger.list(Progress.MET_AUTOMATONS))).contains_exactly([Names.GUIDE])
	cfg.load(SAVE_FILE)
	assert_int(cfg.get_value("stats", "stores")).is_equal(42)
	assert_array(Array(cfg.get_value("automatons", "met"))).contains_exactly([Names.GUIDE])
	# Meeting an Automaton is not powering a Gate: the lists are kept apart
	assert_int(ledger.count(Progress.POWERED_GATES)).is_equal(0)


func test_a_save_from_before_records_reads_as_nobody_met() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 7)
	cfg.save(SAVE_FILE)
	var ledger := Progress.new(Progress.FileStore.new(SAVE_FILE)).resumed()
	assert_int(ledger.count(Progress.MET_AUTOMATONS)).is_equal(0)


func test_a_new_game_clears_the_met_automatons() -> void:
	_gs.progress.mark(Progress.MET_AUTOMATONS, Names.GUIDE)
	_gs.reset_all_state()
	assert_int(_gs.progress.count(Progress.MET_AUTOMATONS)).is_equal(0)
	assert_bool(_gs.progress.holds(Progress.MET_AUTOMATONS, Names.GUIDE)).is_false()


# --- Notes -------------------------------------------------------------------

## The Record is never empty: the Guide's first Note is keyed to no Modules online.
func test_the_guide_holds_a_note_from_the_first_transmission() -> void:
	assert_array(GUIDE.notes_at(0)).has_size(1)


## Every step of Titan Influence, stubbed in turn. The Guide's Notes are keyed to
## 0, 1, 3 and 5, so steps 2 and 4 add nothing and no step ever takes one back.
func test_every_step_of_influence_reveals_the_guides_notes() -> void:
	var counts: Array[int] = []
	for influence in range(Gate.MODULE_COUNT + 1):
		counts.append(GUIDE.notes_at(influence).size())
	assert_array(counts).contains_exactly([1, 2, 2, 3, 3, 4])


## A Note is the player's own writing, not the Guide talking: terminal uppercase, and
## none of the Guide's radio or greeting register.
func test_the_guides_notes_are_not_the_guide_talking() -> void:
	for note in GUIDE.notes_at(Gate.MODULE_COUNT):
		assert_str(note).is_equal(note.to_upper())
		assert_str(note).not_contains("Welcome")


func test_a_note_waits_for_the_influence_step_it_is_keyed_to() -> void:
	var npc := NPCData.new()
	npc.record_notes = ["IT NEVER ASKS WHERE I WENT.", "IT KNEW THE NAME BEFORE I SAID IT."]
	npc.note_influence = [0, 3]
	assert_array(npc.notes_at(0)).contains_exactly(["IT NEVER ASKS WHERE I WENT."])
	assert_array(npc.notes_at(2)).contains_exactly(["IT NEVER ASKS WHERE I WENT."])
	assert_array(npc.notes_at(3)).contains_exactly(
			["IT NEVER ASKS WHERE I WENT.", "IT KNEW THE NAME BEFORE I SAID IT."])


func _radio() -> Node:
	var radio: Node = auto_free(RADIO_SCRIPT.new())
	radio.guide_awake = true  # asleep, it takes no calls at all
	add_child(radio)
	return radio


func _conv(id: StringName) -> RadioConversation:
	return RadioConversation.make(id, [RadioLine.make("%s line" % id)])


## Titan Influence brought up to `count`: one powered Gate per Module online, which is
## exactly what GameState.titan_influence() counts and what the dev panel's MODULES
## ONLINE row sets. A Module never goes offline, so it only ever goes up.
