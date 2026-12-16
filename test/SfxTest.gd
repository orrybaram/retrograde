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


func _energy(s: PackedFloat32Array, from := 0, to := -1) -> float:
	var e := 0.0
	for i in range(from, s.size() if to < 0 else mini(to, s.size())):
		e += s[i] * s[i]
	return e


func test_layers_start_at_their_offset_and_add_up() -> void:
	var a := {w = "sq", f = [440], d = 0.1, vol = 0.2}
	var b := {w = "tri", f = [220], d = 0.1, vol = 0.2, at = 0.05}
	var s := Sfx.mix({layers = [a, b]})
	var at := int(0.05 * Sfx.MIX_RATE)
	var sa := Sfx.samples(a)
	var sb := Sfx.samples(b)
	assert_int(s.size()).is_less_equal(at + sb.size())
	assert_float(s[10]).is_equal_approx(sa[10], 0.0001)
	assert_float(s[at + 10]).is_equal_approx(sa[at + 10] + sb[10], 0.0001)


func test_an_echo_repeats_quieter_after_its_delay() -> void:
	var click := {w = "sq", f = [880], d = 0.02, vol = 0.5}
	var dry := Sfx.mix({layers = [click]})
	var wet := Sfx.mix({layers = [click], echo = [0.1, 0.5, 0.5, 0.5]})
	var delay := int(0.1 * Sfx.MIX_RATE)
	assert_int(wet.size()).is_greater(delay + dry.size())
	var first := _energy(wet, delay, delay + dry.size())
	assert_float(first).is_greater(0.0)
	assert_float(first).is_less(_energy(dry))


func test_only_voices_with_a_send_feed_the_reverb() -> void:
	var thunk := {w = "tri", f = [120, 38], d = 0.1, vol = 0.5}
	var unsent := Sfx.mix({layers = [thunk], verb = [1.8, 0.86, 0.3, 1.8]})
	assert_int(unsent.size()).is_less_equal(int(0.1 * Sfx.MIX_RATE))
	thunk.send = 1.0
	var sent := Sfx.mix({layers = [thunk], verb = [1.8, 0.86, 0.3, 1.8]})
	assert_int(sent.size()).is_greater(Sfx.MIX_RATE)
	assert_float(_energy(sent, int(0.5 * Sfx.MIX_RATE))).is_greater(0.01)


## A swept lowpass opens and shuts across the note: the middle of a saw comes through brighter
## (more sample-to-sample change) than its ends.
func test_a_swept_lowpass_opens_then_shuts() -> void:
	var s := Sfx.samples({w = "saw", f = [110], d = 1.0, lp = [0.01, 0.4, 0.01], hold = 1.0, vol = 0.5})
	var third := s.size() / 3
	assert_float(_brightness(s, third, 2 * third)).is_greater(_brightness(s, 0, third) * 1.4)
	assert_float(_brightness(s, third, 2 * third)).is_greater(_brightness(s, 2 * third, s.size()) * 1.4)


func _brightness(s: PackedFloat32Array, from: int, to: int) -> float:
	var e := 0.0
	for i in range(from + 1, to):
		e += absf(s[i] - s[i - 1])
	return e


func test_a_saturated_mix_rounds_off_instead_of_clipping() -> void:
	var loud := {layers = [{w = "sin", f = [220], d = 0.2, vol = 1.0, hold = 1.0}], gain = 3.0}
	var hard := Sfx.mix(loud)
	loud.sat = true
	var soft := Sfx.mix(loud)
	var clipped := func(s: PackedFloat32Array) -> int: return Array(s).filter(func(x): return absf(x) >= 1.0).size()
	assert_int(clipped.call(hard)).is_greater(100)
	assert_int(clipped.call(soft)).is_equal(0)


