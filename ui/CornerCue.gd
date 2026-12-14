extends Control
class_name CornerCue

## A cue in the bottom-right corner: a few words over a key (KeyPrompt), typed in. What the
## log's (LogCue) and the star chart's (ChartCue) share: where they sit and when there is
## anyone to read them. Each says for itself what raises it and how long it stays.

const TYPE_RATE := BootChecklist.TYPE_RATE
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
var _age := -1.0  # seconds into the cue showing now; < 0 when none is


func _ready() -> void:
	# Main.clear_screen_effects: a new game, a load or a quit to the menu clears it
	add_to_group("screen_effects")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt = KeyPrompt.new(Control.SIZE_SHRINK_END)
	add_child(_prompt)
	visible = false


func clear_now() -> void:
	_age = -1.0
	visible = false


func text() -> String:
	return _prompt.text() if visible else ""


## A game on and not paused, with a live ship in it.
func _can_show() -> bool:
	if not Gameplay.is_playing(self):
		return false
	if get_tree().paused:
		return false
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and not ship.is_destroyed()


## `line` as far as it is typed by now, in its place.
func _show(line: String) -> void:
	visible = true
	_prompt.set_text(line)
	_prompt.type(int(_age * TYPE_RATE))
	_place()


func _place() -> void:
	var box := _prompt.get_combined_minimum_size()
	_prompt.size = box
	size = box
	position = Vector2(get_parent_area_size().x - RIGHT_MARGIN - box.x, _bottom() - box.y)


## Where its bottom edge goes: on the dashboard's, or a gap above UNIT-7's panel. Read off the
## dashboard's offsets, not its position, which HudGlitch shakes.
func _bottom() -> float:
	if radio and radio.visible:
		return radio.position.y - GAP
	if crew_log and crew_log.visible:
		return crew_log.position.y - GAP
	return get_parent_area_size().y + (dashboard.offset_bottom if dashboard else 0.0)
