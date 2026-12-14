extends GdUnitTestSuite

## The tutorial's pointer at the star chart (ChartCue): up once something is on the chart,
## gone for good once the chart has been opened (Progress.CHART_OPENED).

var _gs: GameState


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


## The Log pauses the game while it is up.
func after_test() -> void:
	get_tree().paused = false


func test_a_new_game_has_nothing_on_the_chart_to_point_at() -> void:
	assert_bool(ChartCue.due(Progress.new())).is_false()


func test_the_first_section_found_points_at_the_chart() -> void:
	var p := Progress.new()
	p.mark(Progress.FOUND_SECTIONS, Sections.SOLAR_ARRAY)
	assert_bool(ChartCue.due(p)).is_true()


func test_opening_the_chart_ends_it_for_good() -> void:
	var p := Progress.new()
	p.mark(Progress.FOUND_SECTIONS, Sections.SOLAR_ARRAY)
	p.flag(Progress.CHART_OPENED)
	assert_bool(ChartCue.due(p)).is_false()
	p.mark(Progress.FOUND_SECTIONS, Sections.FUEL_TANK)
	assert_bool(ChartCue.due(p)).override_failure_message("a second find says nothing").is_false()


func test_a_chart_opened_before_any_find_never_points() -> void:
	var p := Progress.new()
	p.flag(Progress.CHART_OPENED)
	p.mark(Progress.FOUND_SECTIONS, Sections.SOLAR_ARRAY)
	assert_bool(ChartCue.due(p)).is_false()


func test_the_chart_opened_is_kept_across_a_continue() -> void:
	var p := Progress.new()
	p.flag(Progress.CHART_OPENED)
	assert_bool(p.resumed().flagged(Progress.CHART_OPENED)).is_true()


func test_the_line_names_the_chart_key() -> void:
	assert_str(ChartCue.full_text()).is_equal("ON THE CHART\n[%s]" % Controls.label(&"open_map"))


func test_opening_the_log_on_the_chart_records_it() -> void:
	var log_ui := auto_free(load("res://ui/log/LogUI.tscn").instantiate()) as LogUI
	add_child(log_ui)
	log_ui.open_log()
	assert_bool(_gs.progress.flagged(Progress.CHART_OPENED)).override_failure_message("the ship's log is not the chart").is_false()
	log_ui.open_map()
	assert_bool(_gs.progress.flagged(Progress.CHART_OPENED)).is_true()