func test_max_lets_a_reverb_tail_run_past_four_seconds() -> void:
	var swell := {w = "tri", f = [65], d = 2.5, vol = 0.5, hold = 0.5, send = 1.0}
	var short := Sfx.mix({layers = [swell], verb = [2.8, 0.9, 0.2, 2.0]})
	var long := Sfx.mix({layers = [swell], verb = [2.8, 0.9, 0.2, 2.0], max = 6.5})
	assert_int(short.size()).is_less_equal(4 * Sfx.MIX_RATE)
	assert_int(long.size()).is_greater(5 * Sfx.MIX_RATE)


func test_a_crossfaded_loop_is_seamless_and_keeps_its_length() -> void:
	var hum := {w = "noise", f = [900], lp = 0.035, vol = 0.3, loop = true, d = 1.0}
	var plain := Sfx.samples(hum)
	var s := Sfx.mix({layers = [hum], xf = 0.05})
	assert_int(s.size()).is_equal(int(1.0 * Sfx.MIX_RATE))
	assert_float(absf(s[s.size() - 1] - s[0])).is_less(absf(plain[plain.size() - 1] - plain[0]))


## A loop's end runs into its start with no bigger step than any inside it: a jump at the seam
## is a snap every time round (the beam, the static and the strain all had one).
func test_every_loop_runs_on_past_its_seam() -> void:
	var data: Dictionary = (load(Sfx.RECIPES_PATH) as JSON).data
	var loops := 0
	for id in data:
		var e: Dictionary = data[id]
		var s: PackedFloat32Array
		if e.has("recipe") and bool(e.recipe.get("loop", false)):
			var wav := Sfx.bake(e.recipe)
			assert_int(wav.loop_end).is_equal(wav.data.size() / 2)
			s = PackedFloat32Array()
			for i in wav.data.size() / 2:
				s.append(wav.data.decode_s16(i * 2) / 32767.0)
		elif e.has("layers") and (e.layers as Array).any(func(l): return bool(l.get("loop", false))):
			s = Sfx.mix(e)
		else:
			continue
		loops += 1
		var biggest := 0.0
		for i in range(1, s.size()):
			biggest = maxf(biggest, absf(s[i] - s[i - 1]))
		assert_float(absf(s[0] - s[s.size() - 1])).override_failure_message("%s snaps at its loop seam" % id).is_less_equal(biggest + 0.0001)
	assert_int(loops).is_greater(5)


func test_a_baked_loop_keeps_its_length() -> void:
	var wav := Sfx.bake({w = "noise", f = [5000], d = 0.4, lp = 0.08, vol = 0.25, loop = true})
	assert_int(wav.data.size() / 2).is_equal(int(0.4 * Sfx.MIX_RATE))


func test_the_sfx_bus_ends_in_a_limiter() -> void:
	var bus := AudioServer.get_bus_index(Sfx.BUS)
	var limiters := 0
	for e in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, e) is AudioEffectHardLimiter:
			limiters += 1
	assert_int(limiters).is_equal(1)


func test_a_layered_tail_is_trimmed_where_it_falls_silent() -> void:
	var s := Sfx.mix({layers = [{w = "sin", f = [440], d = 0.1, vol = 0.5}], echo = [0.2, 0.3, 0.5, 0.5]})
	assert_float(absf(s[s.size() - 1])).is_greater_equal(Sfx.SILENCE)
	assert_int(s.size()).is_less(Sfx.MIX_RATE * 3)


## A longer hold changes how long the ping rings, never its note.
func test_a_stronger_ping_rings_longer_at_the_same_pitch() -> void:
	var entry: Dictionary = (load(Sfx.RECIPES_PATH) as JSON).data.ping
	assert_bool((entry.mod as Dictionary).has("pitch")).is_false()
	var sound := Sfx._layered(entry)
	assert_int(sound.steps.size()).is_equal(Sfx.MOD_STEPS)
	assert_int(sound.steps[-1].data.size()).is_greater(sound.steps[0].data.size())


