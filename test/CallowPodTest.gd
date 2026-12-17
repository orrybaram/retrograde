extends GdUnitTestSuite

## The CALLOW's stores pod (CallowPod) and the seed drawer in it (ScrapBlock.make_seeds): in
## deep space round Veld, across it from Rook, out of sight and reach from Veld's orbit. The
## drawer slides out on the magnet alone, there is only ever one, and it is never lost. The
## first time it is on the nose earns its Record.

var _world: Node2D
var _gs: GameState


func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func after_test() -> void:
	Freight.clear_all(get_tree())
	NavSystem.track_home()


func _planet(planet_name: String, parent: Node, descent := false) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.radius = 2400.0
	planet.enable_orbiting = false
	planet.descent_enabled = descent
	parent.add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet


func _moon(planet: Planet) -> Planet:
	var moon := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	moon.name = "Rook"
	moon.radius = 200.0
	moon.orbital_distance = 20000.0
	moon.period_days = 4
	moon.initial_angle = 1.0
	planet.add_child(moon)
	for grown in moon.get_ore_deposits():
		grown.free()
	return moon


func _pod(planet: Planet, follows := NodePath()) -> CallowPod:
	var pod := auto_free(CallowPod.new()) as CallowPod
	pod.geosync_with = follows
	planet.add_child(pod)
	return pod


func _drawers() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.seeds and not block.is_queued_for_deletion():
			out.append(block)
	return out


## Everything in the world saved, cleared and put back, as a load does.
func _save_and_load() -> void:
	var rows := Freight.snapshot_all(get_tree())
	Freight.clear_all(get_tree())
	Freight.restore_all(_world, rows, _gs.progress)
	EventBus.planets_restored.emit()


func _ship() -> Ship:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	_world.add_child(ship)
	ship.global_position = Vector2(-9000, 9000)
	return ship


# --- The pod -----------------------------------------------------------------------------

func test_it_stays_across_the_planet_from_the_moon_it_follows() -> void:
	var veld := _planet("Veld", _world)
	var rook := _moon(veld)
	var pod := _pod(veld, NodePath("../Rook"))
	await get_tree().process_frame
	for day in [1, 2, 9, 30]:
		rook._orbital_motion.place_for_day(day)
		pod._orbital_motion.place_for_day(day)
		assert_float(pod.position.normalized().dot(rook.position.normalized())).is_equal_approx(-1.0, 0.0001)
		assert_float(pod.position.length()).is_equal_approx(CallowPod.DISTANCE, 0.1)


## The distances PlanetDescent gives Veld (2,400 px radius) far below, as the ship flies them.
func test_it_lies_past_velds_dust_band_and_where_a_ship_leaving_orbit_comes_up() -> void:
	var small := 2400.0 * PlanetDescent.far_scale(2400.0)
	var near := small * 3.0 / PlanetDescent.FAR_PARALLAX * PlanetDescent.PARALLAX_NEAR
	var band_end := PlanetDescent.true_distance(small * PlanetDescent.band_outer, PlanetDescent.FAR_PARALLAX, near)
	var surfaced := PlanetDescent.true_distance(
		small * (PlanetDescent.rise_from(PlanetDescent.band_outer) + PlanetDescent.RISE_SPAN), PlanetDescent.FAR_PARALLAX, near)
	assert_float(CallowPod.DISTANCE - 80.0).is_greater(band_end + 500.0)
	assert_float(CallowPod.DISTANCE - 80.0).is_greater(surfaced + 200.0)
	# And inside the Veld Gate, well within Veld's full size: a ship saved beside it loads far below
	assert_float(CallowPod.DISTANCE).is_less(2400.0 * 0.75)


func test_from_orbit_the_pod_and_drawer_are_out_of_sight_and_reach() -> void:
	var sun := _planet("Sun", _world)
	var veld := _planet("Veld", sun, true)
	var pod := _pod(veld)
	await await_idle_frame()
	await await_idle_frame()
	pod.ensure_drawer()
	var drawer := _drawers()[0]
	var descent := veld.get_node("Descent") as PlanetDescent
	var was := pod.position
	assert_bool(pod.is_solid()).is_true()

	descent._set_layer(PlanetDescent.Layer.ORBIT)
	pod._process(0.0)
	drawer._process(0.0)
	assert_float(pod.modulate.a).is_equal(0.0)
	assert_bool(pod.is_solid()).is_false()
	assert_float(pod.position.length()).is_greater(6000.0)
	assert_float(drawer.modulate.a).is_equal(0.0)
	assert_int(drawer.collision_layer).is_equal(0)
	assert_bool(drawer.answers_sweep()).is_false()
	assert_bool(drawer.echoes_on_scope()).is_false()

	descent._set_layer(PlanetDescent.Layer.FAR)
	pod._process(0.0)
	drawer._process(0.0)
	assert_vector(pod.position).is_equal_approx(was, Vector2(0.5, 0.5))
	assert_bool(pod.is_solid()).is_true()
	assert_float(drawer.modulate.a).is_equal(1.0)
	assert_int(drawer.collision_layer).is_not_equal(0)
	assert_bool(drawer.answers_sweep()).is_true()


