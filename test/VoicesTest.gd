extends GdUnitTestSuite

## The radio's three voices (#260): UNIT-7's lines in its panel, the crew's on their own
## channel and chatter log (playing while UNIT-7 sleeps, garbling by signal), and the
## ship computer's prompts in the strip; and the prologue's SHIP scrap lesson.

const RADIO_SCRIPT := preload("res://scripts/RobotRadio.gd")
const Result := RadioQueue.Result

var _prologue := true


func after_test() -> void:
	RobotRadio.silence()
	RobotRadio.crew_signal = 1.0


func _radio(awake := false) -> Node:
	var radio: Node = auto_free(RADIO_SCRIPT.new())
	radio.guide_awake = awake
	radio.prologue_probe = func() -> bool: return _prologue
	return radio


func _voices(lines: Array[RadioLine], once := false) -> RadioConversation:
	return RadioConversation.make(&"voices", lines, RadioConversation.Priority.CHATTER, once)


# --- Lines -------------------------------------------------------------------------

func test_lines_default_to_the_robot() -> void:
	var line := RadioLine.make("Hello.")
	assert_int(line.kind).is_equal(RadioLine.Kind.ROBOT)
	assert_bool(line.is_robot()).is_true()
	assert_str(line.speaker_name()).is_equal(RobotRadio.SPEAKER_NAME)
	# Every authored conversation predates the crew: all UNIT-7's
	for conv in [RADIO_SCRIPT.MSG_WAKE, RADIO_SCRIPT.MSG_SCRAP, RADIO_SCRIPT.MSG_LOW_FUEL]:
		for l: RadioLine in conv.lines:
			assert_bool(l.is_robot()).is_true()


func test_crew_and_ship_lines_name_their_speaker() -> void:
	assert_str(RadioLine.crew_line("dalla", "Stay off my tail.").speaker_name()).is_equal("DALLA")
	assert_str(RadioLine.ship_line("BLOCK FREE.").speaker_name()).is_equal("SHIP")


# --- Routing -----------------------------------------------------------------------

func test_crew_lines_play_while_the_guide_sleeps() -> void:
	var radio := _radio(false)
	var heard := []
	radio.crew_line_started.connect(func(line: RadioLine, _v: Dictionary) -> void: heard.append(line.callsign))
	radio.crew("FOREMAN", "Morning, scrappers.")
	radio.crew("DALLA", "Stay off my tail.")
	assert_array(heard).is_equal(["FOREMAN"])
	assert_bool(radio.crew_channel.is_active()).is_true()
	# UNIT-7's own queue stays empty: nothing for its panel
	assert_bool(radio.is_active()).is_false()
	radio.crew_advance()
	assert_array(heard).is_equal(["FOREMAN", "DALLA"])


func test_robot_lines_still_drop_while_the_guide_sleeps() -> void:
	var radio := _radio(false)
	var conv := RadioConversation.make(&"tip", [RadioLine.make("Hi.")] as Array[RadioLine])
	assert_int(radio.request(conv)).is_equal(Result.REJECTED)
	assert_bool(radio.is_active()).is_false()
	assert_bool(radio.crew_channel.is_active()).is_false()


func test_a_conversation_routes_each_line_by_kind() -> void:
	var radio := _radio(true)
	var ended := [0]
	radio.crew_ended.connect(func() -> void: ended[0] += 1)
	var conv := _voices([
		RadioLine.crew_line("FOREMAN", "New hand, fly Dalla's wing."),
		RadioLine.ship_line("hold {key:action} to lock beam."),
		RadioLine.crew_line("BEX", "Ollo, you owe me."),
		RadioLine.make("Robot here."),
	] as Array[RadioLine])
	assert_int(radio.request(conv)).is_equal(Result.STARTED)
	# The crew line is on the crew channel, the robot's in UNIT-7's panel
	assert_str(radio.crew_channel.current_line().callsign).is_equal("FOREMAN")
	assert_str(radio.current_line().text).is_equal("Robot here.")
	assert_str(radio.prompt_text()).is_equal("")
	# The SHIP line's turn: up in the strip, filled and in caps, and BEX follows
	radio.crew_advance()
	assert_str(radio.prompt_text()).is_equal("HOLD %s TO LOCK BEAM." % Controls.label(&"action").to_upper())
	assert_str(radio.crew_channel.current_line().callsign).is_equal("BEX")
	radio.crew_advance()
	assert_bool(radio.crew_channel.is_active()).is_false()
	assert_int(ended[0]).is_equal(1)
	# The log keeps the crew lines only
	assert_int(radio.crew_channel.history.size()).is_equal(2)


