extends Control
class_name ChartCue

## The tutorial's one pointer at the star chart: the first thing that goes on it (in
## practice a Mount's call finding a Section, Progress.FOUND_SECTIONS) raises one line in the
## bottom-right corner, `> ON THE CHART  [M]`, typed in like the log's cue (LogCue) and held
## there, until the chart is first opened (Progress.CHART_OPENED, LogUI). Then never again.
## It sits above the log's cue when both are up.

const TEXT_SIZE := LogCue.TEXT_SIZE
const OUTLINE := LogCue.OUTLINE
const TEXT := "> ON THE CHART"
const TYPE_RATE := LogCue.TYPE_RATE

var radio: Control = null
## The crew's chatter log, in the same corner as UNIT-7's panel.
var crew_log: Control = null
var log_cue: Control = null
## The dashboard whose bottom edge the corner shares (HUD sets it), as LogCue's.
var dashboard: Control = null
var _label: RichTextLabel
var _age := -1.0  # seconds into it showing; < 0 when it is not


## Whether the cue is due: something is on the chart and the chart has never been opened.
static func due(progress: Progress) -> bool:
	return progress != null and progress.count(Progress.FOUND_SECTIONS) > 0 \
			and not progress.flagged(Progress.CHART_OPENED)


## The whole line, `[M]` named for the device in hand.
static func full_text() -> String:
	return "%s  [%s]" % [TEXT, Controls.label(&"open_map")]


func _ready() -> void:
	name = "ChartCue"
	add_to_group("chart_cue")
	# Main.clear_screen_effects: a new game, a load or a quit to the menu types it on afresh
	add_to_group("screen_effects")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	_label.add_theme_color_override("font_outline_color", Colors.SPACE_BG)
	_label.add_theme_constant_override("outline_size", OUTLINE)
	add_child(_label)
	visible = false


func clear_now() -> void:
	_age = -1.0
	visible = false


## Whether it is on screen now (for scenarios).
func is_showing() -> bool:
	return visible and _age >= 0.0


func text() -> String:
	return _label.get_parsed_text() if visible else ""


func _process(dt: float) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var log_ui := get_tree().get_first_node_in_group("log_ui") as Control
	if gs == null or not due(gs.progress) or (log_ui and log_ui.visible) or not _can_show():
		clear_now()
		return
	if _age < 0.0:
		_age = 0.0
	_age += dt
	var line := full_text()
	var shown := mini(int(_age * TYPE_RATE), line.length())
	var head := line.left(mini(shown, TEXT.length()))
	var tail := line.substr(TEXT.length(), maxi(shown - TEXT.length(), 0))
	_label.text = "[color=#%s]%s[/color][color=#%s]%s[/color]" % [
		Colors.hex(Colors.PRIMARY), head, Colors.hex(Colors.PRIMARY_DIM), tail.replace("[", "[lb]")]
	visible = true
	_place()


func _can_show() -> bool:
	var main := get_tree().get_first_node_in_group("main")
	if main and main.current_game_state != main.MainGameState.PLAYING:
		return false
	if get_tree().paused:
		return false
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	return ship != null and not ship.is_destroyed()


## Bottom right, where the log's cue goes: a gap above that cue while it is up, or above
## UNIT-7's panel.
func _place() -> void:
	var box := _label.get_combined_minimum_size()
	var bottom := get_parent_area_size().y + (dashboard.offset_bottom if dashboard else 0.0)
	if radio and radio.visible:
		bottom = radio.position.y - LogCue.GAP
	elif crew_log and crew_log.visible:
		bottom = crew_log.position.y - LogCue.GAP
	if log_cue and log_cue.visible:
		bottom = log_cue.position.y - LogCue.GAP
	_label.size = box
	size = box
	position = Vector2(get_parent_area_size().x - LogCue.RIGHT_MARGIN - box.x, bottom - box.y)
