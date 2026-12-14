extends Control
class_name LogCue

## The only thing on screen that says the ship's log (ShipLog) has a new line: LOG UPDATED
## over its key (KeyPrompt) in the bottom-right corner, typed in, held, then faded. Silent lines
## (a new game's first ones, the diagnostic's PASS) never raise it. Lines written while it
## can't be seen (the Log or a menu up) wait, and it types once it can. Opening the Log cancels it: the player is reading.

const TEXT := "LOG UPDATED"
const TYPE_RATE := BootChecklist.TYPE_RATE
const HOLD := 4.5
const FADE_TIME := 0.8
## Where it sits: the bottom-right corner, its bottom edge on the dashboard's and inset from
## the right edge as the diagnostic (BootLog) is from the left; a gap above UNIT-7's panel
## while that is up.
const RIGHT_MARGIN := BootLog.LEFT_MARGIN
const GAP := 10.0

var radio: Control = null
## The crew's chatter log, in the same corner as UNIT-7's panel.
var crew_log: Control = null
## The dashboard whose bottom edge it shares (HUD sets it).
var dashboard: Control = null
var _prompt: KeyPrompt
var _pending := false
var _age := -1.0  # seconds into the cue showing now; < 0 when none is


func _ready() -> void:
	name = "LogCue"
	add_to_group("log_cue")
	# Main.clear_screen_effects: a new game, a load or a quit to the menu clears it
	add_to_group("screen_effects")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt = KeyPrompt.new(Control.SIZE_SHRINK_END)
	add_child(_prompt)
	EventBus.ship_log_written.connect(func(_entry: Dictionary, cue: bool) -> void:
		if cue:
			_pending = true)
	visible = false


## Gone, and nothing waiting: a load starts with its log already read.
func clear_now() -> void:
	_pending = false
	_age = -1.0
	visible = false


## Whether it is on screen now, or waiting to be (for scenarios).
func is_showing() -> bool:
	return _age >= 0.0


func is_pending() -> bool:
	return _pending


func text() -> String:
	return _prompt.text() if visible else ""


## The words over the key, `[I]` named for the device in hand.
static func full_text() -> String:
	return "%s\n[%s]" % [TEXT, Controls.label(&"open_log")]


func _process(dt: float) -> void:
	var log_ui := get_tree().get_first_node_in_group("log_ui") as Control
	if log_ui and log_ui.visible:
		clear_now()  # reading it now
		return
	if not _can_show():
		visible = false
		return
	if _pending:
		_pending = false
		_age = 0.0
		Sfx.play("log_cue")
	if _age < 0.0:
		visible = false
		return
	_age += dt
	var line := full_text()
	var typed_for := KeyPrompt.length_of(line) / TYPE_RATE
	var gone_at := typed_for + HOLD + FADE_TIME
	if _age >= gone_at:
		_age = -1.0
		visible = false
		return
	visible = true
	modulate.a = clampf((gone_at - _age) / FADE_TIME, 0.0, 1.0)
	_prompt.set_text(line)
	_prompt.type(int(_age * TYPE_RATE))
	_place()


func _can_show() -> bool:
	var main := get_tree().get_first_node_in_group("main")
	if main and main.current_game_state != main.MainGameState.PLAYING:
		return false
	if get_tree().paused:
		return false
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and not ship.is_destroyed()


## Bottom right: its bottom edge on the dashboard's, or a gap above UNIT-7's panel. Read off
## the dashboard's offsets, not its position, which HudGlitch shakes.
func _place() -> void:
	var box := _prompt.get_combined_minimum_size()
	var bottom := get_parent_area_size().y + (dashboard.offset_bottom if dashboard else 0.0)
	if radio and radio.visible:
		bottom = radio.position.y - GAP
	elif crew_log and crew_log.visible:
		bottom = crew_log.position.y - GAP
	_prompt.size = box
	size = box
	position = Vector2(get_parent_area_size().x - RIGHT_MARGIN - box.x, bottom - box.y)
