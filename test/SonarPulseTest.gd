extends GdUnitTestSuite

## Sonar resonance is the ship's always-on ping: hold `action` for MIN_CHARGE and one ring
## goes out when it comes up; hold it longer and the ring reaches further, in any state that isn't tied up or dead. The states
## decide via ShipState.allows_sonar().

var _ship: Ship

func before_test() -> void:
	_ship = auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(_ship)
	await get_tree().physics_frame

func after_test() -> void:
	Input.action_release("action")

## A state that refuses the ping and does nothing else, like the dock or the hold that
## lets Freight go, without needing a dock or a load to stay in.
class BusyState extends ShipState:
	func allows_sonar() -> bool:
		return false

func _enter_busy() -> void:
	var sm := _ship.state_machine
	if not sm.states.has("BusyState"):
		var busy := BusyState.new()
		busy.name = "BusyState"
		busy.entity = _ship
		sm.add_child(busy)
		sm.states["BusyState"] = busy
	sm.change_state("BusyState")

func _hold_action(held: bool) -> void:
	if held:
		Input.action_press("action")
	else:
		Input.action_release("action")
	await get_tree().physics_frame
	await get_tree().physics_frame

## The charge under way, as if it had been held for `seconds`.
func _charged(seconds := SonarPulse.MIN_CHARGE) -> void:
	_ship.sonar._held = seconds

## A whole ping: held just long enough, let go.
func _ping() -> void:
	await _hold_action(true)
	_charged()
	await _hold_action(false)

func test_a_tap_sends_nothing() -> void:
	await _tap()
	assert_bool(_ship.sonar.charging).is_false()
	assert_int(_ship.sonar.ring_count()).is_equal(0)
	assert_bool(_ship.sonar.is_recharging()).is_false()

func test_a_hold_let_go_short_of_the_minimum_sends_nothing() -> void:
	await _hold_action(true)
	_charged(SonarPulse.MIN_CHARGE * 0.8)
	assert_bool(_ship.sonar.is_charged()).is_false()
	await _hold_action(false)
	assert_int(_ship.sonar.ring_count()).is_equal(0)
	# And the next hold starts from nothing
	await _hold_action(true)
	assert_float(_ship.sonar.charge_progress()).is_less(0.5)

func test_ship_owns_a_sonar_pulse_from_the_start() -> void:
	assert_object(_ship.sonar).is_not_null()
	assert_object(_ship.get_node_or_null("SonarPulse")).is_same(_ship.sonar)
	assert_bool(_ship.sonar.charging).is_false()

func test_holding_charges_and_letting_go_sends_one_ring() -> void:
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	await _hold_action(true)
	assert_bool(_ship.sonar.charging).is_true()
	assert_int(_ship.sonar.ring_count()).is_equal(0)
	_charged()
	await _hold_action(false)
	assert_bool(_ship.sonar.charging).is_false()
	assert_int(_ship.sonar.ring_count()).is_equal(1)

func test_a_ring_leaves_the_arms_head_on_the_bus_when_let_go() -> void:
	var pings: Array[Vector2] = []
	var on_ping := func(origin: Vector2) -> void: pings.append(origin)
	EventBus.sonar_pulsed.connect(on_ping)
	_ship.global_position = Vector2(300, -120)
	await _hold_action(true)
	_charged()
	_arm()._process(0.0)
	await _hold_action(false)
	EventBus.sonar_pulsed.disconnect(on_ping)
	assert_int(pings.size()).is_equal(1)
	var out := _ship.to_global(PingArm.OUT + Vector2(0.5, 0.0))
	assert_float(pings[0].distance_to(out)).is_less(1.0)

func test_no_charge_is_worth_an_ordinary_ring() -> void:
	assert_float(SonarPulse.strength_for(0.0)).is_equal(1.0)

func test_a_longer_hold_reaches_further_without_a_ceiling() -> void:
	assert_float(SonarPulse.strength_for(SonarPulse.CHARGE_TIME)).is_equal_approx(2.0, 0.001)
	assert_float(SonarPulse.strength_for(SonarPulse.CHARGE_TIME * 10.0)).is_equal_approx(11.0, 0.001)

func test_a_stronger_ring_reaches_what_an_ordinary_one_cannot() -> void:
	var d := SonarPulse.END_RADIUS * 1.5
	assert_float(SonarPulse.time_to_reach(d)).is_equal(-1.0)
	assert_float(SonarPulse.time_to_reach(d, 2.0)).is_greater(0.0)

