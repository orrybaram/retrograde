extends GdUnitTestSuite

## Sfx (scripts/Sfx.gd): recipes from the Sound Bench bake into the streams the game plays.

## A sound id written as a string on a line that calls Sfx (`&"explode" if .. else &"cookoff"` too).
const ID := "&?\"([a-z_]+)\""


## Every id the game's scripts hand to Sfx, as {id: "res://path"}.
func _called_ids() -> Dictionary:
	var re := RegEx.create_from_string(ID)
	var ids := {}
	var dirs := ["res://entities", "res://scripts", "res://ui"]
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".gd"):
				var path := dir.path_join(file)
				for line in FileAccess.get_file_as_string(path).split("\n"):
					var at := maxi(line.find("Sfx.play"), maxi(line.find("Sfx.hold"), line.find("tick_sound")))
					if at != -1:
						var found := re.search_all(line.substr(at))
						for i in found.size():
							# The first is the id; later ones may be a condition's input action
							# (`Sfx.play("ui_select" if action == &"menu_accept" else "ui_back")`).
							var id := found[i].get_string(1)
							if i == 0 or not InputMap.has_action(id):
								ids[id] = path
	return ids


func test_every_sound_the_game_plays_has_a_recipe() -> void:
	var ids := _called_ids()
	assert_int(ids.size()).is_greater(50)
	for id in ids:
		assert_bool(Sfx.has(StringName(id))).override_failure_message("%s plays %s, which has no recipe" % [ids[id], id]).is_true()


func test_every_recipe_is_played_somewhere() -> void:
	var ids := _called_ids()
	var recipes: Dictionary = (load(Sfx.RECIPES_PATH) as JSON).data
	for id in recipes:
		assert_bool(ids.has(id)).override_failure_message("recipe %s is never played" % id).is_true()


func test_a_len_mod_stretches_the_note() -> void:
	var r := {w = "sq", f = [440], d = 0.2}
	var mod := {len = 1.0, pitch = 12}
	var short := Sfx.modulate(r, mod, 0.0)
	var long := Sfx.modulate(r, mod, 1.0)
	assert_float(short.d).is_equal_approx(0.1, 0.0001)
	assert_float(long.d).is_equal_approx(0.3, 0.0001)
	assert_float(float(long.f[0])).is_equal_approx(440.0 * sqrt(2.0), 0.01)
	assert_float(float(r.d)).is_equal(0.2)


func test_one_note_lasts_its_length() -> void:
	var s := Sfx.samples({w = "sq", f = [440], d = 0.1})
	assert_int(s.size()).is_equal(int(0.1 * Sfx.MIX_RATE))


func test_arp_and_repeats_add_notes_and_gaps() -> void:
	var note := int(0.05 * Sfx.MIX_RATE)
	var gap := int(0.02 * Sfx.MIX_RATE)
	var s := Sfx.samples({w = "tri", f = [440], d = 0.05, arp = [0, 4, 7], rep = [2, 0.02]})
	assert_int(s.size()).is_equal((note * 3 + gap) * 2)


func test_samples_stay_within_the_recipe_volume() -> void:
	for w in ["sq", "tri", "saw", "sin", "noise"]:
		var s := Sfx.samples({w = w, f = [300, 900], d = 0.2, vol = 0.4})
		var peak := 0.0
		for v in s:
			peak = maxf(peak, absf(v))
		assert_float(peak).override_failure_message("%s peaks at %f" % [w, peak]).is_less_equal(0.4001)
		assert_float(peak).is_greater(0.05)


func test_one_shots_fade_out_and_loops_do_not() -> void:
	var shot := Sfx.samples({w = "sq", f = [440], d = 0.1, vol = 0.5})
	assert_float(absf(shot[shot.size() - 1])).is_less(0.01)
	var stream := Sfx.bake({w = "sq", f = [440], d = 0.1, vol = 0.5, loop = true})
	assert_int(stream.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
	assert_int(stream.loop_end).is_equal(int(0.1 * Sfx.MIX_RATE))


func test_the_same_recipe_bakes_the_same_sound() -> void:
	var r := {w = "noise", f = [3000], d = 0.05, bits = 3}
	assert_array(Array(Sfx.samples(r))).is_equal(Array(Sfx.samples(r)))


func test_headless_plays_nothing() -> void:
	# The Dummy driver never retires a playback, so nothing may start one
	Sfx.hold(&"beam", 0.5)
	assert_bool(Sfx.is_holding(&"beam")).is_false()


func test_a_ping_sounds_lower_the_longer_it_was_held() -> void:
	assert_float(Ship.sonar_mod(0.0)).is_equal(0.0)
	assert_float(Ship.sonar_mod(SonarPulse.CHARGE_TIME)).is_equal_approx(0.5, 0.001)
	assert_float(Ship.sonar_mod(60.0)).is_equal(1.0)


const SETTINGS_FILE := "user://sfx_test_audio.cfg"


func _use_test_settings() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	Sfx.use_settings_path(SETTINGS_FILE)


func _restore_settings() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	Sfx.use_settings_path(Sfx.DEFAULT_SETTINGS_PATH)


func test_volume_starts_full_without_a_settings_file() -> void:
	_use_test_settings()
	assert_float(Sfx.volume).is_equal(1.0)
	_restore_settings()


func test_volume_steps_and_stops_at_the_ends() -> void:
	_use_test_settings()
	Sfx.set_volume(0.5)
	Sfx.step_volume(1)
	assert_float(Sfx.volume).is_equal_approx(0.6, 0.001)
	for i in 20:
		Sfx.step_volume(-1)
	assert_float(Sfx.volume).is_equal(0.0)
	assert_bool(AudioServer.is_bus_mute(AudioServer.get_bus_index(Sfx.BUS))).is_true()
	Sfx.step_volume(1)
	assert_bool(AudioServer.is_bus_mute(AudioServer.get_bus_index(Sfx.BUS))).is_false()
	_restore_settings()


func test_volume_is_remembered() -> void:
	_use_test_settings()
	Sfx.set_volume(0.3)
	Sfx.set_volume(1.0, false)
	Sfx.load_settings()
	assert_float(Sfx.volume).is_equal_approx(0.3, 0.001)
	_restore_settings()


func test_pause_menu_shows_the_level() -> void:
	_use_test_settings()
	Sfx.set_volume(0.6)
	assert_str(PauseMenu.volume_label()).is_equal("SOUND  < 60% >")
	Sfx.set_volume(0.0)
	assert_str(PauseMenu.volume_label()).is_equal("SOUND  < OFF >")
	_restore_settings()
