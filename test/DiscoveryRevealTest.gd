extends GdUnitTestSuite

## DiscoveryReveal: a body's first sighting pulls the camera out to it, names it big and
## says it is on the chart, then settles back. The timeline and the framing are pure; the
## queue and Sightings' hand-off are checked on bare nodes.

var _gs: GameState


func after_test() -> void:
	Engine.time_scale = 1.0


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func _planet(planet_name: String, at: Vector2, radius: float) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.planet_name = planet_name
	planet.radius = radius
	planet.enable_orbiting = false
	add_child(planet)
	planet.global_position = at
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet


## A stand-in for the ship, for Sightings to measure from.
func _in_ship_group(at: Vector2) -> Node2D:
	var ship := auto_free(Node2D.new()) as Node2D
	ship.add_to_group("ship")
	add_child(ship)
	ship.global_position = at
	return ship


func _reveal() -> DiscoveryReveal:
	var reveal := auto_free(DiscoveryReveal.new()) as DiscoveryReveal
	add_child(reveal)
	reveal.set_process(false)
	return reveal


# --- Timeline ----------------------------------------------------------------

## On the ship before and after, all the way out through the hold, and in between on the way.
func test_the_camera_pulls_out_holds_and_comes_back() -> void:
	assert_float(DiscoveryReveal.pull(0.0)).is_equal(0.0)
	var halfway := DiscoveryReveal.pull(DiscoveryReveal.PULL_TIME * 0.5)
	assert_float(halfway).is_greater(0.0).is_less(1.0)
	assert_float(DiscoveryReveal.pull(DiscoveryReveal.PULL_TIME)).is_equal(1.0)
	assert_float(DiscoveryReveal.pull(DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME * 0.5)).is_equal(1.0)
	var returning := DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME + DiscoveryReveal.RETURN_TIME * 0.5
	assert_float(DiscoveryReveal.pull(returning)).is_greater(0.0).is_less(1.0)
	assert_float(DiscoveryReveal.pull(DiscoveryReveal.TOTAL_TIME)).is_equal(0.0)


## The pull never jumps: small steps of time are small steps of pull.
func test_the_pull_is_smooth() -> void:
	var last := 0.0
	var t := 0.0
	while t <= DiscoveryReveal.TOTAL_TIME:
		var p := DiscoveryReveal.pull(t)
		assert_float(absf(p - last)).is_less(0.05)
		last = p
		t += 1.0 / 60.0


## Up through the hold, gone by the end, fading as the camera turns for home.
func test_the_card_fades_as_the_camera_returns() -> void:
	assert_float(DiscoveryReveal.card_alpha(DiscoveryReveal.PULL_TIME)).is_equal(1.0)
	var turn := DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME
	assert_float(DiscoveryReveal.card_alpha(turn + DiscoveryReveal.FADE_TIME * 0.5)).is_equal_approx(0.5, 0.01)
	assert_float(DiscoveryReveal.card_alpha(turn + DiscoveryReveal.FADE_TIME)).is_equal_approx(0.0, 1e-4)
	assert_float(DiscoveryReveal.card_alpha(DiscoveryReveal.TOTAL_TIME)).is_equal(0.0)


## The name decodes letter by letter, each one scrambling before it settles, and reads
## true well before the card fades.
func test_the_name_decodes_into_place() -> void:
	var rng := RandomNumberGenerator.new()
	var title := "V E L D"
	assert_str(DiscoveryReveal.name_at(title, 0.0, rng)).is_empty()
	var early := DiscoveryReveal.name_at(title, DiscoveryReveal.NAME_DELAY + 0.01, rng)
	assert_int(early.length()).is_equal(1)
	assert_int(DiscoveryReveal.name_settled(DiscoveryReveal.NAME_DELAY + 0.01, title.length())).is_equal(0)
	var read_by := DiscoveryReveal.NAME_DELAY + title.length() / DiscoveryReveal.NAME_RATE + DiscoveryReveal.SCRAMBLE_TIME
	assert_float(read_by).is_less(DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME)
	assert_str(DiscoveryReveal.name_at(title, read_by, rng)).is_equal(title)