func test_a_show_once_crew_conversation_plays_once() -> void:
	var radio := _radio(false)
	var conv := _voices([RadioLine.crew_line("DALLA", "Once.")] as Array[RadioLine], true)
	assert_int(radio.request(conv)).is_equal(Result.STARTED)
	radio.crew_advance()
	assert_int(radio.request(conv)).is_equal(Result.REJECTED)


func test_the_log_keeps_the_last_few_lines() -> void:
	var radio := _radio(false)
	for i in CrewChannel.HISTORY + 2:
		radio.crew("OLLO", "line %d" % i)
		radio.crew_advance()
	var history: Array[Dictionary] = radio.crew_channel.history
	assert_int(history.size()).is_equal(CrewChannel.HISTORY)
	assert_str((history.back()["line"] as RadioLine).text).is_equal("line %d" % (CrewChannel.HISTORY + 1))


# --- Signal --------------------------------------------------------------------------

func test_a_clear_signal_reads_whole() -> void:
	var rng := RandomNumberGenerator.new()
	assert_str(CrewChannel.garble("Field's past the marker.", 1.0, rng)).is_equal("Field's past the marker.")
	assert_str(CrewChannel.garble("Field's past the marker.", CrewChannel.CLEAR_FROM, rng)).is_equal("Field's past the marker.")


func test_a_weak_signal_scrambles_more_as_it_drops() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var text := "Stay off my tail and watch my beam. Field's past the second marker.".repeat(4)
	var lost_mid := _lost(text, CrewChannel.garble(text, 0.5, rng))
	var lost_low := _lost(text, CrewChannel.garble(text, 0.1, rng))
	assert_int(lost_mid).is_greater(0)
	assert_int(lost_low).is_greater(lost_mid)
	# Shape survives: same length, spaces where they were
	var garbled := CrewChannel.garble(text, 0.1, rng)
	assert_int(garbled.length()).is_equal(text.length())
	for i in text.length():
		if text[i] == " ":
			assert_str(garbled[i]).is_equal(" ")


func test_no_signal_is_no_carrier() -> void:
	var rng := RandomNumberGenerator.new()
	assert_str(CrewChannel.garble("Anyone?", 0.0, rng)).is_equal(CrewChannel.NO_CARRIER)


func test_the_signal_is_clamped() -> void:
	var radio := _radio()
	radio.crew_signal = 3.0
	assert_float(radio.crew_signal).is_equal(1.0)
	radio.crew_signal = -1.0
	assert_float(radio.crew_signal).is_equal(0.0)


func _lost(a: String, b: String) -> int:
	var n := 0
	for i in a.length():
		if a[i] != b[i]:
			n += 1
	return n


# --- SHIP prompts ----------------------------------------------------------------------

func test_a_ship_prompt_shows_until_cleared() -> void:
	var radio := _radio(false)
	var seen := []
	radio.ship_prompt_changed.connect(func(t: String) -> void: seen.append(t))
	radio.ship_prompt("tow it to {key:action}.", &"tow")
	assert_str(radio.prompt_text()).is_equal("TOW IT TO %s." % Controls.label(&"action").to_upper())
	radio.tick_prompt(100.0)  # no timeout: still up
	assert_str(radio.prompt_text()).is_not_empty()
	radio.clear_prompt(&"other")  # someone else's id leaves it
	assert_str(radio.prompt_text()).is_not_empty()
	radio.clear_prompt(&"tow")
	assert_str(radio.prompt_text()).is_equal("")
	assert_str(seen.back()).is_equal("")


func test_a_ship_prompt_times_out() -> void:
	var radio := _radio(false)
	radio.ship_prompt("DOCK.", &"", 2.0)
	radio.tick_prompt(1.0)
	assert_str(radio.prompt_text()).is_equal("DOCK.")
	radio.tick_prompt(1.5)
	assert_str(radio.prompt_text()).is_equal("")


func test_ship_prompts_never_garble() -> void:
	var radio := _radio(false)
	radio.crew_signal = 0.0
	radio.ship_prompt("BLOCK FREE.")
	assert_str(radio.prompt_text()).is_equal("BLOCK FREE.")


# --- The prologue's teaching -----------------------------------------------------------

