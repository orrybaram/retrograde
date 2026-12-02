extends Node

## The guide robot's radio. Owns the transmission queue and show-once flags,
## and turns game events into help messages. RadioPanel (HUD) displays the
## current line and calls advance() when it is dismissed, or confirm() on a
## confirm line. A conversation with `pause_game` pauses the tree while on air.
##
## Anything can radio the player with
##   EventBus.radio_message_requested.emit(conversation)
## and react to a confirm line via `confirmed`.
##
## Three voices share it, by each line's RadioLine.Kind:
## - UNIT-7 (ROBOT): the queue above, RadioPanel with the face. Dropped while it sleeps.
## - The crew (CREW): their own channel (crew_channel), shown in the chatter log (CrewLog),
##   which plays while UNIT-7 sleeps and garbles by `crew_signal`. Queue one line with
##   crew("DALLA", "..."), or request a conversation of crew lines.
## - The ship computer (SHIP): one terse prompt at a time in the strip at the top of the
##   screen (ShipPromptStrip), up until clear_prompt(), a newer prompt or its timeout.
##   ship_prompt("..."). Never garbles; plays while UNIT-7 sleeps.
## A conversation's crew and SHIP lines go through the crew channel in their order (a SHIP
## line puts up its prompt when its turn comes); any robot lines in the same conversation
## are requested as a robot conversation of their own.
## While UNIT-7's panel is on air the chatter log waits hidden, and picks up after.

signal line_started(line: RadioLine, conversation: RadioConversation)
## The radio went quiet (last line dismissed, or reset).
signal transmission_ended
## The player accepted the confirm line of conversation `id`.
signal confirmed(id: StringName)
## A crew line went on air on the crew channel (CrewLog types it out).
signal crew_line_started(line: RadioLine, vars: Dictionary)
## The crew channel went quiet (its last line done, or cleared).
signal crew_ended
## The SHIP prompt changed: `text` is the new prompt, filled and in caps, or "" when cleared.
signal ship_prompt_changed(text: String)

## The Guide's designation; the same one its Record is filed under in the Log
## (Automatons.GUIDE).
const SPEAKER_NAME := Names.GUIDE

const MSG_WAKE := preload("res://entities/Robot/radio/messages/first_wake.tres")
const MSG_LOW_FUEL := preload("res://entities/Robot/radio/messages/first_low_fuel.tres")
const MSG_SCRAP := preload("res://entities/Robot/radio/messages/first_scrap.tres")
const MSG_FIRST_TRANSIT := preload("res://entities/Robot/radio/messages/first_transit.tres")
const MSG_SHIP_DESTROYED := preload("res://entities/Robot/radio/messages/ship_destroyed.tres")
const MSG_VOID_CONSUMED := preload("res://entities/Robot/radio/messages/void_consumed.tres")
## The cell running low, then onto its reserve (Cell). Each time, not once: every day has one.
const MSG_SHIFT_LOW := preload("res://entities/Robot/radio/messages/shift_low.tres")
const MSG_SHIFT_EMPTY := preload("res://entities/Robot/radio/messages/shift_empty.tres")
## The reserve ran out and SR-7 towed the ship home (Main.tow_home).
const MSG_TOWED := preload("res://entities/Robot/radio/messages/towed.tres")
## SR-7's core caught after the storm (CoreHousing.cold_start): UNIT-7 has been awake since
## the derelict, so this, not MSG_WAKE.
const MSG_CORE_RESTORED := preload("res://entities/Robot/radio/messages/core_restored.tres")

## Seconds a SHIP line from a conversation stays up when nothing clears it first.
const SHIP_LINE_TIMEOUT := 10.0