## A scrambling letter is drawn from the glyph set, and a space never scrambles.
func test_scrambling_letters_are_glyphs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var text := "A B C D E F"
	var t := DiscoveryReveal.NAME_DELAY + (text.length() - 1) / DiscoveryReveal.NAME_RATE
	var shown := DiscoveryReveal.name_at(text, t, rng)
	assert_int(shown.length()).is_equal(text.length())
	for i in shown.length():
		if text[i] == " ":
			assert_str(shown[i]).is_equal(" ")
		elif i >= DiscoveryReveal.name_settled(t, text.length()):
			assert_bool(DiscoveryReveal.SCRAMBLE_GLYPHS.contains(shown[i])).is_true()


## The scramble draws from the reveal's own RNG: a reveal never moves a gameplay roll.
func test_the_scramble_leaves_the_gameplay_rng_alone() -> void:
	var before := RNG.rng.state
	var reveal := _reveal()
	var veld := _planet("Veld", Vector2.ZERO, 100.0)
	reveal._body = veld
	var card := auto_free(RevealCard.new()) as RevealCard
	add_child(card)
	for i in 20:
		reveal._t = DiscoveryReveal.NAME_DELAY + i * DiscoveryReveal.SCRAMBLE_ROLL
		reveal._draw_card()
	assert_int(RNG.rng.state).is_equal(before)
	reveal._body = null


func test_the_chart_line_types_in_after_the_name() -> void:
	var length := DiscoveryReveal.chart_line().length()
	assert_int(DiscoveryReveal.chart_typed(DiscoveryReveal.CHART_DELAY - 0.01, length)).is_equal(0)
	assert_int(DiscoveryReveal.chart_typed(DiscoveryReveal.CHART_DELAY + 0.1, length)).is_greater(0)
	assert_int(DiscoveryReveal.chart_typed(DiscoveryReveal.TOTAL_TIME, length)).is_equal(length)
	assert_str(DiscoveryReveal.chart_line()).starts_with(DiscoveryReveal.CHART_TEXT)


## Time all but stops for the reveal and comes back after: full speed before and after,
## SLOW_SCALE through the hold, and never faster than full on the way.
func test_time_slows_for_the_reveal_and_comes_back() -> void:
	assert_float(DiscoveryReveal.time_scale(0.0)).is_equal(1.0)
	assert_float(DiscoveryReveal.time_scale(DiscoveryReveal.SLOW_IN_TIME)).is_equal_approx(DiscoveryReveal.SLOW_SCALE, 0.0001)
	assert_float(DiscoveryReveal.time_scale(DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME)).is_equal_approx(DiscoveryReveal.SLOW_SCALE, 0.0001)
	assert_float(DiscoveryReveal.time_scale(DiscoveryReveal.TOTAL_TIME)).is_equal(1.0)
	var last := 2.0
	var t := 0.0
	while t < DiscoveryReveal.PULL_TIME:
		var s := DiscoveryReveal.time_scale(t)
		assert_float(s).is_less_equal(last)
		assert_float(s).is_between(DiscoveryReveal.SLOW_SCALE - 0.0001, 1.0)
		last = s
		t += 0.05
	t = DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME
	while t < DiscoveryReveal.TOTAL_TIME:
		var s := DiscoveryReveal.time_scale(t)
		assert_float(s).is_greater_equal(last)
		last = s
		t += 0.05


## A reveal hands time back as it found it when it ends, and a menu over it runs at speed.
func test_the_reveal_hands_time_back() -> void:
	var reveal := _reveal()
	reveal._body = _planet("Roke", Vector2.ZERO, 50.0)
	Engine.time_scale = 0.5
	reveal._base_time_scale = Engine.time_scale
	reveal._t = DiscoveryReveal.PULL_TIME
	reveal._apply_time_scale()
	assert_float(Engine.time_scale).is_equal_approx(0.5 * DiscoveryReveal.SLOW_SCALE, 0.00001)
	reveal._notification(Node.NOTIFICATION_PAUSED)
	assert_float(Engine.time_scale).is_equal(0.5)
	reveal._notification(Node.NOTIFICATION_UNPAUSED)
	assert_float(Engine.time_scale).is_equal_approx(0.5 * DiscoveryReveal.SLOW_SCALE, 0.00001)
	reveal._finish()
	assert_float(Engine.time_scale).is_equal(0.5)


