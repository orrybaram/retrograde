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
## Two voices share it, by each line's RadioLine.Kind:
## - UNIT-7 (ROBOT): the queue above, RadioPanel with the face. Dropped while it sleeps.
## - The crew (CREW): their own channel (crew_channel), shown in the chatter log (CrewLog),
##   which plays while UNIT-7 sleeps and garbles by `crew_signal`. Queue one line with
##   crew("DALLA", "..."), or request a conversation of crew lines.
## A conversation's crew lines go through the crew channel in their order; any robot lines
## in the same conversation are requested as a robot conversation of their own.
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
## The reserve ran out and SRV-7 towed the ship home (Main.tow_home): one for each
## TowReach.Reach, in its order (towed_message).
const MSG_TOWED := preload("res://entities/Robot/radio/messages/towed.tres")
const MSG_TOWED_NEAR := preload("res://entities/Robot/radio/messages/towed_near.tres")
const MSG_TOWED_FAR := preload("res://entities/Robot/radio/messages/towed_far.tres")
## SRV-7's core caught after the storm (CoreHousing.cold_start): UNIT-7 has been awake since
## the derelict, so this, not MSG_WAKE.
const MSG_CORE_RESTORED := preload("res://entities/Robot/radio/messages/core_restored.tres")

## Marked once a block has been delivered in the prologue: UNIT-7 has no cutting lesson to
## give after it (mark_storm_seen).
const SCRAP_LEARNED := &"ship_scrap_lesson"

var queue := RadioQueue.new()
## The crew's channel: queued lines, the one on air, the log's history.
var crew_channel := CrewChannel.new()
## How well the crew channel carries, 0 (nothing) to 1 (clear). The log garbles rows by
## it (CrewChannel.garble); inside the derelict it drops with depth.
var crew_signal := 1.0:
	set(value):
		crew_signal = clampf(value, 0.0, 1.0)
## The crew channel is cut for good: the storm hit (Progress.STORM_HIT, cut_crew). Crew
## lines are dropped from then on (crew(), and a conversation's crew lines). A load sets it from the ledger; a new game clears it (reset).
var crew_off := false
## No power aboard (Main.go_dark): nothing gets in or out, so every call is dropped until it
## clears.
var dead_air := false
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
## prologue's TALLOW job (OddReturn); a load sets it from the ledger (CORE_STARTED after the
## prologue, or STORM_HIT).
var guide_awake := false

var _seen: Dictionary = {}  # StringName -> true
var _ship: Ship = null
var _pausing := false  # this radio paused the tree

func _ready() -> void:
	EventBus.radio_message_requested.connect(request)
	EventBus.harvest_available_changed.connect(_on_harvest_available_changed)
	EventBus.ship_respawned.connect(_bind_ship)
	EventBus.cell_level_changed.connect(check_cell)
	EventBus.scrap_delivered.connect(func(_v: int) -> void: check_scrap_delivered())

## UNIT-7's word on a tow from `reach` out (Main.tow_home).
static func towed_message(reach: TowReach.Reach) -> RadioConversation:
	match reach:
		TowReach.Reach.NEAR:
			return MSG_TOWED_NEAR
		TowReach.Reach.FAR:
			return MSG_TOWED_FAR
	return MSG_TOWED

## Queues a conversation. Show-once conversations already seen are dropped, and so is
## everything while UNIT-7 is still off.
## Tips go on air the moment they're triggered, even mid-flight: RadioPanel keeps a
## held or mashed SPACE from dismissing a line that just appeared.
func request(conv: RadioConversation) -> RadioQueue.Result:
	if dead_air:
		return RadioQueue.Result.REJECTED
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

## A conversation with crew lines: those go through the crew channel in order,
## whether or not UNIT-7 is awake; robot lines among them go as a conversation of their own.
func _request_voices(conv: RadioConversation) -> RadioQueue.Result:
	if conv.once and has_seen(conv.id):
		return RadioQueue.Result.REJECTED
	var robot_lines: Array[RadioLine] = []
	var voice_lines: Array[RadioLine] = []
	for line in conv.lines:
		if line.is_robot():
			robot_lines.append(line)
		elif not crew_off:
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

# --- The crew channel -------------------------------------

## Queues one crew line: `callsign` (FOREMAN, DALLA, ...) says `text`. Plays while UNIT-7
## sleeps. `{key:<action>}` and `{name}` (from `vars`) fill as in any RadioLine; `pace`
## scales how long it stays up (RadioLine.read_scale).
func crew(callsign: String, text: String, vars: Dictionary = {}, pace: float = 1.0) -> void:
	if crew_off or dead_air:
		return
	if crew_channel.push(RadioLine.crew_line(callsign, text, pace), vars) == CrewChannel.Push.STARTED:
		_play_crew()

