extends GdUnitTestSuite

## The settings store: what each row may be, that it is kept, and that the ones with a look or a
## pace change it and nothing else does at the defaults.

const FILE := "user://settings_test.cfg"


func before_test() -> void:
	_remove()
	Settings.use_path(FILE)


func after_test() -> void:
	_remove()
	Settings.use_path("")


func _remove() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))


func test_every_row_starts_at_its_default() -> void:
	for section in Settings.SECTIONS:
		for row in section["rows"]:
			assert_int(Settings.choice(row["id"])).is_equal(row["default"])
	assert_float(Settings.typing(30.0)).is_equal(30.0)
	assert_float(Settings.crew_stay()).is_equal(1.0)
	assert_float(Settings.times(&"scanlines")).is_equal(1.0)
	assert_float(Settings.share(&"shake")).is_equal(1.0)


func test_a_level_stops_at_its_ends_and_an_option_comes_round() -> void:
	Settings.step(&"master", 1)
	assert_int(Settings.choice(&"master")).is_equal(Settings.STEPS)
	for i in 20:
		Settings.step(&"master", -1)
	assert_str(Settings.shown(&"master")).is_equal("OFF")
	Settings.step(&"master", 1)
	assert_str(Settings.shown(&"master")).is_equal("10%")
	Settings.step(&"glass", -1)
	assert_str(Settings.shown(&"glass")).is_equal("FLAT")
	Settings.step(&"glass", -1)
	assert_str(Settings.shown(&"glass")).is_equal("CURVED")


func test_they_are_kept() -> void:
	Settings.put(&"shake", 3)
	Settings.put(&"text_speed", 2)
	Settings.use_path("")
	assert_int(Settings.choice(&"shake")).is_equal(Settings.STEPS)
	Settings.use_path(FILE)
	assert_int(Settings.choice(&"shake")).is_equal(3)
	assert_float(Settings.typing(30.0)).is_equal(120.0)


func test_a_file_with_nonsense_in_it_is_read_as_defaults() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "master", "loud")
	cfg.set_value("settings", "fps", 99)
	cfg.save(FILE)
	Settings.use_path(FILE)
	assert_int(Settings.choice(&"master")).is_equal(Settings.STEPS)
	assert_int(Settings.choice(&"fps")).is_equal(Settings.FPS.size() - 1)


func test_a_section_resets_alone() -> void:
	Settings.put(&"master", 2)
	Settings.put(&"shake", 0)
	Settings.reset(0)
	assert_int(Settings.choice(&"master")).is_equal(Settings.STEPS)
	assert_int(Settings.choice(&"shake")).is_equal(0)


func test_changed_is_told_once_for_a_real_change() -> void:
	var told: Array[StringName] = []
	var hear := func(id: StringName) -> void: told.append(id)
	Settings.changed.connect(hear)
	Settings.put(&"glow", 5)
	Settings.put(&"glow", 6)
	Settings.changed.disconnect(hear)
	assert_array(told).is_equal([&"glow"])


func test_the_tube_follows_it() -> void:
	var crt := auto_free((load("res://scenes/CRT.tscn") as PackedScene).instantiate()) as CRT
	add_child(crt)
	assert_float(crt.scanlines).is_equal_approx(CRT.DEFAULTS.scanlines, 0.0001)
	assert_float(crt.glow_strength).is_equal_approx(CRT.DEFAULTS.glow_strength, 0.0001)
	Settings.put(&"scanlines", 0)
	Settings.put(&"glow", 10)
	assert_float(crt.scanlines).is_equal(0.0)
	assert_float(crt.glow_strength).is_equal_approx(CRT.DEFAULTS.glow_strength * 2.0, 0.0001)


func test_text_speed_reaches_a_typewriter() -> void:
	var label := auto_free(RichTextLabel.new()) as RichTextLabel
	add_child(label)
	var typer := auto_free(Typewriter.new()) as Typewriter
	add_child(typer)
	typer.tick_sound = &""
	typer.setup(label)
	Settings.put(&"text_speed", 3)
	typer.type_text("CLEAR OF THE BERTH")
	typer._process(0.016)
	assert_bool(typer.is_typing()).is_false()