## No harvest hitstop under a reveal: it would restore its own scale over the reveal's.
func test_no_hitstop_under_a_reveal() -> void:
	var reveal := _reveal()
	reveal._body = _planet("Roke", Vector2.ZERO, 50.0)
	HarvestJuice.hitstop(get_tree(), 0.1)
	assert_bool(HarvestJuice.is_hitstopped()).is_false()
	assert_float(Engine.time_scale).is_equal(1.0)
	reveal._body = null


# --- Framing -----------------------------------------------------------------

## The wide view takes in the whole disc and the ship, with room to spare.
func test_the_framing_fits_the_body_and_the_ship() -> void:
	var view := Vector2(1280, 720)
	var ship := Vector2(0, 0)
	var body := Vector2(3000, 0)
	var radius := 2400.0
	var wide := DiscoveryReveal.framing(ship, body, radius, view, 1.2)
	var zoom: float = wide["zoom"]
	var seen := Rect2(wide["center"] - view / zoom * 0.5, view / zoom)
	assert_bool(seen.has_point(ship)).is_true()
	assert_bool(seen.encloses(Rect2(body - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))).is_true()
	assert_float(zoom).is_less(1.2)


## A body far below (Rook, shrunk) is framed on its own: its disc fills FILL_SHARE of the
## screen's short side, centred on it, wherever the ship is.
func test_a_body_far_below_fills_the_screen() -> void:
	var view := Vector2(1280, 720)
	var wide := DiscoveryReveal.framing(Vector2.ZERO, Vector2(300, 300), 140.0, view, 1.0, true)
	assert_vector(wide["center"]).is_equal(Vector2(300, 300))
	assert_float(wide["zoom"]).is_equal_approx(720.0 * DiscoveryReveal.FILL_SHARE / 280.0, 0.0001)
	assert_float(wide["zoom"]).is_greater(1.0)


## A pebble far below zooms in no further than MAX_ZOOM.
func test_the_framing_stops_at_the_max_zoom() -> void:
	var wide := DiscoveryReveal.framing(Vector2.ZERO, Vector2(10, 0), 1.0, Vector2(1280, 720), 1.2, true)
	assert_float(wide["zoom"]).is_equal(DiscoveryReveal.MAX_ZOOM)


## Out wide, a pebble right under the ship never zooms the camera in past where it was.
func test_the_wide_framing_never_zooms_in() -> void:
	var wide := DiscoveryReveal.framing(Vector2.ZERO, Vector2(10, 0), 1.0, Vector2(1280, 720), 1.2)
	assert_float(wide["zoom"]).is_equal(1.2)


## However big the body, the camera stops at MIN_ZOOM.
func test_the_framing_stops_at_the_min_zoom() -> void:
	var wide := DiscoveryReveal.framing(Vector2.ZERO, Vector2(1e7, 0), 1e7, Vector2(1280, 720), 1.2)
	assert_float(wide["zoom"]).is_equal(DiscoveryReveal.MIN_ZOOM)


func test_zoom_blends_by_ratio() -> void:
	assert_float(DiscoveryReveal.zoom_between(1.0, 0.01, 0.0)).is_equal_approx(1.0, 1e-5)
	assert_float(DiscoveryReveal.zoom_between(1.0, 0.01, 0.5)).is_equal_approx(0.1, 1e-5)
	assert_float(DiscoveryReveal.zoom_between(1.0, 0.01, 1.0)).is_equal_approx(0.01, 1e-5)