func test_the_prologue_teaches_scrap_through_ship_prompts() -> void:
	var radio := _radio(false)
	radio.check_scrap(true)
	assert_bool(radio.is_active()).is_false()  # UNIT-7 sleeps
	assert_str(radio.prompt_text()).contains("SCRAP IN RANGE")
	assert_str(radio.prompt_text()).contains(Controls.label(&"action").to_upper())
	assert_str(radio.prompt_text()).not_contains("{")
	# Flew off before cutting: down, and back on the next scrap
	radio.check_scrap(false)
	assert_str(radio.prompt_text()).is_equal("")
	radio.check_scrap(true)
	assert_str(radio.prompt_text()).contains("SCRAP IN RANGE")
	# Felled: clamp it
	radio.check_scrap_felled()
	assert_str(radio.prompt_text()).contains("BLOCK FREE")
	radio.check_scrap(false)  # the scrap's gone; the block prompt stays
	assert_str(radio.prompt_text()).contains("BLOCK FREE")
	# Clamped: tow it. Let go short of the port: clamp it again
	radio.check_lesson(true, true, 0.1)
	assert_str(radio.prompt_text()).contains("SR-7'S CARGO BAY")
	radio.check_lesson(false, true, RADIO_SCRIPT.LESSON_GRACE)
	assert_str(radio.prompt_text()).contains("BLOCK FREE")
	radio.check_lesson(true, true, 0.1)
	# In at the port: done, for good
	radio.check_scrap_delivered()
	assert_str(radio.prompt_text()).is_equal("")
	assert_bool(radio.has_seen(RADIO_SCRIPT.SHIP_SCRAP_LESSON)).is_true()
	radio.check_scrap(true)
	assert_str(radio.prompt_text()).is_equal("")


## A timed warning takes the strip mid-lesson; once it runs out the lesson's prompt is back.
func test_the_lesson_prompt_comes_back_after_a_warning() -> void:
	var radio := _radio(false)
	radio.check_scrap(true)
	radio.check_scrap_felled()
	radio.check_lesson(true, true, 0.1)
	radio.check_fuel(100.0 * Drive.LOW_RATIO, 100.0)
	assert_str(radio.prompt_text()).contains("FUEL LOW")
	radio.tick_prompt(RADIO_SCRIPT.SHIP_WARNING_TIME + 0.1)
	assert_str(radio.prompt_text()).is_equal("")
	radio.check_lesson(true, true, 0.1)
	assert_str(radio.prompt_text()).contains("SR-7'S CARGO BAY")
	# The same at the clamp step, after a cell warning
	radio.check_lesson(false, true, RADIO_SCRIPT.LESSON_GRACE)
	radio.check_cell(Cell.Level.LOW)
	radio.tick_prompt(RADIO_SCRIPT.SHIP_WARNING_TIME + 0.1)
	radio.check_lesson(false, true, 0.1)
	assert_str(radio.prompt_text()).contains("BLOCK FREE")


## The block is lost (wrecked, drifted off, left behind): the lesson doesn't hang on its
## prompt, and starts over on the next scrap in range.
func test_a_lost_block_resets_the_lesson() -> void:
	var radio := _radio(false)
	radio.check_scrap(true)
	radio.check_scrap_felled()
	radio.check_lesson(false, false, RADIO_SCRIPT.LESSON_GRACE * 0.5)  # just felled: grace
	assert_str(radio.prompt_text()).contains("BLOCK FREE")
	radio.check_lesson(false, false, RADIO_SCRIPT.LESSON_GRACE)
	assert_str(radio.prompt_text()).is_equal("")
	assert_int(radio.lesson()).is_equal(RADIO_SCRIPT.Lesson.IDLE)
	assert_bool(radio.has_seen(RADIO_SCRIPT.SHIP_SCRAP_LESSON)).is_false()
	radio.check_scrap(true)
	assert_str(radio.prompt_text()).contains("SCRAP IN RANGE")
	# Lost while towing, too
	radio.check_scrap_felled()
	radio.check_lesson(true, true, 0.1)
	radio.check_lesson(false, false, RADIO_SCRIPT.LESSON_GRACE)
	assert_int(radio.lesson()).is_equal(RADIO_SCRIPT.Lesson.IDLE)
	assert_str(radio.prompt_text()).is_equal("")


## The clamp lets go before the port swallows the block (scrap_delivered comes after the
## draw-in): the strip doesn't flash back to the clamp prompt in between.
func test_a_delivery_does_not_flash_the_clamp_prompt() -> void:
	var radio := _radio(false)
	radio.check_scrap(true)
	radio.check_scrap_felled()
	radio.check_lesson(true, true, 0.1)
	var seen := []
	radio.ship_prompt_changed.connect(func(t: String) -> void: seen.append(t))
	for i in int(ScrapIntake.INTAKE_TIME / 0.05) + 1:
		radio.check_lesson(false, true, 0.05)
	radio.check_scrap_delivered()
	assert_array(seen).is_equal([""])
	assert_int(radio.lesson()).is_equal(RADIO_SCRIPT.Lesson.DONE)