## The prologue's scrap lesson, while UNIT-7 sleeps, as SHIP prompts. Each one stays up
## until the pilot does what it asks: in range -> felled -> clamped -> delivered.
const SHIP_SCRAP := "SCRAP IN RANGE. HOLD {key:action} TO LOCK BEAM. RELEASE IN THE BAND."
const SHIP_BLOCK := "BLOCK FREE. HOLD {key:action} AT ITS LUG TO CLAMP."
const SHIP_TOW := "TOW IT TO SR-7'S CARGO BAY AND RELEASE."
## The same lesson's show-once key: done once the first block goes in.
const SHIP_SCRAP_LESSON := &"ship_scrap_lesson"
## The prologue's other day-1 warnings UNIT-7 would give: fuel and the Aux cell.
const SHIP_FUEL := "FUEL LOW. DOCK AT SR-7 TO REFUEL."
const SHIP_FUEL_ID := &"ship_low_fuel"
const SHIP_CELL_LOW := "AUX CELL LOW. DOCK AND REST."
const SHIP_CELL_RESERVE := "AUX CELL ON RESERVE. DOCK AND REST NOW."
const SHIP_WARNING_TIME := 8.0
## Seconds the lesson waits before reading a missing or let-go block as lost or dropped.
## Longer than the cargo bay's beam takes to draw a block down (ScrapIntake.INTAKE_TIME,
## 2.4 s; not named here, the radio keeps out of gameplay classes' load order).
const LESSON_GRACE := 3.0

enum Lesson { IDLE, SCRAP, BLOCK, TOW, DONE }

var queue := RadioQueue.new()
## The crew's channel: queued lines, the one on air, the log's history.
var crew_channel := CrewChannel.new()
## How well the crew channel carries, 0 (nothing) to 1 (clear). The log garbles rows by
## it (CrewChannel.garble); inside the derelict it drops with depth.
var crew_signal := 1.0:
	set(value):
		crew_signal = clampf(value, 0.0, 1.0)
## The crew channel is cut for good: the storm hit (Progress.STORM_HIT, cut_crew). Crew
## lines are dropped from then on (crew(), and a conversation's crew lines); SHIP lines
## still play. A load sets it from the ledger; a new game clears it (reset).
var crew_off := false
## Test seam: when set, answers whether the story is in its prologue instead of the
## GameState's ledger.
var prologue_probe := Callable()
## Save file the show-once flags are written into. Empty keeps them in memory only, so a
## radio in a test never touches a save file; Main points the game's at the save.
var save_path := ""

## UNIT-7 is off when the game opens: the station is dead and nobody
## is on the comms. Until the core's cold start at the end of Act 1 reboots it, every
## call - tips, alarms, the Void, a lost ship - is dropped (request() refuses them), and
## MSG_WAKE is the first thing it says. The radio is the comms system to reuse.
## The core's cold start sets it (wake_guide); so does waking it in the derelict on the
## prologue's DAY_3 (OddReturn); a load sets it from the ledger (CORE_STARTED after the
## prologue, or STORM_HIT).
var guide_awake := false

var _seen: Dictionary = {}  # StringName -> true
var _ship: Ship = null
var _pausing := false  # this radio paused the tree
var _prompt := ""  # the SHIP prompt up, filled and in caps
var _prompt_id: StringName = &""
var _prompt_left := 0.0  # seconds before it times out; 0 stays up
var _lesson := Lesson.IDLE
var _no_block_for := 0.0  # seconds the lesson has gone without a scrap block in the world
var _let_go_for := 0.0  # seconds since the towed block came off the nose

func _ready() -> void:
	EventBus.radio_message_requested.connect(request)
	EventBus.harvest_available_changed.connect(_on_harvest_available_changed)
	EventBus.ship_respawned.connect(_bind_ship)
	EventBus.cell_level_changed.connect(check_cell)
	EventBus.harvest_hit.connect(func(_n, _g, _ids, final) -> void:
		if final:
			check_scrap_felled())
	EventBus.scrap_delivered.connect(func(_v: int) -> void: check_scrap_delivered())
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: _end_lesson_after_prologue())

func _process(delta: float) -> void:
	tick_prompt(delta)
	if _lesson == Lesson.IDLE or _lesson == Lesson.DONE or not is_inside_tree():
		return
	if not is_instance_valid(_ship):
		_ship = get_tree().get_first_node_in_group("ship") as Ship
	var carrying := is_instance_valid(_ship) and _ship.freight is ScrapBlock
	var block_out := carrying or get_tree().get_nodes_in_group("freight").any(
		func(n: Node) -> bool: return n is ScrapBlock and not n.is_queued_for_deletion())
	check_lesson(carrying, block_out, delta)