## The pan keeps pace with the pull: a big body far off (the Sun) widens the view before
## the camera slides over, so the ship is on screen every frame of the way out.
func test_the_ship_stays_in_view_all_the_way_out() -> void:
	var view := Vector2(1280, 720)
	var ship := Vector2.ZERO
	var from_zoom := 1.2
	for case in [[Vector2(12000, 0), 9000.0], [Vector2(3000, 2000), 2400.0], [Vector2(400, 0), 300.0]]:
		var wide := DiscoveryReveal.framing(ship, case[0], case[1], view, from_zoom)
		for i in 101:
			var p := i / 100.0
			var zoom := DiscoveryReveal.zoom_between(from_zoom, wide["zoom"], p)
			var center := DiscoveryReveal.center_between(ship, wide["center"], from_zoom, wide["zoom"], p)
			var seen := Rect2(center - view / zoom * 0.5, view / zoom)
			assert_bool(seen.has_point(ship)).override_failure_message(
					"ship out of view at p=%.2f for body at %s" % [p, case[0]]).is_true()
		assert_vector(DiscoveryReveal.center_between(ship, wide["center"], from_zoom, wide["zoom"], 1.0)) \
				.is_equal_approx(wide["center"], Vector2.ONE * 0.01)


## With no widening (the framing already fits), the centre still slides along with the pull.
func test_the_centre_slides_when_the_zoom_holds() -> void:
	var mid := DiscoveryReveal.center_between(Vector2.ZERO, Vector2(100, 0), 1.2, 1.2, 0.5)
	assert_vector(mid).is_equal_approx(Vector2(50, 0), Vector2.ONE * 0.01)


func test_the_kind_line_names_star_planet_and_moon() -> void:
	var sun := _planet("Sun", Vector2.ZERO, 100.0)
	sun.planet_type = Planet.PlanetType.SUN
	var roke := _planet("Roke", Vector2(1000, 0), 50.0)
	roke.parent_planet = sun
	var cairn := _planet("Cairn", Vector2(1200, 0), 10.0)
	cairn.parent_planet = roke
	assert_str(DiscoveryReveal.kind_text(sun)).is_equal("STAR")
	assert_str(DiscoveryReveal.kind_text(roke)).is_equal("PLANET")
	assert_str(DiscoveryReveal.kind_text(cairn)).is_equal("MOON OF ROKE")


# --- Queue -------------------------------------------------------------------

## Two sightings at once wait their turn, and a body is never queued twice.
func test_sightings_queue_once_each_in_order() -> void:
	var reveal := _reveal()
	var roke := _planet("Roke", Vector2.ZERO, 50.0)
	var cairn := _planet("Cairn", Vector2(200, 0), 10.0)
	reveal.queue_body(roke)
	reveal.queue_body(cairn)
	reveal.queue_body(roke)
	reveal.queue_body(null)
	assert_array(reveal.pending()).is_equal([roke, cairn])
	assert_bool(reveal.is_revealing()).is_false()


## Nothing plays without a ship out flying: the queue holds until one is.
func test_nothing_plays_without_a_ship_out_flying() -> void:
	var reveal := _reveal()
	var roke := _planet("Roke", Vector2.ZERO, 50.0)
	reveal.queue_body(roke)
	reveal._process(0.1)
	assert_bool(reveal.is_revealing()).is_false()
	assert_array(reveal.pending()).is_equal([roke])


## A body seen from a port's berth (the home planet on a new game) is no discovery; one
## seen flying, or out of a Gate, is.
func test_a_sighting_from_the_berth_is_no_discovery() -> void:
	var landed: Node = auto_free(LandedState.new())
	var flying: Node = auto_free(FlyingState.new())
	var gate: Node = auto_free(GateDockedState.new())
	assert_bool(DiscoveryReveal.at_berth(landed)).is_true()
	assert_bool(DiscoveryReveal.at_berth(flying)).is_false()
	assert_bool(DiscoveryReveal.at_berth(gate)).is_false()
	assert_bool(DiscoveryReveal.at_berth(null)).is_false()


## A new game, a load or a quit drops everything waiting.
func test_clear_now_drops_the_queue() -> void:
	var reveal := _reveal()
	reveal.queue_body(_planet("Roke", Vector2.ZERO, 50.0))
	reveal.clear_now()
	assert_array(reveal.pending()).is_empty()
	assert_bool(Sightings.revealing(get_tree())).is_false()


