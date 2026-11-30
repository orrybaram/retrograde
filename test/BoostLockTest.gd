extends GdUnitTestSuite

## The boost is held off while the manual diagnostic holds it (BootLog.BOOST_LOCK).


func after_test() -> void:
	Input.action_release(&"boost")
	ControlLock.clear()


func test_a_locked_boost_is_not_wanted() -> void:
	var ship := auto_free(Ship.new()) as Ship
	Input.action_press(&"boost")
	ControlLock.lock(BootLog.BOOST_LOCK)
	FlyingState.read_stick(ship)
	assert_bool(ship.want_boost).is_false()


func test_the_boost_comes_back_once_the_locks_clear() -> void:
	var ship := auto_free(Ship.new()) as Ship
	Input.action_press(&"boost")
	ControlLock.lock(BootLog.BOOST_LOCK)
	ControlLock.clear()
	FlyingState.read_stick(ship)
	assert_bool(ship.want_boost).is_true()
