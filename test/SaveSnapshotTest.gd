extends GdUnitTestSuite

## A save read once (SaveSnapshot): what each old save's keys come back as, that a snapshot
## keeps what it read whatever is written after, and that nothing here is the player's file.
## A whole resume from one is SessionTest's.

const SAVE_FILE := "user://save_snapshot_test.cfg"


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _read(rows: Array) -> SaveSnapshot:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 3)
	for row in rows:
		cfg.set_value(row[0], row[1], row[2])
	cfg.save(SAVE_FILE)
	return SaveSnapshot.read(SAVE_FILE)


## The suite saves with no path in many places: that must never be the player's save.
func test_the_game_save_under_test_is_not_the_players() -> void:
	for pilot in range(0, Pilots.COUNT + 1):
		assert_str(Pilots.save_path(pilot)).starts_with("user://playtest/tests_")


func test_no_save_reads_as_every_default() -> void:
	var saved := SaveSnapshot.read("user://no_such_save.cfg")
	assert_bool(saved.found).is_false()
	assert_int(saved.stores()).is_equal(0)
	assert_int(saved.day()).is_equal(Calendar.FIRST_DAY)
	assert_float(saved.fuel(150.0)).is_equal(150.0)
	assert_float(saved.cell_left(900.0)).is_equal(900.0)
	assert_float(saved.cell_reserve()).is_equal(Cell.RESERVE)
	assert_array(saved.radio_seen()).is_empty()
	assert_dict(saved.ore_regrowth()).is_empty()
	assert_array(saved.cradled()).is_empty()
	assert_array(saved.freight()).is_empty()
	assert_array(saved.derelicts()).is_empty()
	assert_int(saved.old_hold_value()).is_equal(0)
	assert_str(saved.dockable_key()).is_equal("")
	assert_str(saved.aboard()).is_equal("")
	assert_object(saved.orbits()).is_null()


## A file that breaks off half way is no save at all, not half of one.
func test_a_broken_save_reads_as_none() -> void:
	var f := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	f.store_string("[stats]\nstores=40\n[wreck\nfreight=[{")
	f.close()
	var saved := SaveSnapshot.read(SAVE_FILE)
	assert_bool(saved.found).is_false()
	assert_int(saved.stores()).is_equal(0)


## Before saves said how the ship was: not flying, aboard nothing, its orbits unknown (null,
## so a load leaves the bodies be) rather than none, and no diagnostic to run again.
func test_a_save_from_before_the_ships_whereabouts_says_nothing_of_them() -> void:
	var saved := _read([])
	assert_bool(saved.found).is_true()
	assert_bool(saved.in_flight()).is_false()
	assert_str(saved.aboard()).is_equal("")
	assert_object(saved.orbits()).is_null()
	assert_bool(saved.diagnostic_owed()).is_false()
	assert_array(_read([["stats", "orbits", PackedStringArray()]]).orbits()).is_empty()


## The cell's reserve came after the cell, and both after the pilot's shift. The cell's own
## key wins over a shift left beside it.
func test_an_old_saves_shift_is_its_cell() -> void:
	var shift := _read([["shift", "left", 250.0]])
	assert_float(shift.cell_left(1200.0)).is_equal(250.0)
	assert_float(shift.cell_reserve()).is_equal(Cell.RESERVE)
	assert_float(_read([["shift", "left", 250.0], ["cell", "left", 90.0]]).cell_left(1200.0)).is_equal(90.0)


## Seconds-of-play timers read as a day; a seam under both keys keeps its days.
func test_an_old_saves_ore_timers_are_days() -> void:
	var saved := _read([["ore", "regrow", {"a": 30.0, "b": 0.0, "c": 12.0}], ["ore", "regrow_days", {"c": 3, "d": 0}]])
	assert_dict(saved.ore_regrowth()).is_equal({"a": 1, "c": 3})


## The hold and the gems adrift at wrecks, less the retired tier items and anything unreadable.
func test_an_old_saves_hold_has_a_value() -> void:
	var saved := _read([["cargo", "gem", 3], ["cargo", "scrap", 9],
		["wreck", "gems", [["crystal", 0.0, 0.0], [], "gem", ["salvage"]]]])
	assert_int(saved.old_hold_value()).is_equal(3 * GemData.value_of("gem") + GemData.value_of("crystal"))


## SRV-7's port was on a dock arm before the station was rebuilt: a save docked there finds
## the pad, as a save made on the pad does.
func test_an_old_saves_dock_arm_port_is_the_pilot_pad() -> void:
	var veld := auto_free(Planet.new()) as Planet
	veld.name = "Veld"
	veld.add_to_group("planets")
	var pad := Node2D.new()
	pad.name = "PilotPad"
	var port := Node2D.new()
	port.name = "SpacePort"
	port.add_to_group("dockable")
	pad.add_child(port)
	veld.add_child(pad)
	add_child(veld)
	await get_tree().process_frame  # its ore seams register a frame late
	for key in ["Veld/DockArm/Slide/SpacePort", "Veld/PilotPad/SpacePort"]:
		var saved := _read([["stats", "docked_at", key]])
		assert_object(Save.find_dockable_by_key(get_tree(), saved.dockable_key())).override_failure_message(key).is_same(port)


## What was read stays as it was read: the file can go on being written, or go.
func test_a_write_after_the_read_changes_nothing() -> void:
	var saved := _read([["calendar", "day", 6], ["radio", "seen", PackedStringArray(["a"])],
		["stats", "docked_at", "Veld/Rook/SpaceStation/PilotPad/SpacePort"]])
	var gs := auto_free(GameState.new()) as GameState
	gs.stores = 900
	Save.save(gs, null, SAVE_FILE)
	Save.save_radio_seen(PackedStringArray(["b"]), SAVE_FILE)
	assert_int(saved.stores()).is_equal(3)
	assert_int(saved.day()).is_equal(6)
	assert_array(Array(saved.radio_seen())).is_equal(["a"])
	assert_str(saved.dockable_key()).is_equal("Veld/Rook/SpaceStation/PilotPad/SpacePort")
	assert_int(SaveSnapshot.read(SAVE_FILE).stores()).is_equal(900)