# --- Sightings ---------------------------------------------------------------

## Sightings says when a body goes on the chart (its ring reached), once, and never again.
func test_sightings_announce_a_first_sighting_once() -> void:
	var sightings := auto_free(Sightings.new()) as Sightings
	add_child(sightings)
	sightings.set_process(false)
	var near := _planet("Near", Vector2.ZERO, 50.0)
	_in_ship_group(Vector2.ZERO)
	var heard: Array[Planet] = []
	sightings.body_sighted.connect(func(p: Planet) -> void: heard.append(p))
	sightings._process(0.0)
	sightings._process(0.0)
	assert_array(heard).is_equal([near])


## While a reveal plays, Sightings looks away.
func test_sightings_look_away_during_a_reveal() -> void:
	var reveal := _reveal()
	var sightings := auto_free(Sightings.new()) as Sightings
	add_child(sightings)
	sightings.set_process(false)
	var near := _planet("Near", Vector2.ZERO, 50.0)
	_in_ship_group(Vector2.ZERO)
	reveal._body = near
	assert_bool(Sightings.revealing(get_tree())).is_true()
	sightings._process(0.0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, near.save_key())).is_false()
	reveal._body = null
	sightings._process(0.0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, near.save_key())).is_true()


func _press(key: Key, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	return event


## The view holds its time, then stays until a fresh key press, however long that takes.
func test_the_view_waits_for_a_key() -> void:
	var reveal := _reveal()
	reveal._body = _planet("Roke", Vector2.ZERO, 50.0)
	var held_at := DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME
	reveal._t = held_at - 0.05
	reveal._input(_press(KEY_X))
	assert_bool(reveal.is_waiting()).is_false()
	for i in 600:
		reveal._advance_clock(0.1)
	assert_bool(reveal.is_waiting()).override_failure_message("a press during the hold counted").is_true()
	assert_float(reveal._t).is_equal(held_at)
	# Still holding a key from before is not a press, and neither is letting it go
	reveal._input(_press(KEY_W, true))
	var let_go := _press(KEY_W)
	let_go.pressed = false
	reveal._input(let_go)
	reveal._advance_clock(0.1)
	assert_float(reveal._t).is_equal(held_at)
	reveal._input(_press(KEY_X))
	assert_bool(reveal.is_waiting()).is_false()
	reveal._advance_clock(0.1)
	assert_float(reveal._t).is_equal_approx(held_at + 0.1, 0.0001)
	reveal._finish()


## The card says what it is waiting for, only once it is.
func test_the_card_names_the_key_while_it_waits() -> void:
	var reveal := _reveal()
	var card := auto_free(RevealCard.new()) as RevealCard
	add_child(card)
	reveal._body = _planet("Roke", Vector2.ZERO, 50.0)
	reveal._t = DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME - 0.05
	reveal._draw_card()
	assert_str(card.text()).not_contains(DiscoveryReveal.CONTINUE_TEXT)
	reveal._advance_clock(0.1)
	reveal._draw_card()
	assert_str(card.text()).contains(DiscoveryReveal.CONTINUE_TEXT)
	reveal._finish()


## Dalla's welcome holds the view (linger) until it is said, and never past its limit; only
## then does it wait for a key.
func test_the_view_lingers_while_it_is_wanted() -> void:
	var held := PackedFloat64Array()
	for limit in [0.0, 5.0]:
		var reveal := _reveal()
		reveal.linger(func() -> bool: return true, limit)
		var t := DiscoveryReveal.PULL_TIME + DiscoveryReveal.HOLD_TIME - 0.05
		var steps := 0
		reveal._t = t
		while not reveal.is_waiting() and steps < 1000:
			reveal._advance_clock(0.1)
			steps += 1
		held.append(steps * 0.1)
	assert_float(held[0]).is_less(0.3)
	assert_float(held[1]).is_between(4.5, 5.5)