## Queues a conversation. Show-once conversations already seen are dropped, and so is
## everything while UNIT-7 is still off.
## Tips go on air the moment they're triggered, even mid-flight: RadioPanel keeps a
## held or mashed SPACE from dismissing a line that just appeared.
func request(conv: RadioConversation) -> RadioQueue.Result:
	if conv != null and conv.lines.any(func(l: RadioLine) -> bool: return not l.is_robot()):
		return _request_voices(conv)
	if conv == null or not guide_awake:
		return RadioQueue.Result.REJECTED
	if conv.once and has_seen(conv.id):
		return RadioQueue.Result.REJECTED
	return _push(conv)

func _push(conv: RadioConversation) -> RadioQueue.Result:
	var result := queue.push(conv)
	if conv.once and result in [RadioQueue.Result.STARTED, RadioQueue.Result.INTERRUPTED, RadioQueue.Result.QUEUED]:
		mark_seen(conv.id)
	if result == RadioQueue.Result.STARTED or result == RadioQueue.Result.INTERRUPTED:
		_mark_guide_met()
		_sync_pause()
		line_started.emit(queue.current_line(), queue.current)
	return result

## A conversation with crew or SHIP lines: those go through the crew channel in order,
## whether or not UNIT-7 is awake; robot lines among them go as a conversation of their own.
func _request_voices(conv: RadioConversation) -> RadioQueue.Result:
	if conv.once and has_seen(conv.id):
		return RadioQueue.Result.REJECTED
	var robot_lines: Array[RadioLine] = []
	var voice_lines: Array[RadioLine] = []
	for line in conv.lines:
		if line.is_robot():
			robot_lines.append(line)
		elif not (crew_off and line.kind == RadioLine.Kind.CREW):
			voice_lines.append(line)
	# A full channel takes none of it: nothing plays, so nothing is marked seen either
	if not crew_channel.has_room(voice_lines.size()):
		return RadioQueue.Result.REJECTED
	var started := false
	for line in voice_lines:
		if crew_channel.push(line, conv.vars) == CrewChannel.Push.STARTED:
			started = true
	if conv.once:
		mark_seen(conv.id)
	if started:
		_play_crew()
	if not robot_lines.is_empty():
		var robot := RadioConversation.make(StringName(str(conv.id) + "_robot"), robot_lines, conv.priority)
		robot.pause_game = conv.pause_game
		robot.vars = conv.vars
		request(robot)
	return RadioQueue.Result.STARTED if started else RadioQueue.Result.QUEUED

# --- The crew channel and the SHIP prompt -------------------------------------

## Queues one crew line: `callsign` (FOREMAN, DALLA, ...) says `text`. Plays while UNIT-7
## sleeps. `{key:<action>}` and `{name}` (from `vars`) fill as in any RadioLine.
func crew(callsign: String, text: String, vars: Dictionary = {}) -> void:
	if crew_off:
		return
	if crew_channel.push(RadioLine.crew_line(callsign, text), vars) == CrewChannel.Push.STARTED:
		_play_crew()

## The log is done with the crew line on air (its read time ran out): the next one plays.
func crew_advance() -> void:
	if not crew_channel.is_active():
		return
	crew_channel.advance()
	_play_crew()

## Whatever is on air now: SHIP lines at the front put up their prompt and step aside; a
## crew line goes to the log; an empty channel says so.
func _play_crew() -> void:
	while crew_channel.is_active() and crew_channel.current_line().kind == RadioLine.Kind.SHIP:
		var line := crew_channel.current_line()
		# One with an id stays until its owner clears it; the rest time out
		var timeout := 0.0 if line.prompt_id != &"" else SHIP_LINE_TIMEOUT
		ship_prompt(line.display_text(crew_channel.current_vars()), line.prompt_id, timeout)
		crew_channel.advance()
	if crew_channel.is_active():
		crew_line_started.emit(crew_channel.current_line(), crew_channel.current_vars())
	else:
		crew_ended.emit()

## Puts `text` up in the SHIP strip, replacing whatever was there: placeholders filled
## ({key:action} -> SPACE), in caps. It stays until clear_prompt(), the next prompt, or
## `timeout` seconds (0: no timeout). `id` lets the code that raised it clear only its own.
func ship_prompt(text: String, id: StringName = &"", timeout := 0.0) -> void:
	_prompt = RadioLine.fill(text).to_upper()
	_prompt_id = id
	_prompt_left = maxf(timeout, 0.0)
	ship_prompt_changed.emit(_prompt)

