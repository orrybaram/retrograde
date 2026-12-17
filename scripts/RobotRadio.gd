extends Node

signal line_started(line: RadioLine, conversation: RadioConversation)
signal transmission_ended
signal confirmed(id: StringName)
signal crew_line_started(line: RadioLine, vars: Dictionary)
signal crew_ended
const SPEAKER_NAME := Names.GUIDE

const MSG_WAKE := preload("res://entities/Robot/radio/messages/first_wake.tres")
const MSG_LOW_FUEL := preload("res://entities/Robot/radio/messages/first_low_fuel.tres")
const MSG_SCRAP := preload("res://entities/Robot/radio/messages/first_scrap.tres")
const MSG_FIRST_TRANSIT := preload("res://entities/Robot/radio/messages/first_transit.tres")
const MSG_SHIP_DESTROYED := preload("res://entities/Robot/radio/messages/ship_destroyed.tres")
const MSG_VOID_CONSUMED := preload("res://entities/Robot/radio/messages/void_consumed.tres")
const MSG_SHIFT_LOW := preload("res://entities/Robot/radio/messages/shift_low.tres")
const MSG_SHIFT_EMPTY := preload("res://entities/Robot/radio/messages/shift_empty.tres")
const MSG_TOWED := preload("res://entities/Robot/radio/messages/towed.tres")
const MSG_TOWED_NEAR := preload("res://entities/Robot/radio/messages/towed_near.tres")
const MSG_TOWED_FAR := preload("res://entities/Robot/radio/messages/towed_far.tres")
const MSG_CORE_RESTORED := preload("res://entities/Robot/radio/messages/core_restored.tres")

const SCRAP_LEARNED := &"ship_scrap_lesson"

var queue := RadioQueue.new()
var crew_channel := CrewChannel.new()
var crew_signal := 1.0:
	set(value):
		crew_signal = clampf(value, 0.0, 1.0)
var crew_off := false
var dead_air := false
var prologue_probe := Callable()
# Empty keeps it in memory, so tests never touch a save.
var save_path := ""

var guide_awake := false

var _seen: Dictionary = {}
var _ship: Ship = null
var _pausing := false

func _ready() -> void:
	EventBus.radio_message_requested.connect(request)
	EventBus.harvest_available_changed.connect(_on_harvest_available_changed)
	EventBus.ship_respawned.connect(_bind_ship)
	EventBus.cell_level_changed.connect(check_cell)
	EventBus.scrap_delivered.connect(func(_v: int) -> void: check_scrap_delivered())

static func towed_message(reach: TowReach.Reach) -> RadioConversation:
	match reach:
		TowReach.Reach.NEAR:
			return MSG_TOWED_NEAR
		TowReach.Reach.FAR:
			return MSG_TOWED_FAR
	return MSG_TOWED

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


func crew(callsign: String, text: String, vars: Dictionary = {}, pace: float = 1.0) -> void:
	if crew_off or dead_air:
		return
	if crew_channel.push(RadioLine.crew_line(callsign, text, pace), vars) == CrewChannel.Push.STARTED:
		_play_crew()

func crew_cut(callsign: String) -> void:
	crew_channel.drop_pending(callsign)
	if crew_channel.is_active() and crew_channel.current_line().callsign == callsign:
		crew_advance()

func crew_advance() -> void:
	if not crew_channel.is_active():
		return
	crew_channel.advance()
	_play_crew()

func _play_crew() -> void:
	if crew_channel.is_active():
		crew_line_started.emit(crew_channel.current_line(), crew_channel.current_vars())
	else:
		crew_ended.emit()

func in_prologue() -> bool:
	if prologue_probe.is_valid():
		return prologue_probe.call()
	if not is_inside_tree():
		return false
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.progress.in_prologue()

func advance() -> void:
	if not queue.is_active() or queue.current_line().is_confirm():
		return
	var line := queue.advance()
	_sync_pause()
	if line:
		line_started.emit(line, queue.current)
	else:
		transmission_ended.emit()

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

func is_pausing() -> bool:
	return _pausing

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

# Wait for process_frame so unpausing lands outside the physics step (avoids Godot SelfList double-add error).
func _release_pause() -> void:
	for i in 2:
		await get_tree().physics_frame
	await get_tree().process_frame
	_unpause_unless_pausing()

func _unpause_unless_pausing() -> void:
	if not _pausing:
		_unpause()

func _unpause() -> void:
	get_tree().paused = false

func _mark_guide_met() -> void:
	if not is_inside_tree():
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.MET_AUTOMATONS, Automatons.GUIDE.record_key())

func wake_guide(conv: RadioConversation = MSG_WAKE) -> void:
	guide_awake = true
	request(conv)

func mark_storm_seen() -> void:
	mark_seen(MSG_WAKE.id)
	if has_seen(SCRAP_LEARNED):
		mark_seen(MSG_SCRAP.id)

func crew_dead_air(callsign: String, text: String) -> void:
	if crew_channel.push(RadioLine.crew_line(callsign, text)) == CrewChannel.Push.STARTED:
		_play_crew()

func cut_crew() -> void:
	crew_off = true
	crew_signal = 0.0
	var crew_was := crew_channel.is_active()
	crew_channel.clear()
	if crew_was:
		crew_ended.emit()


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

func load_seen(ids: PackedStringArray) -> void:
	_seen.clear()
	for id in ids:
		_seen[StringName(id)] = true
	silence()

func reset() -> void:
	_seen.clear()
	crew_off = false
	dead_air = false
	crew_signal = 1.0
	_write_seen()
	silence()

func silence() -> void:
	_silence_robot()
	var crew_was := crew_channel.is_active()
	crew_channel.clear()
	if crew_was:
		crew_ended.emit()

func _write_seen() -> void:
	if save_path != "":
		Save.save_radio_seen(seen_ids(), save_path)

func _silence_robot() -> void:
	var was_active := queue.is_active()
	queue.clear()
	_sync_pause(false)
	if was_active:
		transmission_ended.emit()


func _bind_ship() -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == _ship or ship == null:
		return
	_ship = ship
	ship.drive.changed.connect(func() -> void: check_fuel(ship.drive.fuel, ship.drive.max_fuel))

func check_fuel(fuel: float, max_fuel: float) -> void:
	if is_instance_valid(_ship) and _ship.state_machine and _ship.state_machine.current_state is LandedState:
		return
	if max_fuel <= 0.0 or Drive.level_for(fuel, max_fuel) == Drive.Level.OK:
		return
	if guide_awake:
		request(MSG_LOW_FUEL)

func check_cell(level: int) -> void:
	match level:
		Cell.Level.LOW:
			request(MSG_SHIFT_LOW)
		Cell.Level.RESERVE:
			request(MSG_SHIFT_EMPTY)

func _on_harvest_available_changed(can_harvest: bool) -> void:
	check_scrap(can_harvest)

func check_scrap(can_harvest: bool) -> void:
	if can_harvest:
		request(MSG_SCRAP)

func check_scrap_delivered() -> void:
	if not guide_awake and in_prologue():
		mark_seen(SCRAP_LEARNED)
