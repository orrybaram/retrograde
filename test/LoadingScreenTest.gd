extends GdUnitTestSuite

## Tests for the boot terminal. The clone manifest line is a story beat, not filler,
## so it's pinned here against a tidy-up.

const SCENE := preload("res://ui/LoadingScreen.tscn")


func _screen() -> LoadingScreen:
	return auto_free(SCENE.instantiate()) as LoadingScreen


func test_boot_sequence_synchronizes_the_clone_manifest() -> void:
	assert_array(_screen()._boot_messages).contains(["Synchronizing clone manifest"])


func test_clone_manifest_hides_between_two_mundane_lines() -> void:
	var messages: Array[String] = _screen()._boot_messages
	var at := messages.find("Synchronizing clone manifest")
	# Never first and never last: it has to read as one more piece of technobabble.
	assert_int(at).is_greater(0)
	assert_int(at).is_less(messages.size() - 1)


func test_every_boot_line_is_padded_to_the_same_width() -> void:
	# The checklist is a grid: dots carry every check out to the same stamp column, and
	# the bar underneath is cut to match, so nothing ragged shows up on the boot screen.
	var screen := _screen()
	for message in screen._boot_messages:
		var row := LoadingScreen.row_text(message, "[ OK ]")
		assert_str(row).is_equal(row.to_upper())
		assert_int(row.length()).is_equal(LoadingScreen.ROW_WIDTH)
	assert_int(LoadingScreen.filled_cells(1.0)).is_equal(LoadingScreen.ROW_WIDTH)
	assert_int(LoadingScreen.filled_cells(0.0)).is_equal(0)


func test_the_checklist_runs_from_ghosted_to_stamped() -> void:
	var screen := _screen()
	add_child(screen)
	screen.show_loading()
	var last: String = screen._boot_messages[-1]
	assert_str(screen.terminal_label.text).contains(LoadingScreen.dotted(last))
	assert_str(screen.terminal_label.get_parsed_text()).not_contains("[ OK ]")
	assert_str(screen._frame.message()).is_equal(Loc.t(LoadingScreen.FOOTER))
	# Run the clock out: every check is stamped and the bar reads full.
	screen._elapsed = screen.duration
	screen._render()
	assert_str(screen.terminal_label.get_parsed_text()).contains("[ OK ]")
	assert_str(screen._percent.text).is_equal("100%")
	assert_str(screen._frame.message()).is_equal(Loc.t(LoadingScreen.READY))


func test_the_rows_never_move_while_it_animates() -> void:
	# Dots writing out and the cursor blinking keep every row, and the bar under them, where
	# they are.
	var screen := _screen()
	add_child(screen)
	screen.show_loading()
	var sizes := {}
	for step in 80:
		screen._elapsed = step * screen.duration / 60.0
		screen._render()
		sizes[screen.terminal_label.get_combined_minimum_size().y] = true
	assert_int(sizes.size()).is_equal(1)
