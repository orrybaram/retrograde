extends GdUnitTestSuite

## Where the corner's two cues sit (LogCue, ChartCue): on the dashboard's bottom edge, above
## UNIT-7's panel or the crew's log while one is up, and the chart's above the log's.

const GAP := 10.0

var _log_cue: LogCue
var _chart_cue: ChartCue
var _dashboard: Control
var _radio: Control
var _crew_log: Control


func before_test() -> void:
	_dashboard = _panel(0.0)
	_dashboard.offset_bottom = -24.0
	_radio = _panel(400.0)
	_crew_log = _panel(300.0)
	_log_cue = auto_free(LogCue.new()) as LogCue
	_chart_cue = auto_free(ChartCue.new()) as ChartCue
	for cue: Control in [_log_cue, _chart_cue]:
		cue.set("dashboard", _dashboard)
		cue.set("radio", _radio)
		cue.set("crew_log", _crew_log)
		add_child(cue)
		cue.set_process(false)
	_chart_cue.log_cue = _log_cue
	_log_cue._prompt.set_text(LogCue.full_text())
	_chart_cue._prompt.set_text(ChartCue.full_text())


func _panel(y: float) -> Control:
	var panel := auto_free(Control.new()) as Control
	add_child(panel)
	panel.position.y = y
	panel.visible = false
	return panel


func _bottom_of(cue: Control) -> float:
	cue.call("_place")
	return cue.position.y + cue.size.y


func test_both_sit_on_the_dashboards_bottom_edge_inset_from_the_right() -> void:
	for cue: Control in [_log_cue, _chart_cue]:
		var area := cue.get_parent_area_size()
		assert_float(_bottom_of(cue)).is_equal_approx(area.y - 24.0, 0.01)
		assert_float(cue.position.x + cue.size.x).is_equal_approx(area.x - BootLog.LEFT_MARGIN, 0.01)


func test_both_move_up_for_a_panel_in_the_corner_unit_7s_first() -> void:
	for cue: Control in [_log_cue, _chart_cue]:
		_radio.visible = false
		_crew_log.visible = true
		assert_float(_bottom_of(cue)).is_equal_approx(300.0 - GAP, 0.01)
		_radio.visible = true
		assert_float(_bottom_of(cue)).is_equal_approx(400.0 - GAP, 0.01)


func test_the_charts_sits_above_the_logs_when_both_are_up() -> void:
	_log_cue.visible = true
	_bottom_of(_log_cue)
	assert_float(_bottom_of(_chart_cue)).is_equal_approx(_log_cue.position.y - GAP, 0.01)
	_radio.visible = true
	_bottom_of(_log_cue)
	assert_float(_bottom_of(_chart_cue)).is_equal_approx(_log_cue.position.y - GAP, 0.01)