## Takes the SHIP prompt down. With an `id`, only when the prompt up is that one.
func clear_prompt(id: StringName = &"") -> void:
	if _prompt == "" or (id != &"" and id != _prompt_id):
		return
	_prompt = ""
	_prompt_id = &""
	_prompt_left = 0.0
	ship_prompt_changed.emit("")

## The SHIP prompt up now, as shown, or "".
func prompt_text() -> String:
	return _prompt

## The id the prompt up now was raised with.
func prompt_id() -> StringName:
	return _prompt_id

## Counts a prompt's timeout down (from _process; paused with the game).
func tick_prompt(delta: float) -> void:
	if _prompt == "" or _prompt_left <= 0.0:
		return
	_prompt_left -= delta
	if _prompt_left <= 0.0:
		clear_prompt()

## Whether the story is still in the prologue (Progress.in_prologue), when UNIT-7's
## teaching comes from the SHIP instead.
func in_prologue() -> bool:
	if prologue_probe.is_valid():
		return prologue_probe.call()
	if not is_inside_tree():
		return false
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.progress.in_prologue()

## Dismisses the current line and plays the next one, if any.
## Confirm lines only end through confirm().
func advance() -> void:
	if not queue.is_active() or queue.current_line().is_confirm():
		return
	var line := queue.advance()
	_sync_pause()
	if line:
		line_started.emit(line, queue.current)
	else:
		transmission_ended.emit()

## Accepts the current confirm line. A confirm always changes the game state, so
## the radio goes quiet (dropping anything queued) before `confirmed` fires.
func confirm() -> void:
	var line := queue.current_line()
	if line == null or not line.is_confirm():
		return
	var id := queue.current.id
	queue.clear()
	_sync_pause()
	transmission_ended.emit()
	confirmed.emit(id)

func current_line() -> RadioLine:
	return queue.current_line()

func is_active() -> bool:
	return queue.is_active()

## True while an on-air conversation holds the game paused.
func is_pausing() -> bool:
	return _pausing

## `after_key_press` delays the unpause (see _release_pause); code-driven
## changes like silence() unpause right away so a menu can re-pause after.
func _sync_pause(after_key_press: bool = true) -> void:
	var want := queue.is_active() and queue.current.pause_game
	if want == _pausing:
		return
	_pausing = want
	if not is_inside_tree():
		return
	if want:
		get_tree().paused = true
	elif after_key_press:
		_release_pause()
	else:
		_unpause()

## Unpauses once the frame of the key press that closed the transmission has passed,
## so gameplay doesn't also read that SPACE as a just-pressed action (dock, harvest).
## The last wait is for `process_frame`, so the unpause lands outside the physics step:
## unpausing from a `physics_frame` resume (or a call deferred from one) re-registers
## paused bodies with the servers mid-step, which Godot reports as a SelfList
## double-add, "p_elem->_root" (#93).
func _release_pause() -> void:
	for i in 2:
		await get_tree().physics_frame
	await get_tree().process_frame
	_unpause_unless_pausing()

func _unpause_unless_pausing() -> void:
	if not _pausing:  # unless another pausing transmission started meanwhile
		_unpause()

func _unpause() -> void:
	get_tree().paused = false

## The radio is a link to UNIT-7 at SR-7, so a transmission going on air is the player
## meeting the Guide: from the first one they hold its Record, and the Records tab is
## never empty. Marked in the Progress ledger like a named
## Gate is, which writes it through - the first transmission comes long before any dock.
func _mark_guide_met() -> void:
	if not is_inside_tree():
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.MET_AUTOMATONS, Automatons.GUIDE.record_key())

## SR-7's core has caught and the power is up (CoreHousing): UNIT-7 comes on the comms
## for the first time, and from here its tips and alarms are live. `conv` is what it says
## waking: first_wake at SR-7's core, or its own wake in the derelict (OddReturn).
func wake_guide(conv: RadioConversation = MSG_WAKE) -> void:
	guide_awake = true
	request(conv)

## UNIT-7 woke in the derelict when the storm hit (OddReturn.storm_hits, and the
## aftermath, StormAftermath): its wake at SR-7's core (MSG_WAKE) never plays now, and a
## scrap lesson the SHIP already taught in the prologue (SHIP_SCRAP_LESSON) is not taught
## again by UNIT-7 (MSG_SCRAP).
func mark_storm_seen() -> void:
	mark_seen(MSG_WAKE.id)
	if has_seen(SHIP_SCRAP_LESSON):
		mark_seen(MSG_SCRAP.id)