func test_free_states_allow_sonar_and_tied_up_states_refuse_it() -> void:
	var states: Dictionary = _ship.state_machine.states
	for free in ["FlyingState", "PlanetLandedState"]:
		assert_bool((states[free] as ShipState).allows_sonar()).override_failure_message(free).is_true()
	for busy in ["LandedState", "GateDockedState", "DestroyedState", "ConsumedState", "CarryingState",
			"HarvestingState"]:
		assert_bool((states[busy] as ShipState).allows_sonar()).override_failure_message(busy).is_false()

## `action` by a scrap in harvest range starts a cut, so the same press never also pings.
func test_a_press_that_cuts_scrap_never_also_pings() -> void:
	# Straight into the bus's registry: its signals would wake the radio's scrap tutorial,
	# which pauses the game for every test after this one
	var scrap := auto_free(ScrapNode.new()) as ScrapNode
	EventBus._harvestable_nodes[scrap] = true
	var flying := _ship.state_machine.states["FlyingState"] as ShipState
	assert_bool(flying.allows_sonar()).is_false()
	EventBus._harvestable_nodes.erase(scrap)
	assert_bool(flying.allows_sonar()).is_true()

func test_a_state_that_refuses_sonar_keeps_the_key_from_it() -> void:
	_enter_busy()
	await _hold_action(true)
	assert_bool(_ship.wants_sonar()).is_false()
	assert_bool(_ship.sonar.charging).is_false()
	await _hold_action(false)
	assert_int(_ship.sonar.ring_count()).is_equal(0)

func test_a_charge_the_key_is_taken_from_is_dropped_not_fired() -> void:
	await _hold_action(true)
	assert_bool(_ship.sonar.charging).is_true()
	_enter_busy()
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(_ship.sonar.charging).is_false()
	assert_int(_ship.sonar.ring_count()).is_equal(0)

func test_a_hold_that_was_refused_stays_ignored_until_let_go() -> void:
	# Holding through a state that refuses the ping (the hold that lets Freight go) and
	# back into flight: the rest of that hold charges nothing.
	_enter_busy()
	await _hold_action(true)
	_ship.state_machine.change_state("FlyingState")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_bool(_ship.sonar.charging).is_false()
	await _hold_action(false)
	assert_int(_ship.sonar.ring_count()).is_equal(0)
	await _hold_action(true)
	assert_bool(_ship.sonar.charging).is_true()

# --- the recharge ---

func test_a_longer_hold_draws_a_line_for_each_ring_of_charge() -> void:
	assert_int(SonarPulse.lines_for(SonarPulse.CHARGE_TIME * 0.5)).is_equal(1)
	assert_int(SonarPulse.lines_for(SonarPulse.CHARGE_TIME * 2.0)).is_equal(3)
	assert_int(SonarPulse.lines_for(SonarPulse.CHARGE_TIME * 100.0)).is_equal(SonarPulse.MAX_LINES)

# --- the arm ---

func _arm() -> PingArm:
	return _ship.ship_polygon.get_node("PingArm") as PingArm

func test_the_arm_is_all_the_way_out_just_as_the_ping_is_ready() -> void:
	var arm := _arm()
	assert_int(arm.get_index()).is_equal(0)
	assert_float(arm.extended).is_equal(0.0)
	await _hold_action(true)
	_charged(SonarPulse.MIN_CHARGE * 0.5)
	arm._process(0.0)
	assert_float(arm.extended).is_equal_approx(0.5, 0.1)
	assert_that(arm.head_color()).is_equal(Colors.HULL_LIGHT)
	_charged()
	arm._process(0.0)
	assert_float(arm.extended).is_equal(1.0)
	assert_that(arm.tip()).is_equal(PingArm.OUT)
	assert_that(arm.head_color()).is_equal(Colors.PRIMARY)

func test_the_arm_is_stowed_when_the_recharge_ends() -> void:
	await _hold_action(true)
	_charged()
	_arm()._process(0.0)
	await _hold_action(false)
	assert_float(_arm().extended).is_greater(0.5)
	await await_millis(int(SonarPulse.RECHARGE_TIME * 1000.0) + 100)
	assert_bool(_ship.sonar.is_recharging()).is_false()
	assert_float(_arm().extended).is_equal(0.0)