## `callsign` breaks off: the line they are on and any waiting, because things have moved on.
func crew_cut(callsign: String) -> void:
	crew_channel.drop_pending(callsign)
	if crew_channel.is_active() and crew_channel.current_line().callsign == callsign:
		crew_advance()

## The log is done with the crew line on air (its read time ran out): the next one plays.
func crew_advance() -> void:
	if not crew_channel.is_active():
		return
	crew_channel.advance()
	_play_crew()

## Whatever is on air now goes to the log; an empty channel says so.
func _play_crew() -> void:
	if crew_channel.is_active():
		crew_line_started.emit(crew_channel.current_line(), crew_channel.current_vars())
	else:
		crew_ended.emit()

## Whether the story is still in the prologue (Progress.in_prologue).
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

## The radio is a link to UNIT-7 at SRV-7, so a transmission going on air is the player
## meeting the Guide: from the first one they hold its Record, and the Records tab is
## never empty. Marked in the Progress ledger like a named
## Gate is, which writes it through - the first transmission comes long before any dock.
func _mark_guide_met() -> void:
	if not is_inside_tree():
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.MET_AUTOMATONS, Automatons.GUIDE.record_key())

## SRV-7's core has caught and the power is up (CoreHousing): UNIT-7 comes on the comms
## for the first time, and from here its tips and alarms are live. `conv` is what it says
## waking: first_wake at SRV-7's core, or its own wake in the derelict (OddReturn).
func wake_guide(conv: RadioConversation = MSG_WAKE) -> void:
	guide_awake = true
	request(conv)

## UNIT-7 woke in the derelict when the storm hit (OddReturn.storm_hits, and the
## aftermath, StormAftermath): its wake at SRV-7's core (MSG_WAKE) never plays now, and a
## pilot who has already delivered scrap in the prologue (SCRAP_LEARNED) is not taught it
## by UNIT-7 (MSG_SCRAP).
func mark_storm_seen() -> void:
	mark_seen(MSG_WAKE.id)
	if has_seen(SCRAP_LEARNED):
		mark_seen(MSG_SCRAP.id)

## One line on the cut crew channel: the pilot calling into it after the storm, and the
## slots nobody answers (RollCall.run_empty). Unlike crew() it plays with the channel cut
## (crew_off); it is the only thing that does.
func crew_dead_air(callsign: String, text: String) -> void:
	if crew_channel.push(RadioLine.crew_line(callsign, text)) == CrewChannel.Push.STARTED:
		_play_crew()

## The storm cut the crew channel (OddReturn.storm_hits): nothing gets through (crew_signal
## 0), the log and its history go quiet, and no crew line plays again (crew_off).
func cut_crew() -> void:
	crew_off = true
	crew_signal = 0.0
	var crew_was := crew_channel.is_active()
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
	dead_air = false
	crew_signal = 1.0
	_write_seen()
	silence()

## Everything off the air: UNIT-7's panel, the crew channel and its log.
func silence() -> void:
	_silence_robot()
	var crew_was := crew_channel.is_active()
	crew_channel.clear()
	if crew_was:
		crew_ended.emit()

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
	# A docked ship is filling up, not running dry: no moment for the low-fuel briefing.
	if is_instance_valid(_ship) and _ship.state_machine and _ship.state_machine.current_state is LandedState:
		return
	if max_fuel <= 0.0 or Drive.level_for(fuel, max_fuel) == Drive.Level.OK:
		return
	if guide_awake:
		request(MSG_LOW_FUEL)

## The cell stepped down in flight: LOW warns to go and rest, RESERVE says the pilot is
## exhausted. A refill says nothing. Level values are Cell.Level's.
func check_cell(level: int) -> void:
	match level:
		Cell.Level.LOW:
			request(MSG_SHIFT_LOW)
		Cell.Level.RESERVE:
			request(MSG_SHIFT_EMPTY)

func _on_harvest_available_changed(can_harvest: bool) -> void:
	check_scrap(can_harvest)

## The cutting tutorial: the first scrap the ship is close enough to cut. It teaches the
## whole loop, from the beam to the tow home. In the prologue UNIT-7 sleeps, and Dalla does
## the teaching (CrewDays).
func check_scrap(can_harvest: bool) -> void:
	if can_harvest:
		request(MSG_SCRAP)

## A block went in at SRV-7's cargo bay: in the prologue, that is the loop learned.
func check_scrap_delivered() -> void:
	if not guide_awake and in_prologue():
		mark_seen(SCRAP_LEARNED)
