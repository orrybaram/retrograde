extends GdUnitTestSuite

## The first flight up to a big derelict (DerelictApproach): it starts in time to brake,
## frames the whole hull under its title card, holds, comes home, and plays once. A waypoint
## on it is done with once the ship is up to its hull.

var _gs: GameState
var _d: BigDerelict

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)
	_d = auto_free(load("res://entities/structures/BigDerelict.tscn").instantiate())
	add_child(_d)

## A point `gap` px straight off the roof of the stern hold, global, and the way to the hull from it.
func _off(gap: float) -> Vector2:
	return _d.to_global(Vector2(-250, -TallowArt.HOLD_H - gap))

func _toward(speed: float) -> Vector2:
	return Vector2.DOWN.rotated(_d.global_rotation) * speed

func _scene(speed := 300.0) -> Array:
	var holder: Node2D = auto_free(Node2D.new())
	holder.position = _off(800.0)
	add_child(holder)
	var camera := ShipCamera.new()
	camera.zoom = Vector2(1.2, 1.2)
	holder.add_child(camera)
	var a := DerelictApproach.new()
	holder.add_child(a)
	a.set_process(false)
	a.start(camera, _d, speed)
	return [a, camera]


func test_it_is_due_closing_on_the_hull_with_room_to_brake() -> void:
	assert_object(DerelictApproach.due(get_tree(), _off(790.0), _toward(300.0))).is_same(_d)
	assert_object(DerelictApproach.due(get_tree(), _off(820.0), _toward(300.0))).is_null()
	assert_object(DerelictApproach.due(get_tree(), _off(400.0), _toward(300.0))).is_null()
	assert_object(DerelictApproach.due(get_tree(), _off(790.0), _toward(-300.0))).is_null()


## Coming at either end of the long hull, not only its flank.
func test_it_is_due_off_the_stern_too() -> void:
	var at := _d.to_global(Vector2(-1260 - 790, 0))
	assert_object(DerelictApproach.due(get_tree(), at, Vector2.RIGHT.rotated(_d.global_rotation) * 300.0)).is_same(_d)
	for p: Vector2 in BigDerelict.HULL:
		assert_float(p.length()).is_less(DerelictApproach.HULL_REACH)


func test_the_shot_holds_the_panels() -> void:
	var r := DerelictApproach.frame_rect(_d, _off(300.0))
	for p in TallowArt.PANELS:
		var panel: Rect2 = p[0]
		assert_bool(r.has_point(_d.to_global(panel.position))).is_true()
		assert_bool(r.has_point(_d.to_global(panel.end))).is_true()


func test_it_plays_once_and_not_once_boarded() -> void:
	_scene()
	assert_object(DerelictApproach.due(get_tree(), _off(790.0), _toward(300.0))).is_null()
	_gs.progress = Progress.new()
	_d.mark_boarded()
	assert_object(DerelictApproach.due(get_tree(), _off(790.0), _toward(300.0))).is_null()


func test_every_speed_is_braked_short_of_the_hull() -> void:
	for speed: float in [20.0, 41.0, 60.0, 300.0, 700.0, 2000.0]:
		for gap: float in [800.0, 500.0]:
			var limit := speed
			var decel := DerelictApproach.braking(speed, gap)
			var gone := 0.0
			var t := 0.0
			while limit > DerelictApproach.DRIFT and t < 10.0:
				limit -= decel / 60.0
				gone += limit / 60.0
				t += 1.0 / 60.0
			assert_float(t).is_less_equal(DerelictApproach.BRAKE_TIME_MAX + 0.1)
			assert_float(gone).is_less(gap - DerelictApproach.BRAKED_GAP + 1.0)


func test_the_whole_hull_and_the_ship_fit() -> void:
	var at := _off(300.0)
	var r := DerelictApproach.frame_rect(_d, at)
	var z := DerelictApproach.frame_zoom(r, Vector2(1280, 720), 1.2)
	assert_float(r.size.x * z.x).is_less(1280.0)
	assert_float(r.size.y * z.y).is_less(720.0)
	assert_bool(r.grow(1.0).has_point(at)).is_true()


func test_the_camera_pulls_back_and_comes_home() -> void:
	var rig := _scene()
	var a: DerelictApproach = rig[0]
	var camera: ShipCamera = rig[1]
	a._process(DerelictApproach.OUT_TIME)
	assert_float(camera.zoom.x).is_less(0.8)
	assert_bool(a.is_playing()).is_true()
	a.brake(DerelictApproach.BRAKE_TIME_MAX)
	# It holds the shot before it turns for home
	var out := camera.zoom
	a._process(DerelictApproach.HOLD_TIME - 0.1)
	assert_vector(camera.zoom).is_equal_approx(out, Vector2(0.001, 0.001))
	a._process(0.2)
	a._process(DerelictApproach.RETURN_TIME)
	assert_bool(a.is_playing()).is_false()
	assert_vector(camera.zoom).is_equal_approx(Vector2(1.2, 1.2), Vector2(0.001, 0.001))
	assert_vector(camera.offset).is_equal_approx(Vector2.ZERO, Vector2(0.001, 0.001))