## A ring passes through whatever it starts inside, so the head in a wall must not send it.
func test_a_ring_leaves_the_ship_itself_when_the_head_is_in_a_wall() -> void:
	var wall: Node2D = auto_free(Node2D.new())
	add_child(wall)
	var shape := CollisionPolygon2D.new()
	shape.polygon = PackedVector2Array([Vector2(-60, 11), Vector2(60, 11), Vector2(60, 40), Vector2(-60, 40)])
	wall.add_child(shape)
	SonarSurface.attach(wall, shape, SonarSurface.Preset.ROCK)
	await get_tree().physics_frame
	_arm().extended = 1.0
	_ship.global_position = Vector2.ZERO
	_ship.rotation = 0.0
	assert_int(SonarPulse.active_surfaces(get_tree()).size()).is_equal(1)
	assert_that(_ship.sonar._sends_from()).is_equal(_ship.sonar.global_position)
	wall.position = Vector2(0, 100)
	assert_that(_ship.sonar._sends_from()).is_equal(_arm().head_at())

func test_the_arm_goes_back_when_the_charge_is_dropped() -> void:
	await _hold_action(true)
	_charged(SonarPulse.MIN_CHARGE * 0.6)
	_arm()._process(0.0)
	await _hold_action(false)
	assert_int(_ship.sonar.ring_count()).is_equal(0)
	await await_millis(int(SonarPulse.RECHARGE_TIME * 1000.0))
	assert_float(_arm().extended).is_equal(0.0)

## A listening Procedure device, right where the ship is.
class Device extends Node2D:
	func _ready() -> void:
		add_to_group("procedure_listeners")
	func procedure_point() -> Vector2:
		return global_position
	func listens() -> bool:
		return true

func _tap() -> void:
	await _hold_action(true)
	await _hold_action(false)

func test_a_press_straight_after_a_ping_does_not_charge() -> void:
	await _ping()
	assert_int(_ship.sonar.ring_count()).is_equal(1)
	assert_bool(_ship.sonar.is_recharging()).is_true()
	await _hold_action(true)
	assert_bool(_ship.sonar.charging).is_false()
	await _hold_action(false)
	assert_int(_ship.sonar.ring_count()).is_equal(1)

func test_a_key_held_through_the_recharge_starts_charging_when_it_ends() -> void:
	await _ping()
	await _hold_action(true)
	assert_bool(_ship.sonar.charging).is_false()
	await await_millis(int(SonarPulse.RECHARGE_TIME * 1000.0) + 100)
	assert_bool(_ship.sonar.is_recharging()).is_false()
	assert_bool(_ship.sonar.charging).is_true()
	_charged()
	await _hold_action(false)
	assert_int(_ship.sonar.ring_count()).is_equal(2)

func test_marks_tap_out_quickly_by_a_procedure_device() -> void:
	var device: Device = auto_free(Device.new())
	add_child(device)
	device.global_position = _ship.global_position
	assert_bool(Resonance.available_for(_ship)).is_true()
	for i in 4:
		await _tap()
	assert_bool(_ship.sonar.is_recharging()).is_false()
	assert_array(_ship.resonance.marks).is_equal([1, 1, 1, 1])
	assert_int(_ship.sonar.ring_count()).is_equal(4)

func test_a_dish_ping_has_no_recharge() -> void:
	_ship.sonar.send(SonarPulse.strength_for(0.0))
	assert_bool(_ship.sonar.is_recharging()).is_false()


## A body that can be sunk into: `ghost` far below (or between layers), solid in orbit.
class Sinkable extends Node2D:
	var ghost := true

class Piece extends Node2D:
	var untouchable := false

## A ping rings only in the ship's layer: from deep space the far-below body and what sits on
## it are out, its station is in; from its orbit the other way round. Out-of-reach scrap is
## always out.
func test_a_ping_rings_only_in_the_ships_layer() -> void:
	var body: Sinkable = auto_free(Sinkable.new())
	var descent := Node.new()
	descent.name = "Descent"
	body.add_child(descent)
	var surface := Node2D.new()
	body.add_child(surface)
	var station := Node2D.new()
	station.add_to_group(&"deep_space")
	body.add_child(station)
	var dish := Node2D.new()
	station.add_child(dish)
	add_child(body)
	assert_bool(SonarPulse.out_of_layer(surface)).is_true()
	assert_bool(SonarPulse.out_of_layer(dish)).is_false()
	body.ghost = false
	assert_bool(SonarPulse.out_of_layer(surface)).is_false()
	assert_bool(SonarPulse.out_of_layer(dish)).is_true()
	var piece: Piece = auto_free(Piece.new())
	assert_bool(SonarPulse.out_of_layer(piece)).is_false()
	piece.untouchable = true
	assert_bool(SonarPulse.out_of_layer(piece)).is_true()
