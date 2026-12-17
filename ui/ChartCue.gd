extends CornerCue
class_name ChartCue

const TEXT := &"HUD_ON_THE_CHART"

var log_cue: Control = null


static func due(progress: Progress) -> bool:
	return progress != null and progress.count(Progress.FOUND_SECTIONS) > 0 \
			and not progress.flagged(Progress.CHART_OPENED)


static func full_text() -> String:
	return "%s\n[%s]" % [Loc.t(TEXT), Controls.label(&"open_map")]


func _ready() -> void:
	super()
	name = "ChartCue"
	add_to_group("chart_cue")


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


func _bottom() -> float:
	return log_cue.position.y - GAP if log_cue and log_cue.visible else super()
