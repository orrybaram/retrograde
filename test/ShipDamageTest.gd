extends GdUnitTestSuite

## There is no hull (#205): a hit under Ship.FATAL_DAMAGE costs the Aux cell
## `amount * REPAIR_SECONDS_PER_POINT` seconds and never kills; a hit of FATAL_DAMAGE or more
## destroys the ship. Ring pieces, debris and the clamped load never kill. A hit still
## shakes, glitches and tears the screen (EventBus.ship_damaged).

var _ship: Ship
var _gs: GameState


func before_test() -> void:
	_ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(_ship)
	_gs = auto_free(GameState.new()) as GameState
	_ship.gs = _gs


## The next hit lands as if the cooldown had long run out.
func _cool() -> void:
	_ship._last_hit_time = -INF


func _spent() -> float:
	return _gs.cell.capacity - _gs.cell.left


func test_a_hit_under_the_line_costs_cell_and_does_not_kill() -> void:
	_ship.take_damage(40.0)
	assert_float(_spent()).is_equal_approx(40.0 * Ship.REPAIR_SECONDS_PER_POINT, 0.001)
	assert_bool(_ship.is_gone()).is_false()
	_cool()
	_ship.take_damage(Ship.FATAL_DAMAGE - 0.5)
	assert_float(_spent()).is_equal_approx((40.0 + Ship.FATAL_DAMAGE - 0.5) * Ship.REPAIR_SECONDS_PER_POINT, 0.001)
	assert_bool(_ship.is_gone()).is_false()


func test_a_hit_of_the_fatal_line_destroys_the_ship() -> void:
	_ship.take_damage(Ship.FATAL_DAMAGE)
	assert_bool(_ship.is_destroyed()).is_true()
	# The cell pays nothing for it: the clone is simply gone
	assert_float(_gs.cell.left).is_equal(_gs.cell.capacity)


func test_the_fatal_line_does_not_move_with_the_cell() -> void:
	_gs.cell.set_left(_gs.cell.capacity * 0.05)
	_ship.take_damage(Ship.FATAL_DAMAGE - 1.0)
	assert_bool(_ship.is_gone()).is_false()
	_cool()
	_gs.cell.refill()
	_ship.take_damage(Ship.FATAL_DAMAGE + 30.0)
	assert_bool(_ship.is_destroyed()).is_true()


func test_a_second_hit_inside_the_cooldown_is_swallowed() -> void:
	_ship.take_damage(10.0)
	_ship.take_damage(10.0)
	assert_float(_spent()).is_equal_approx(10.0 * Ship.REPAIR_SECONDS_PER_POINT, 0.5)
	# Nor a hit that can't kill, however big
	_ship.take_damage(Ship.FATAL_DAMAGE * 5.0, false)
	assert_bool(_ship.is_gone()).is_false()
	assert_float(_spent()).is_equal_approx(10.0 * Ship.REPAIR_SECONDS_PER_POINT, 0.5)
	# The cooldown runs out (on the engine clock, Time.get_ticks_msec)
	_ship._last_hit_time -= Ship.DAMAGE_COOLDOWN + 0.01
	_ship.take_damage(10.0)
	# (the cell drained a moment of free flight meanwhile)
	assert_float(_spent()).is_equal_approx(20.0 * Ship.REPAIR_SECONDS_PER_POINT, 0.5)


## A graze (debris, a ring piece, the load) just before a crash never saves the ship: a
## fatal hit isn't swallowed by the cooldown the graze started.
func test_a_fatal_hit_inside_the_cooldown_still_kills() -> void:
	_ship.take_damage(20.0, false)
	_ship.take_damage(Ship.FATAL_DAMAGE)
	assert_bool(_ship.is_gone()).is_true()


func test_a_hit_that_cannot_kill_is_capped_under_the_line() -> void:
	_ship.take_damage(Ship.FATAL_DAMAGE * 50.0, false)
	assert_bool(_ship.is_gone()).is_false()
	assert_float(_spent()).is_equal_approx(Ship.nonfatal_cap() * Ship.REPAIR_SECONDS_PER_POINT, 0.001)
	assert_float(Ship.nonfatal_cap()).is_less(Ship.FATAL_DAMAGE)


func test_a_hit_on_reserve_takes_the_reserve_and_never_kills() -> void:
	_gs.cell.empty()
	_ship.take_damage(20.0)
	assert_float(_gs.cell.reserve).is_equal_approx(Cell.RESERVE - 20.0 * Ship.REPAIR_SECONDS_PER_POINT, 0.001)
	assert_bool(_ship.is_gone()).is_false()
	# More than the reserve holds: it runs out, the ship is still there
	_cool()
	_ship.take_damage(Ship.FATAL_DAMAGE - 1.0)
	assert_float(_gs.cell.reserve).is_equal(0.0)
	assert_bool(_ship.is_gone()).is_false()


func test_no_damage_and_a_gone_ship_take_nothing() -> void:
	_ship.dev_invulnerable = true
	_ship.take_damage(50.0)
	assert_float(_spent()).is_equal(0.0)
	_ship.dev_invulnerable = false
	_ship.explode()
	_ship.take_damage(50.0)
	assert_float(_spent()).is_equal(0.0)