## A full crew channel drops a show-once conversation without marking it seen.
func test_a_full_channel_does_not_spend_a_show_once_line() -> void:
	var radio := _radio(false)
	for i in CrewChannel.MAX_PENDING + 1:  # one on air, the queue full behind it
		radio.crew("OLLO", "filler %d" % i)
	assert_bool(radio.crew_channel.has_room()).is_false()
	var conv := _voices([RadioLine.crew_line("DALLA", "Once.")] as Array[RadioLine], true)
	assert_int(radio.request(conv)).is_equal(Result.REJECTED)
	assert_bool(radio.has_seen(&"voices")).is_false()
	assert_int(radio.crew_channel.push(RadioLine.crew_line("BEX", "x"))).is_equal(CrewChannel.Push.FULL)
	radio.crew_advance()
	assert_int(radio.request(conv)).is_equal(Result.QUEUED)
	assert_bool(radio.has_seen(&"voices")).is_true()


func test_after_the_prologue_the_robot_teaches_and_the_ship_is_quiet() -> void:
	_prologue = false
	var radio := _radio(false)
	radio.check_scrap(true)
	radio.check_scrap_felled()
	assert_str(radio.prompt_text()).is_equal("")
	radio.guide_awake = true
	radio.check_scrap(true)
	assert_object(radio.queue.current).is_same(RADIO_SCRIPT.MSG_SCRAP)
	assert_str(radio.prompt_text()).is_equal("")
	_prologue = true


func test_the_prologue_warns_of_fuel_and_the_cell_through_the_ship() -> void:
	var radio := _radio(false)
	radio.check_fuel(100.0 * Drive.LOW_RATIO, 100.0)
	assert_str(radio.prompt_text()).contains("FUEL LOW")
	radio.clear_prompt()
	radio.check_fuel(100.0 * Drive.LOW_RATIO, 100.0)  # once
	assert_str(radio.prompt_text()).is_equal("")
	radio.check_cell(Cell.Level.LOW)
	assert_str(radio.prompt_text()).contains("REST")
	assert_bool(radio.is_active()).is_false()


# --- The panels --------------------------------------------------------------------------

func test_the_chatter_log_types_the_newest_line_under_dimmed_history() -> void:
	var log: CrewLog = auto_free(CrewLog.new())
	add_child(log)
	RobotRadio.crew("FOREMAN", "Morning, scrappers.")
	await get_tree().process_frame
	RobotRadio.crew_advance()  # the Foreman's done
	RobotRadio.crew("DALLA", "Stay off my tail.")
	await get_tree().process_frame
	var rows := log.row_texts()
	assert_int(rows.size()).is_equal(2)
	assert_str(rows[0]).is_equal("FOREMAN  Morning, scrappers.")
	assert_str(rows[1]).is_equal("DALLA  Stay off my tail.")
	assert_bool(log.is_typing()).is_true()
	assert_bool(log.visible).is_true()
	# Garbles with the signal; nothing through, no carrier
	RobotRadio.crew_signal = 0.0
	await get_tree().process_frame
	assert_str(log.row_texts()[1]).is_equal("DALLA  " + CrewChannel.NO_CARRIER)


func test_the_chatter_log_waits_while_the_robot_is_on_air() -> void:
	var log: CrewLog = auto_free(CrewLog.new())
	add_child(log)
	var awake: bool = RobotRadio.guide_awake
	RobotRadio.guide_awake = true
	RobotRadio.request(RadioConversation.make(&"robot_test", [RadioLine.make("Me first.")] as Array[RadioLine]))
	RobotRadio.crew("BEX", "Fixed. Obviously fixed.")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(log.visible).is_false()
	RobotRadio.advance()
	await get_tree().process_frame
	assert_bool(log.visible).is_true()
	RobotRadio.guide_awake = awake


func test_the_prompt_strip_shows_the_ship_prompt() -> void:
	var strip: ShipPromptStrip = auto_free(ShipPromptStrip.new())
	add_child(strip)
	RobotRadio.ship_prompt("BLOCK FREE.")
	await get_tree().process_frame
	assert_str(strip.prompt_text()).is_equal("BLOCK FREE.")
	assert_bool(strip.visible).is_true()
	RobotRadio.clear_prompt()
	assert_str(strip.prompt_text()).is_equal("")