func test_it_never_turns_solid_on_top_of_the_ship() -> void:
	var pod := _pod(_planet("Veld", _world))
	var ship := _ship()
	pod.modulate.a = 0.4
	pod._process(0.0)
	assert_bool(pod.is_solid()).is_false()
	ship.global_position = pod.global_position + Vector2(40, 0)
	pod.modulate.a = 1.0
	pod._process(0.0)
	assert_bool(pod.is_solid()).is_false()
	ship.global_position = pod.global_position + Vector2(CallowPod.CLEAR + 10.0, 0)
	pod._process(0.0)
	assert_bool(pod.is_solid()).is_true()


func test_the_home_system_has_it_round_veld_following_rook() -> void:
	var system := auto_free(load("res://scenes/HomeSystem.tscn").instantiate()) as Node
	var pod := system.get_node("Sun/Veld/CallowPod") as CallowPod
	assert_object(pod).is_not_null()
	assert_object(pod.get_node(pod.geosync_with)).is_same(system.get_node("Sun/Veld/Rook"))


func test_its_looks_never_roll_the_games_dice() -> void:
	var before := RNG.rng.state
	var pod := _pod(_planet("Veld", _world))
	EventBus.planets_restored.emit()
	pod._shell.queue_redraw()
	await get_tree().process_frame
	assert_int(RNG.rng.state).is_equal(before)


# --- The drawer in it ----------------------------------------------------------------------

func test_the_drawer_sticks_out_of_its_open_end_lug_first() -> void:
	var pod := _pod(_planet("Veld", _world))
	EventBus.planets_restored.emit()
	var found := _drawers()
	assert_int(found.size()).is_equal(1)
	var drawer := found[0]
	assert_object(drawer.lodged_in).is_same(pod)
	assert_bool(drawer.is_buried()).override_failure_message("nothing to tear it out of").is_false()
	var lug := pod.to_local(drawer.lug_global())
	assert_float(lug.x).is_greater(66.0)
	assert_float(absf(lug.y)).is_less(1.0)
	assert_vector(pod.global_transform.basis_xform_inv(drawer.lug_facing_global())).is_equal_approx(Vector2.RIGHT, Vector2(0.01, 0.01))
	# From whichever side the ship comes, that Lug is the one on offer: the rest are in the slot
	drawer.offer_lug(pod.to_global(Vector2(-200, 0)))
	assert_float(pod.to_local(drawer.lug_global()).x).is_greater(66.0)
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(1)


func test_a_new_day_takes_the_drawer_round_with_the_pod() -> void:
	var veld := _planet("Veld", _world)
	_moon(veld)
	var pod := _pod(veld, NodePath("../Rook"))
	await get_tree().process_frame
	pod.ensure_drawer()
	var drawer := _drawers()[0]
	pod._orbital_motion.place_for_day(9)
	EventBus.day_started.emit(9)
	assert_vector(drawer.global_position).is_equal_approx(pod.to_global(CallowPod.DRAWER_AT), Vector2(0.5, 0.5))
	assert_float(absf(wrapf(drawer.global_rotation - pod.global_rotation - PI, -PI, PI))).is_less(0.001)
	assert_float(absf(wrapf(pod.rotation - pod.position.angle() - CallowPod.TILT, -PI, PI))).is_less(0.001)


func test_it_answers_a_sweep_from_its_range_and_no_further() -> void:
	_pod(_planet("Veld", _world)).ensure_drawer()
	var drawer := _drawers()[0]
	assert_float(drawer.answer_clarity(ScrapBlock.SEEDS_ANSWER_RANGE - 20.0, SonarPulse.END_RADIUS)).is_greater(0.0)
	assert_float(drawer.answer_clarity(ScrapBlock.SEEDS_ANSWER_RANGE + 20.0, SonarPulse.END_RADIUS)).is_equal(0.0)


func test_lodged_it_survives_a_load_once_in_the_pod() -> void:
	var pod := _pod(_planet("Veld", _world))
	pod.ensure_drawer()
	_save_and_load()
	assert_int(_drawers().size()).is_equal(1)
	assert_object(_drawers()[0].lodged_in).is_same(pod)
	assert_vector(_drawers()[0].global_position).is_equal_approx(pod.to_global(CallowPod.DRAWER_AT), Vector2(0.5, 0.5))


func test_let_go_of_elsewhere_it_stays_there_through_a_load() -> void:
	var pod := _pod(_planet("Veld", _world))
	pod.ensure_drawer()
	var ship := _ship()
	assert_bool(ship.carry(_drawers()[0], true)).is_true()
	# carry takes a lodged piece as the magnet leaves it: no longer lodged
	_drawers()[0].lodged = false
	ship.let_go()
	var at := _drawers()[0].global_position
	_save_and_load()
	assert_int(_drawers().size()).is_equal(1)
	assert_bool(_drawers()[0].lodged).is_false()
	assert_vector(_drawers()[0].global_position).is_equal_approx(at, Vector2(1, 1))