## One line on the cut crew channel: the pilot calling into it after the storm, and the
## slots nobody answers (RollCall.run_empty). Unlike crew() it plays with the channel cut
## (crew_off); it is the only thing that does.
func crew_dead_air(callsign: String, text: String) -> void:
	if crew_channel.push(RadioLine.crew_line(callsign, text)) == CrewChannel.Push.STARTED:
		_play_crew()

## The storm cut the crew channel (OddReturn.storm_hits): nothing gets through (crew_signal
## 0), the log and its history go quiet, and no crew line plays again (crew_off). SHIP
## prompts are left as they are.
func cut_crew() -> void:
	crew_off = true
	crew_signal = 0.0
	var crew_was := crew_channel.is_active()
	# SHIP lines queued behind crew lines go too: they belonged to the crew's conversation
	crew_channel.clear()
	if crew_was:
		crew_ended.emit()

# --- Show-once flags -----------------------------------------------------------

func has_seen(id: StringName) -> bool:
	return _seen.has(id)

func mark_seen(id: StringName) -> void:
	if id == &"" or _seen.has(id):
		return
	_seen[id] = true
	_write_seen()

func seen_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for id in _seen:
		ids.append(str(id))
	return ids

## Replaces the flags with ones loaded from a save; drops anything on air.
func load_seen(ids: PackedStringArray) -> void:
	_seen.clear()
	for id in ids:
		_seen[StringName(id)] = true
	silence()

## New game: every tip plays again.
func reset() -> void:
	_seen.clear()
	crew_off = false
	crew_signal = 1.0
	_write_seen()
	silence()

## Everything off the air: UNIT-7's panel, the crew channel and its log, the SHIP prompt,
## and the prologue's lesson back to its start (its show-once flag says whether it runs).
func silence() -> void:
	_silence_robot()
	var crew_was := crew_channel.is_active()
	crew_channel.clear()
	if crew_was:
		crew_ended.emit()
	clear_prompt()
	_lesson = Lesson.IDLE

## Into the save at `save_path`, when there is one to write to.
func _write_seen() -> void:
	if save_path != "":
		Save.save_radio_seen(seen_ids(), save_path)

func _silence_robot() -> void:
	var was_active := queue.is_active()
	queue.clear()
	_sync_pause(false)
	if was_active:
		transmission_ended.emit()

# --- Triggers ------------------------------------------------------------------

func _bind_ship() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == _ship or ship == null:
		return
	_ship = ship
	ship.drive.changed.connect(func() -> void: check_fuel(ship.drive.fuel, ship.drive.max_fuel))

func check_fuel(fuel: float, max_fuel: float) -> void:
	# A docked ship is filling up, not running dry: a relaunched clone comes up on a low
	# tank at the dock, and that is no moment for the low-fuel briefing.
	if is_instance_valid(_ship) and _ship.state_machine and _ship.state_machine.current_state is LandedState:
		return
	if max_fuel <= 0.0 or Drive.level_for(fuel, max_fuel) == Drive.Level.OK:
		return
	if guide_awake:
		request(MSG_LOW_FUEL)
	elif in_prologue() and not has_seen(SHIP_FUEL_ID):
		mark_seen(SHIP_FUEL_ID)
		ship_prompt(SHIP_FUEL, SHIP_FUEL_ID, SHIP_WARNING_TIME)

## The cell stepped down in flight: LOW warns to go and rest, RESERVE says the pilot is
## exhausted. A refill says nothing. Level values are Cell.Level's.
func check_cell(level: int) -> void:
	if not guide_awake:
		if in_prologue():
			match level:
				Cell.Level.LOW:
					ship_prompt(SHIP_CELL_LOW, &"ship_cell", SHIP_WARNING_TIME)
				Cell.Level.RESERVE:
					ship_prompt(SHIP_CELL_RESERVE, &"ship_cell", SHIP_WARNING_TIME)
		return
	match level:
		Cell.Level.LOW:
			request(MSG_SHIFT_LOW)
		Cell.Level.RESERVE:
			request(MSG_SHIFT_EMPTY)