## Energy of each sound at mod 0.5 as the Layering Lab renders it (its mix(), same recipes),
## so the game plays what was picked there. The noise rolls differ (the lab's seed multiply runs
## in floating point and loses bits), so the knock, mostly a short noise burst, gets 20%.
func test_layered_sounds_match_the_layering_lab() -> void:
	var data: Dictionary = (load(Sfx.RECIPES_PATH) as JSON).data
	var lab := {ping = 892.4383, ping_charge = 190.0139, echo = 15.0425, discovery = 7322.0582, mystery = 7965.9515}
	for id in lab:
		var e := _energy(Sfx.mix(data[id]))
		var tolerance := 0.2 if id == "echo" else 0.01
		assert_float(e).override_failure_message("%s: %f, lab %f" % [id, e, lab[id]]).is_equal_approx(lab[id], lab[id] * tolerance)


## Layered sounds bake on a worker so boot doesn't wait on them, and arrive a frame after.
func test_layered_sounds_bake_off_the_main_thread_and_arrive() -> void:
	assert_bool(Sfx.has(&"mystery")).is_true()
	Sfx.wait_for_bake()
	await await_idle_frame()
	assert_bool(Sfx._sounds.has(&"mystery")).is_true()
	assert_bool(Sfx._sounds.has(&"discovery")).is_true()
	assert_bool(Sfx._sounds.has(&"ping")).is_true()


## The call for a tow plays `static`, a looping recipe, as a one-shot: it hissed on for good.
func test_a_one_shot_always_ends() -> void:
	Sfx.wait_for_bake()
	await await_idle_frame()
	for id in Sfx._sounds:
		for mod in [0.0, 0.5, 1.0]:
			assert_int(Sfx._stream(id, mod, true).loop_mode).override_failure_message("play(%s) never ends" % id) \
				.is_equal(AudioStreamWAV.LOOP_DISABLED)
	assert_int(Sfx._stream(&"static", 0.5, false).loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)  # held, it still loops


func test_headless_plays_nothing() -> void:
	# The Dummy driver never retires a playback, so nothing may start one
	Sfx.hold(&"beam", 0.5)
	assert_bool(Sfx.is_holding(&"beam")).is_false()


func test_a_ping_takes_the_hold_as_0_to_1() -> void:
	assert_float(Ship.sonar_mod(0.0)).is_equal(0.0)
	assert_float(Ship.sonar_mod(SonarPulse.CHARGE_TIME)).is_equal_approx(0.5, 0.001)
	assert_float(Ship.sonar_mod(60.0)).is_equal(1.0)


func test_the_buses_follow_the_settings() -> void:
	var sfx := AudioServer.get_bus_index(Sfx.BUS)
	var voices := AudioServer.get_bus_index(Sfx.VOICES_BUS)
	assert_float(AudioServer.get_bus_volume_db(sfx)).is_equal_approx(0.0, 0.01)
	Settings.put(&"effects", 5)
	Settings.put(&"voices", 0)
	Settings.put(&"master", 8)
	assert_float(AudioServer.get_bus_volume_db(sfx)).is_equal_approx(linear_to_db(0.5), 0.01)
	assert_bool(AudioServer.is_bus_mute(voices)).is_true()
	assert_bool(AudioServer.is_bus_mute(sfx)).is_false()
	assert_float(AudioServer.get_bus_volume_db(0)).is_equal_approx(linear_to_db(0.8), 0.01)
	Settings.reset(0)
	assert_bool(AudioServer.is_bus_mute(voices)).is_false()


func test_it_goes_quiet_while_away_only_if_asked() -> void:
	Sfx.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_bool(AudioServer.is_bus_mute(0)).is_false()  # plays on, unless asked
	Settings.put(&"away", 0)
	assert_bool(AudioServer.is_bus_mute(0)).is_true()
	Settings.reset(0)
	Sfx.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_bool(AudioServer.is_bus_mute(0)).is_false()


func test_the_crews_voices_have_their_own_bus() -> void:
	assert_str(Sfx.bus_for(&"voice_bex")).is_equal(Sfx.VOICES_BUS)
	assert_str(Sfx.bus_for(&"crew_type")).is_equal(Sfx.VOICES_BUS)
	assert_str(Sfx.bus_for(&"thrust")).is_equal(Sfx.BUS)
