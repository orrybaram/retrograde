extends GdUnitTestSuite

const Said := preload("res://test/Said.gd")

## Dalla's radio aboard the TALLOW (#291, ArtifactJam): clear, except near the artifact
## container, where it scrambles and then cuts to NO CARRIER, and stays cut with the container
## on the nose. With no container about it is clear.

var _rng := RandomNumberGenerator.new()


func after_test() -> void:
	RobotRadio.crew_signal = 1.0


func _box(at: Vector2) -> Node2D:
	var box := auto_free(Node2D.new()) as Node2D
	box.add_to_group(ArtifactJam.GROUP)
	add_child(box)
	box.global_position = at
	return box


func _ship(at: Vector2) -> Node2D:
	var ship := auto_free(Node2D.new()) as Node2D
	add_child(ship)
	ship.global_position = at
	return ship


func test_signal_falls_with_distance_to_no_carrier_beside_the_container() -> void:
	assert_float(ArtifactJam.signal_at(5000.0)).is_equal(1.0)
	assert_float(ArtifactJam.signal_at(ArtifactJam.SCRAMBLE_FROM)).is_equal(1.0)
	var last := 1.0
	for d in range(int(ArtifactJam.SCRAMBLE_FROM) - 1, -1, -20):
		var s := ArtifactJam.signal_at(float(d))
		assert_float(s).override_failure_message("never stronger nearer in (%d px)" % d).is_less_equal(last)
		last = s
	assert_float(ArtifactJam.signal_at(ArtifactJam.CUT_WITHIN)).is_equal(0.0)
	assert_float(ArtifactJam.signal_at(0.0)).is_equal(0.0)
	var text := "Still reading you clear, sprout."
	_rng.seed = 7
	assert_str(CrewChannel.garble(text, ArtifactJam.signal_at(1000.0), _rng)).is_equal(text)
	var scrambled := CrewChannel.garble(text, ArtifactJam.signal_at(ArtifactJam.CUT_WITHIN + 1.0), _rng)
	assert_str(scrambled).is_not_equal(Said.t(CrewChannel.NO_CARRIER))
	assert_int(scrambled.length()).is_equal(text.length())
	assert_str(CrewChannel.garble(text, ArtifactJam.signal_at(ArtifactJam.CUT_WITHIN - 1.0), _rng)).is_equal(Said.t(CrewChannel.NO_CARRIER))


## On the way in it is barely there: a character or two, never static.
func test_the_scramble_on_the_way_in_is_faint() -> void:
	for d in range(int(ArtifactJam.CUT_WITHIN) + 1, int(ArtifactJam.SCRAMBLE_FROM)):
		var share := CrewChannel.scramble_share(ArtifactJam.signal_at(float(d)))
		assert_float(share).override_failure_message("too loud at %d px: %f" % [d, share]) \
				.is_less_equal(ArtifactJam.MAX_SHARE + 0.0001)
	assert_float(CrewChannel.scramble_share(ArtifactJam.signal_at(ArtifactJam.CUT_WITHIN + 1.0))).is_greater(0.0)
	assert_float(ArtifactJam.MAX_SHARE).is_less_equal(0.05)


func test_with_no_container_the_channel_is_clear() -> void:
	assert_object(ArtifactJam.find(get_tree())).is_null()
	assert_float(ArtifactJam.signal_for(_ship(Vector2.ZERO))).is_equal(1.0)
	assert_float(ArtifactJam.signal_for(null)).is_equal(1.0)


func test_signal_for_the_ship_by_its_distance_to_the_container() -> void:
	_box(Vector2(500, 500))
	assert_float(ArtifactJam.signal_for(_ship(Vector2(500, 500) + Vector2(2000, 0)))).is_equal(1.0)
	assert_float(ArtifactJam.signal_for(_ship(Vector2(500, 500) + Vector2(60, 0)))).is_equal(0.0)


## Towed on the nose aboard, it stays cut wherever the ship goes.
func test_the_container_on_the_nose_keeps_it_cut() -> void:
	var box := _box(Vector2(3000, 0))
	var ship := auto_free(Freighter.new()) as Freighter
	add_child(ship)
	assert_bool(ArtifactJam.carried_by(ship)).is_false()
	ship.freight = box
	assert_bool(ArtifactJam.carried_by(ship)).is_true()
	assert_float(ArtifactJam.signal_for(ship)).is_equal(0.0)


class Freighter extends Node2D:
	var freight: Node2D = null


## The subtitles (CrewLog) don't re-roll the noise every frame the ship drifts, and faint noise
## churns slower than heavy noise, so a faint jam reads as a flicker now and then.
func test_the_log_churns_faint_noise_slowly() -> void:
	var near := ArtifactJam.signal_at(ArtifactJam.CUT_WITHIN + 1.0)
	assert_float(CrewLog.garble_period(near)).is_greater(0.5)
	assert_float(CrewLog.garble_period(0.0)).is_equal_approx(CrewLog.GARBLE_PERIOD, 0.01)
	assert_bool(CrewLog.signal_moved(ArtifactJam.signal_at(300.0), ArtifactJam.signal_at(299.0))).is_false()
	assert_bool(CrewLog.signal_moved(1.0, near)).is_true()
	assert_bool(CrewLog.signal_moved(near, 0.0)).is_true()
	assert_bool(CrewLog.signal_moved(0.5, 0.5)).is_false()