func _on_harvest_available_changed(can_harvest: bool) -> void:
	check_scrap(can_harvest)

## The cutting tutorial: the first scrap the ship is close enough to cut. It teaches the
## whole loop, from the beam to the tow home.
## In the prologue UNIT-7 sleeps, so the SHIP teaches it instead, a prompt per step.
func check_scrap(can_harvest: bool) -> void:
	if guide_awake:
		if can_harvest:
			request(MSG_SCRAP)
		return
	if not in_prologue() or has_seen(SHIP_SCRAP_LESSON):
		return
	if can_harvest and _lesson == Lesson.IDLE:
		_lesson = Lesson.SCRAP
		ship_prompt(SHIP_SCRAP, SHIP_SCRAP_LESSON)
	elif not can_harvest and _lesson == Lesson.SCRAP:
		# Flew off before cutting: down until the next scrap comes in range
		_lesson = Lesson.IDLE
		clear_prompt(SHIP_SCRAP_LESSON)

## The last cut felled a scrap into a block (EventBus.harvest_hit, final): clamp it.
func check_scrap_felled() -> void:
	if guide_awake or not in_prologue() or has_seen(SHIP_SCRAP_LESSON):
		return
	if _lesson == Lesson.IDLE or _lesson == Lesson.SCRAP:
		_lesson = Lesson.BLOCK
		_no_block_for = 0.0
		_let_go_for = 0.0
		ship_prompt(SHIP_BLOCK, SHIP_SCRAP_LESSON)

## Keeps the lesson in step with the world (polled each frame while it runs):
## - a scrap block on the nose: tow it home; let go short of the bay for LESSON_GRACE:
##   clamp it again. The grace covers the port drawing a released block in, as the clamp
##   lets go before scrap_delivered fires (ScrapIntake.INTAKE_TIME).
## - no block anywhere for LESSON_GRACE once one was felled (lost, wrecked, left behind):
##   the lesson starts over on the next scrap in range.
## - the strip empty mid-lesson (a timed warning took its place and ran out): the step's
##   prompt goes back up.
func check_lesson(carrying_block: bool, block_out: bool, delta: float) -> void:
	if _lesson == Lesson.IDLE or _lesson == Lesson.DONE:
		return
	if _lesson == Lesson.BLOCK or _lesson == Lesson.TOW:
		_no_block_for = 0.0 if block_out else _no_block_for + delta
		if _no_block_for >= LESSON_GRACE:
			_lesson = Lesson.IDLE
			_no_block_for = 0.0
			_let_go_for = 0.0
			clear_prompt(SHIP_SCRAP_LESSON)
			return
	if _lesson == Lesson.BLOCK and carrying_block:
		_lesson = Lesson.TOW
		ship_prompt(SHIP_TOW, SHIP_SCRAP_LESSON)
	elif _lesson == Lesson.TOW:
		_let_go_for = 0.0 if carrying_block else _let_go_for + delta
		if _let_go_for >= LESSON_GRACE:
			_lesson = Lesson.BLOCK
			_let_go_for = 0.0
			ship_prompt(SHIP_BLOCK, SHIP_SCRAP_LESSON)
	if _prompt == "":
		ship_prompt(_lesson_text(), SHIP_SCRAP_LESSON)

## The prompt of the lesson's step now.
func _lesson_text() -> String:
	match _lesson:
		Lesson.SCRAP:
			return SHIP_SCRAP
		Lesson.BLOCK:
			return SHIP_BLOCK
		Lesson.TOW:
			return SHIP_TOW
	return ""

## A block went in at SR-7's cargo bay: the lesson is learned, for good.
func check_scrap_delivered() -> void:
	if _lesson == Lesson.IDLE or _lesson == Lesson.DONE:
		return
	_lesson = Lesson.DONE
	mark_seen(SHIP_SCRAP_LESSON)
	clear_prompt(SHIP_SCRAP_LESSON)

## The story left the prologue mid-lesson: UNIT-7 takes over the teaching.
func _end_lesson_after_prologue() -> void:
	if in_prologue() or _lesson == Lesson.IDLE:
		return
	_lesson = Lesson.IDLE
	clear_prompt(SHIP_SCRAP_LESSON)

## The step of the prologue's scrap lesson (Lesson).
func lesson() -> Lesson:
	return _lesson