func test_a_skip_brings_the_camera_home_but_still_brakes() -> void:
	var rig := _scene(600.0)
	var a: DerelictApproach = rig[0]
	a._process(0.5)
	a.skip()
	a._process(DerelictApproach.SKIP_RETURN_TIME)
	assert_float((rig[1] as ShipCamera).zoom.x).is_equal_approx(1.2, 0.001)
	assert_bool(a.is_playing()).is_true()
	a.brake(DerelictApproach.BRAKE_TIME_MAX)
	a._process(0.01)
	assert_bool(a.is_playing()).is_false()


func test_a_tap_as_it_starts_is_not_a_skip() -> void:
	var a: DerelictApproach = _scene()[0]
	var press := InputEventAction.new()
	press.action = &"action"
	press.pressed = true
	a._input(press)
	assert_bool(a.skipped).is_false()
	a._process(DerelictApproach.SKIP_GRACE)
	a._input(press)
	assert_bool(a.skipped).is_true()


func test_the_shot_is_clear_of_the_gauges() -> void:
	var rig := _scene()
	var camera: ShipCamera = rig[1]
	(rig[0] as DerelictApproach)._process(DerelictApproach.OUT_TIME)
	var view := camera.get_viewport_rect().size
	for p: Vector2 in BigDerelict.HULL:
		var on_screen := (_d.to_global(p) - camera.global_position - camera.offset) * camera.zoom + view * 0.5
		assert_float(on_screen.x).is_greater(DerelictApproach.GAUGE_ROOM)
		assert_bool(Rect2(Vector2.ZERO, view).has_point(on_screen)).is_true()


func test_a_jump_away_ends_it() -> void:
	var rig := _scene()
	var a: DerelictApproach = rig[0]
	a.get_parent().position += Vector2(9000, 9000)
	a._process(0.1)
	assert_bool(a.is_playing()).is_false()


## The card: nothing at first, the name decoded and the line typed by the time the shot is
## held, and faded once the camera is home.
func test_the_title_card_names_it_over_the_hold() -> void:
	var card: RevealCard = auto_free(RevealCard.new())
	add_child(card)
	var rig := _scene()
	var a: DerelictApproach = rig[0]
	_d.heard = true
	a._process(0.1)
	assert_bool(card.is_showing()).is_false()
	a._process(DerelictApproach.OUT_TIME + 0.5)
	assert_bool(card.is_showing()).is_true()
	var lines := card.text().split("\n")
	assert_str(lines[0]).is_equal(Loc.t(DerelictApproach.CARD_KIND))
	assert_str(lines[1]).is_equal("M V   T A L L O W")
	assert_str(lines[2]).is_equal(Loc.t(DerelictApproach.CARD_LINE))
	_d.heard = false
	assert_str(a.card_line()).override_failure_message("found with no signal up").is_equal(Loc.t(DerelictApproach.CARD_LINE_UNHEARD))
	a.brake(DerelictApproach.BRAKE_TIME_MAX)
	a._process(DerelictApproach.HOLD_TIME)
	a._process(TitleDecode.FADE_TIME + 0.01)
	assert_bool(card.is_showing()).is_false()


func test_a_skip_takes_the_card_down() -> void:
	var card: RevealCard = auto_free(RevealCard.new())
	add_child(card)
	var a: DerelictApproach = _scene()[0]
	a._process(DerelictApproach.OUT_TIME)
	a.skip()
	a._process(DerelictApproach.SKIP_RETURN_TIME)
	assert_bool(card.is_showing()).is_false()


func test_a_waypoint_on_it_is_reached_up_at_the_hull() -> void:
	var on_it := NodeTrackingTarget.new(_d, "???", 400.0)
	var on_hull := PointTrackingTarget.new(_d.to_global(Vector2(-250, -TallowArt.HOLD_H)))
	var area := SearchAreaTrackingTarget.new(_d, Vector2(600, 300))
	for target: TrackingTarget in [on_it, on_hull, area]:
		assert_bool(DerelictApproach.reached(_d, target, _off(3000.0))).is_false()
		assert_bool(DerelictApproach.reached(_d, target, _off(700.0))).is_true()
	# A waypoint somewhere else is not this derelict's
	var elsewhere := PointTrackingTarget.new(_off(5000.0))
	assert_bool(DerelictApproach.reached(_d, elsewhere, _off(700.0))).is_false()
	assert_bool(DerelictApproach.reached(_d, NodeTrackingTarget.new(auto_free(Node2D.new())), _off(700.0))).is_false()


## Over the hold the drift settles, so the longer look doesn't carry the ship onto the hull.
func test_the_drift_settles_over_the_hold() -> void:
	var a: DerelictApproach = _scene()[0]
	a.brake(DerelictApproach.BRAKE_TIME_MAX)
	a._process(DerelictApproach.OUT_TIME)
	assert_float(a.speed_limit()).is_equal_approx(DerelictApproach.DRIFT, 0.5)
	a._process(DerelictApproach.HOLD_TIME)
	assert_float(a.speed_limit()).is_equal_approx(DerelictApproach.SETTLE, 0.01)
	assert_bool(a.is_braking()).is_false()