func test_a_hit_still_reaches_the_bus_with_its_severity() -> void:
	var heard := []
	var on_hit := func(amount: float, severity: float) -> void: heard.append([amount, severity])
	EventBus.ship_damaged.connect(on_hit)
	_ship.take_damage(25.0)
	EventBus.ship_damaged.disconnect(on_hit)
	assert_int(heard.size()).is_equal(1)
	assert_float(heard[0][0]).is_equal(25.0)
	assert_float(heard[0][1]).is_equal_approx(25.0 / Ship.FATAL_DAMAGE, 0.0001)
	assert_float(_ship.damage_shake_time).is_greater(0.0)


# --- The clamped load ---------------------------------------------------------------

func test_a_clamped_load_knock_under_400_costs_nothing() -> void:
	var rock := auto_free(RigidBody2D.new()) as RigidBody2D
	var damage := FlyingState.knock_damage(rock, FlyingState.FREIGHT_KNOCK_SPEED - 1.0,
		_ship.damage_threshold, _ship.crash_damage_multiplier, true)
	assert_float(damage).is_equal(0.0)
	# The same knock on the hull would have cost
	assert_float(FlyingState.knock_damage(rock, FlyingState.FREIGHT_KNOCK_SPEED - 1.0,
		_ship.damage_threshold, _ship.crash_damage_multiplier)).is_greater(0.0)


func test_a_clamped_load_knock_over_400_costs_half_and_never_kills() -> void:
	var rock := auto_free(RigidBody2D.new()) as RigidBody2D
	var speed := 1000.0
	var hull_damage := FlyingState.knock_damage(rock, speed, _ship.damage_threshold, _ship.crash_damage_multiplier)
	var load_damage := FlyingState.knock_damage(rock, speed, _ship.damage_threshold, _ship.crash_damage_multiplier, true)
	assert_float(load_damage).is_equal_approx(hull_damage * 0.5, 0.001)
	assert_bool(FlyingState.knock_can_kill(rock, true)).is_false()
	assert_bool(FlyingState.knock_can_kill(rock, false)).is_true()
	# A knock that would be fatal on the hull isn't through the load
	assert_float(load_damage).is_greater(Ship.FATAL_DAMAGE)
	_ship.take_damage(load_damage, FlyingState.knock_can_kill(rock, true))
	assert_bool(_ship.is_gone()).is_false()
	assert_float(_spent()).is_equal_approx(Ship.nonfatal_cap() * Ship.REPAIR_SECONDS_PER_POINT, 0.001)


# --- Debris -------------------------------------------------------------------------

func test_debris_never_kills_even_at_huge_speed() -> void:
	OrbitalNode._cached_ship = null
	var world := auto_free(Node2D.new()) as Node2D
	add_child(world)
	var debris := ResourceNodePool.get_instance("Debris1", world)
	debris.global_position = Vector2.ZERO
	_ship.linear_velocity = Vector2(100000.0, 0.0)
	debris._on_collision_area_entered(RID(), _ship, 0, 0)
	assert_bool(_ship.is_gone()).is_false()
	assert_float(_spent()).is_greater(0.0)
	assert_float(_spent()).is_less_equal(Ship.nonfatal_cap() * Ship.REPAIR_SECONDS_PER_POINT + 0.001)
	ResourceNodePool.return_instance(debris)
	OrbitalNode._cached_ship = null


# --- What a hit still does to the screen ---------------------------------------------

func test_a_hit_glitches_the_readouts() -> void:
	var glitch: HudGlitch = auto_free(HudGlitch.new())
	add_child(glitch)
	assert_float(glitch.severity()).is_equal(0.0)
	EventBus.ship_damaged.emit(20.0, 0.2)
	assert_float(glitch.severity()).is_greater(0.0)


func test_a_hit_closer_to_the_line_glitches_harder() -> void:
	var graze: HudGlitch = auto_free(HudGlitch.new())
	var wound: HudGlitch = auto_free(HudGlitch.new())
	var near: HudGlitch = auto_free(HudGlitch.new())
	add_child(graze)
	add_child(wound)
	add_child(near)
	graze._on_ship_damaged(2.0, 0.02)
	wound._on_ship_damaged(20.0, 0.2)
	near._on_ship_damaged(90.0, 0.9)
	assert_float(wound.severity()).is_greater(graze.severity())
	assert_float(near.severity()).is_greater(wound.severity())
	assert_float(near.severity()).is_less_equal(1.0)


func test_a_hit_tears_the_screen_and_nothing_else_lights_it() -> void:
	var alarm: HullAlarm = auto_free(HullAlarm.new())
	add_child(alarm)
	alarm._process(0.016)
	assert_bool(alarm.visible).is_false()
	EventBus.ship_damaged.emit(20.0, 0.2)
	alarm._process(0.016)
	assert_bool(alarm.visible).is_true()
	assert_float(alarm._hit).is_greater(0.0)
	# It bleeds off by itself: no rim left burning
	for i in 120:
		alarm._process(0.05)
	assert_bool(alarm.visible).is_false()
