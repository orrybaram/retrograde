extends GdUnitTestSuite

## The station's and the Guide's names come from Names; data files write placeholders and
## get the names on load.


func test_fill_replaces_the_placeholders_and_leaves_the_rest() -> void:
	assert_str(Names.fill("{guide} AT {station}")).is_equal("%s AT %s" % [Names.GUIDE, Names.STATION])
	assert_str(Names.fill("{planet} and {key:action}")).is_equal("{planet} and {key:action}")


func test_the_guide_loads_with_its_names_filled_in() -> void:
	var guide := load("res://entities/Robot/CheerfulGuideNPC.tres") as NPCData
	assert_str(guide.designation).is_equal(Names.GUIDE)
	assert_str(guide.station).is_equal(Names.STATION)
	assert_str(guide.npc_name).starts_with(Names.GUIDE)
	for note in guide.record_notes:
		assert_str(note).not_contains("{station}").not_contains("{guide}")


func test_the_cold_start_placard_names_the_station() -> void:
	var def := load("res://entities/procedure/sr7_core.tres") as ProcedureDef
	assert_str(def.title).starts_with(Names.STATION + " /")


func test_a_radio_line_names_the_station() -> void:
	var line := RadioLine.new()
	line.text = "into {station}'s Stores"
	assert_str(line.display_text()).is_equal("into %s's Stores" % Names.STATION)
	assert_str(line.display_text({"x": 1})).is_equal("into %s's Stores" % Names.STATION)


func test_the_core_console_is_titled_with_the_station_alone() -> void:
	var terminal := auto_free(CoreTerminal.new()) as CoreTerminal
	add_child(terminal)
	assert_str(terminal._frame.title()).is_equal(TerminalWindow.spaced_title(Names.STATION))
