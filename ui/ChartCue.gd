extends CornerCue
class_name ChartCue

## The tutorial's one pointer at the star chart: the first thing that goes on it (in
## practice a Mount's call finding a Section, Progress.FOUND_SECTIONS) raises ON THE CHART
## over its key in the bottom-right corner (CornerCue), typed in like the log's cue (LogCue) and held
## there, until the chart is first opened (Progress.CHART_OPENED, LogUI). Then never again.
## It sits above the log's cue when both are up.

const TEXT := "ON THE CHART"

var log_cue: Control = null


## Whether the cue is due: something is on the chart and the chart has never been opened.
static func due(progress: Progress) -> bool:
	return progress != null and progress.count(Progress.FOUND_SECTIONS) > 0 \
			and not progress.flagged(Progress.CHART_OPENED)


## The words over the key, `[M]` named for the device in hand.
static func full_text() -> String:
	return "%s\n[%s]" % [TEXT, Controls.label(&"open_map")]


func _ready() -> void:
	super()
	name = "ChartCue"
	add_to_group("chart_cue")


## Whether it is on screen now (for scenarios).
func is_showing() -> bool:
	return visible and _age >= 0.0


func _process(dt: float) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	var log_ui := get_tree().get_first_node_in_group("log_ui") as Control
	if gs == null or not due(gs.progress) or (log_ui and log_ui.visible) or not _can_show():
		clear_now()
		return
	if _age < 0.0:
		_age = 0.0
	_age += dt
	_show(full_text())


## A gap above the log's cue while that is up.
func _bottom() -> float:
	return log_cue.position.y - GAP if log_cue and log_cue.visible else super()