func test_on_a_nose_or_a_wreck_no_second_one_is_put_out() -> void:
	var pod := _pod(_planet("Veld", _world))
	pod.ensure_drawer()
	var drawer := _drawers()[0]
	drawer.lodged = false
	var ship := _ship()
	assert_bool(ship.carry(drawer, true)).is_true()
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(1)
	var wreck := DerelictShip.spawn(_world, null, [] as Array[String], Vector2(-9000, 9000), Vector2.ZERO, 0.0, 0.0, 5)
	wreck.hold_freight(ship.hand_over(wreck), false)
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(1)
	assert_object(_drawers()[0].get_parent()).is_same(wreck)


## A save made before the pod was there has no drawer in it, yet SEEDS_FOUND is written the
## moment it is clamped: quit then, and the drawer is back in the pod rather than gone.
func test_found_but_in_no_save_it_is_back_in_the_pod() -> void:
	_gs.progress.flag(Progress.SEEDS_FOUND)
	_pod(_planet("Veld", _world))
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(1)
	assert_bool(_drawers()[0].lodged).is_true()


func test_once_held_it_is_never_put_out_again() -> void:
	_gs.progress.flag(Progress.SEEDS_HELD)
	_pod(_planet("Veld", _world))
	EventBus.planets_restored.emit()
	assert_int(_drawers().size()).is_equal(0)


# --- The drawer as Freight --------------------------------------------------------------------

func test_the_seed_drawer_is_freight_of_its_own_kind() -> void:
	var drawer := auto_free(ScrapBlock.make_seeds()) as ScrapBlock
	assert_int(drawer.value).is_equal(0)
	assert_str(drawer.label).is_equal("SEED DRAWER")
	assert_bool(drawer.stacks()).is_false()
	assert_bool(drawer.is_big()).is_false()
	assert_bool(drawer.artifact or drawer.junk or drawer.is_crate() or drawer.is_chunk()).is_false()
	assert_bool(ScrapIntake.takes(drawer)).override_failure_message("the bay puts it by").is_true()
	assert_vector(Freight.bounds(drawer.outline).size).is_equal(ScrapBlock.SEEDS_SIZE)


func test_its_row_brings_it_back_by_the_same_lug() -> void:
	for i in ScrapBlock.LUG_SIDES.size():
		var drawer := auto_free(ScrapBlock.make_seeds(i)) as ScrapBlock
		_world.add_child(drawer)
		var row := drawer.to_row()
		assert_bool(row["scrap_seeds"]).is_true()
		var back := Freight.from_row(_world, row) as ScrapBlock
		assert_bool(back.seeds).is_true()
		assert_str(back.label).is_equal(Loc.t(ScrapBlock.SEEDS_LABEL))
		assert_float(back.mass).is_equal_approx(ScrapBlock.SEEDS_MASS, 0.001)
		assert_float(back.answer_range).is_equal(ScrapBlock.SEEDS_ANSWER_RANGE)
		assert_vector(back.lug_position).is_equal(drawer.lug_position)
	assert_bool((auto_free(ScrapBlock.make(5, false)) as ScrapBlock).to_row().has("scrap_seeds")).is_false()


# --- Found ------------------------------------------------------------------------------------

func test_the_first_clamp_earns_the_record_and_the_logs_cue_once() -> void:
	var cues := []
	var on_log := func(entry: Dictionary, cue: bool) -> void: cues.append([entry["name"], cue])
	EventBus.ship_log_written.connect(on_log)
	var ship := _ship()
	var plain := ScrapBlock.make(10, false)
	_world.add_child(plain)
	ship.carry(plain, true)
	ship.discard_freight()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_FOUND)).is_false()

	var drawer := ScrapBlock.make_seeds()
	_world.add_child(drawer)
	var earned := func() -> bool:
		return Records.earned(_gs).any(func(r: Dictionary) -> bool: return r["key"] == Records.HAULER_STORES)
	assert_bool(earned.call()).is_false()
	ship.carry(drawer, true)
	assert_bool(_gs.progress.flagged(Progress.SEEDS_FOUND)).is_true()
	assert_bool(earned.call()).is_true()
	assert_array(cues).is_equal([[Names.HAULER_STORES, true]])
	ship.let_go()
	ship.carry(drawer, true)
	assert_int(cues.size()).override_failure_message("said once").is_equal(1)
	EventBus.ship_log_written.disconnect(on_log)


## The player puts it together alone: the Record points at nobody.
func test_the_record_never_says_who_would_want_it() -> void:
	var record: Dictionary = Records.ALL.filter(func(r: Dictionary) -> bool: return r["key"] == Records.HAULER_STORES)[0]
	var words := ("%s %s %s" % [Loc.t(record["title"]), Loc.t(record["sub"]), Loc.t(record["text"])]).to_lower()
	for hint in ["moss", "trade", "trader", "greenhouse", "sell", "swap"]:
		assert_str(words).not_contains(hint)
	assert_str(record["section"]).is_equal(Records.SHIPS)
