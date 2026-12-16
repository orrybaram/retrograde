extends GdUnitTestSuite

## Every way in runs through Session's one pipeline: the world is restored, the ship placed,
## the respawn announced, and only then the save, which holds the clone that came up. A new
## game starts the world over, a resume brings the save back (clamped Freight on the nose,
## through the carry verb), and a relaunch keeps the world. The Ship resets itself for a
## relaunch, every flight field, on the dock path and the adrift one.

## The smallest thing a ship can dock at: every method Dockable asks for, and nothing else.
const BERTH_SOURCE := """extends Node2D
func get_dock_position() -> Vector2:
	return global_position
func get_dock_rotation() -> float:
	return global_rotation
func get_dock_distance() -> float:
	return 30.0
func get_dock_velocity() -> Vector2:
	return Vector2.ZERO
func accepts_docking() -> bool:
	return true
"""

## Written in place of the player's save, and removed after each test.
const SAVE_PATH := "user://session_test_save.cfg"

## Counts what the pipeline shows, and never wakes.
class RecordingScreen extends Session.Screen:
	var events: Array
	var boots_asked := false

	func _init(log_: Array) -> void:
		events = log_

	func cover(boots: bool) -> bool:
		boots_asked = boots
		events.append("cover")
		return false

	func uncover(_booting: bool, _wake: bool) -> void:
		events.append("uncover")

var _world: Node2D
var _ship: Ship
var _spawner: ShipSpawner
var _gs: GameState
var _events: Array = []
var _connections: Array = []

func before_test() -> void:
	_events = []
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_ship = load("res://entities/Ship/Ship.tscn").instantiate() as Ship
	_ship.name = "Ship"
	_world.add_child(_ship)
	_spawner = ShipSpawner.new()
	_world.add_child(_spawner)
	# Kept out of the tree: a GameState there would let the dock autosave to the real save.
	_gs = auto_free(GameState.new()) as GameState
	_listen(EventBus.planets_restored, "planets_restored")
	var on_day := func(_day: int) -> void: _events.append("day_started")
	EventBus.day_started.connect(on_day)
	_connections.append([EventBus.day_started, on_day])
	_listen(EventBus.ship_respawned, "ship_respawned")

func after_test() -> void:
	for c in _connections:
		if (c[0] as Signal).is_connected(c[1]):
			(c[0] as Signal).disconnect(c[1])
	_connections.clear()
	get_tree().paused = false
	RobotRadio.guide_awake = false
	Freight.clear_all(get_tree())
	DerelictShip.clear_all(get_tree())
	Calendar.restore(Calendar.FIRST_DAY)
	NavSystem.track_home()
	DirAccess.remove_absolute(SAVE_PATH)

func _listen(sig: Signal, name_: String) -> void:
	var f := func() -> void: _events.append(name_)
	sig.connect(f)
	_connections.append([sig, f])

func _berth(pos := Vector2(3000, 0)) -> Node2D:
	var script := GDScript.new()
	script.source_code = BERTH_SOURCE
	script.reload()
	var berth := Node2D.new()
	berth.set_script(script)
	berth.add_to_group(Dockable.GROUP)
	berth.global_position = pos
	_world.add_child(berth)
	return berth

## A session saving to SAVE_PATH; the saved file is read back as it was written.
func _session() -> Session:
	var save := func(state: GameState, ship: Ship) -> void:
		_events.append("save")
		Save.save(state, ship, SAVE_PATH)
	var session := Session.new(get_tree(), _ship, _spawner, _gs, RecordingScreen.new(_events), save)
	session.live.connect(func() -> void: _events.append("live"))
	return session

## A ship that has been through something: every flight field off its rest value.
func _rough_up() -> void:
	_ship.global_position = Vector2(-5000, 800)
	_ship.linear_velocity = Vector2(420, -90)
	_ship.angular_velocity = 3.0
	_ship.rotation = 1.2
	_ship.drift_spin = 1.7
	_ship.camera_shake_time = 0.8
	_ship.damage_shake_time = 0.9
	_ship.damage_shake_current_intensity = 5.0
	_ship.boost_particles.amount = 7
	_ship.boost_particles.one_shot = true
	_ship.boost_particles.position = Vector2(40, 40)

func _destroy() -> void:
	_rough_up()
	_ship.take_damage(Ship.FATAL_DAMAGE)
	assert_bool(_ship.is_destroyed()).is_true()

## Every flight field is back at rest, whatever it was before the loss.
func _assert_reset() -> void:
	_assert_whole()
	assert_vector(_ship.linear_velocity).is_equal(Vector2.ZERO)
	assert_float(_ship.angular_velocity).is_equal(0.0)

## The hit cooldown, the shake, the boost plume and processing: what no spawn touches.
func _assert_whole() -> void:
	assert_float(_ship._last_hit_time).is_equal(-INF)
	assert_float(_ship.camera_shake_time).is_equal(0.0)
	assert_float(_ship.damage_shake_time).is_equal(0.0)
	assert_float(_ship.damage_shake_current_intensity).is_equal(0.0)
	assert_int(_ship.boost_particles.amount).is_equal(_ship.original_boost_amount)
	assert_bool(_ship.boost_particles.one_shot).is_false()
	assert_bool(_ship.boost_particles.emitting).is_false()
	assert_vector(_ship.boost_particles.position).is_equal(Vector2(-10, 0))
	assert_bool(_ship.is_processing()).is_true()
	assert_bool(_ship.is_physics_processing()).is_true()
	assert_bool(_ship.is_gone()).is_false()

# --- the pipeline ---

func test_a_relaunch_restores_the_world_then_announces_the_respawn_then_saves() -> void:
	_berth()
	_destroy()
	_events.clear()
	var session := _session()
	await session.run(session.relaunch())
	assert_array(_events).contains_exactly(
		["cover", "day_started", "uncover", "live", "ship_respawned", "save"])

## Losing the clone ends the day: the next one wakes on the day after, once, and the save
## written after the respawn holds it.
func test_a_relaunch_comes_up_on_the_next_day() -> void:
	_berth()
	Calendar.restore(6)
	_destroy()
	_events.clear()
	var session := _session()
	await session.run(session.relaunch())
	assert_int(Calendar.day).is_equal(7)
	assert_int(_events.count("day_started")).is_equal(1)
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	assert_int(SaveSnapshot.read(SAVE_PATH).day()).is_equal(7)

## A crash of Ship.FATAL_DAMAGE ends the clone whatever its cell holds, and the next one
## comes up on a full cell the day after (#205).
func test_a_fatal_crash_relaunches_on_a_full_cell_the_next_day() -> void:
	_berth()
	Calendar.restore(6)
	_ship.gs = _gs
	_gs.cell.set_left(_gs.cell.capacity * 0.9)  # plenty of cell: it doesn't save the ship
	_ship.take_damage(Ship.FATAL_DAMAGE)
	assert_bool(_ship.is_destroyed()).is_true()
	var session := _session()
	await session.run(session.relaunch())
	assert_int(Calendar.day).is_equal(7)
	assert_float(_gs.cell.left).is_equal_approx(_gs.cell.capacity, 1.0)  # a frame or two of flight
	assert_bool(_ship.is_gone()).is_false()

## A load puts the day back without starting one: nothing that ticks per day runs.
func test_a_resume_starts_no_day() -> void:
	_berth()
	Calendar.restore(12)
	_save_and_forget()
	_events.clear()
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_int(Calendar.day).is_equal(12)
	assert_array(_events).not_contains(["day_started"])

func test_a_relaunch_keeps_the_world_it_came_back_to() -> void:
	# planets_restored rebuilds every ring and encounter: a relaunch never asks for that
	_berth()
	_destroy()
	var session := _session()
	await session.run(session.relaunch())
	assert_array(_events).not_contains(["planets_restored"])

func test_the_save_holds_the_relaunched_clone_and_the_ledger() -> void:
	var berth := _berth()
	_gs.progress.flag(Progress.CORE_STARTED)
	_ship.drive.fuel = 0.0
	_gs.death_count = 3
	_gs.stores = 12
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Veld")
	# A fact earned as the respawn is announced reaches the save: it is written last
	var mark := func() -> void: _gs.progress.mark(Progress.IDENTIFIED_GATES, "Rook")
	EventBus.ship_respawned.connect(mark)
	_connections.append([EventBus.ship_respawned, mark])
	_destroy()

	var session := _session()
	await session.run(session.relaunch())

	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	assert_bool(cfg.has_section_key("stats", "hull_strength")).is_false()
	assert_float(cfg.get_value("stats", "fuel")).is_equal(_ship.drive.max_fuel)
	assert_int(cfg.get_value("stats", "death_count")).is_equal(3)
	assert_int(cfg.get_value("stats", "stores")).is_equal(12)
	assert_float(cfg.get_value("stats", "spawn_position_x")).is_equal_approx(berth.global_position.x, 0.5)
	assert_float(cfg.get_value("stats", "spawn_velocity_x")).is_equal(0.0)
	assert_array(cfg.get_section_keys("cargo") if cfg.has_section("cargo") else []).is_empty()
	assert_array(Array(cfg.get_value("gates", "identified"))).contains_exactly(["Veld", "Rook"])

func test_a_relaunch_boots_only_on_a_powered_station() -> void:
	_berth()
	_destroy()
	var screen := RecordingScreen.new(_events)
	var session := Session.new(get_tree(), _ship, _spawner, _gs, screen, func(_g, _s) -> void: pass)
	await session.run(session.relaunch())
	assert_bool(screen.boots_asked).is_false()
	_gs.progress.flag(Progress.CORE_STARTED)
	_destroy()
	await session.run(session.relaunch())
	assert_bool(screen.boots_asked).is_true()

# --- the tow (#206) ---

## Out of cell and reserve both, the way a long flight ends.
func _run_dry() -> void:
	_ship.gs = _gs
	_gs.cell.empty()
	_gs.cell.spend(Cell.RESERVE)
	assert_bool(_gs.cell.is_depleted()).is_true()

## The reserve ran out: SRV-7 tows the same clone home, docked, on the next day with the cell
## at Cell.BAD_SLEEP, for Economy.TOW_COST Stores. Nothing explodes.
func test_a_tow_comes_home_docked_on_the_next_day_at_three_quarters_for_sixty_stores() -> void:
	var berth := _berth()
	Calendar.restore(6)
	_gs.stores = 100
	_ship.drive.fuel = 37.0
	_rough_up()
	_run_dry()
	var session := _session()
	await session.run(session.tow())
	assert_array(_events).contains_exactly(
		["cover", "day_started", "uncover", "live", "ship_respawned", "save"])
	assert_int(Calendar.day).is_equal(7)
	assert_float(_gs.cell.left).is_equal_approx(_gs.cell.capacity * Cell.BAD_SLEEP, 1.0)
	assert_bool(_gs.cell.is_depleted()).is_false()
	assert_bool(_gs.cell.on_reserve()).is_false()
	assert_int(_gs.stores).is_equal(100 - Economy.TOW_COST)
	assert_float(_ship.drive.fuel).is_between(37.0, 45.0)  # the same clone: its tank (recharging), not a new one
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")
	assert_float(_ship.global_position.distance_to(berth.global_position)).is_less(1.0)
	_assert_reset()
	var last: Dictionary = _gs.ship_log.entries.back()
	assert_str(last["name"]).is_equal(Names.STATION + " TOW")
	assert_str(last["value"]).is_equal("HOME -%d CR" % Economy.TOW_COST)
	# And the save after the respawn holds it
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	assert_int(cfg.get_value("stats", "stores")).is_equal(100 - Economy.TOW_COST)
	assert_int(SaveSnapshot.read(SAVE_PATH).day()).is_equal(7)

## The crew gone, UNIT-7 brings the ship in on its own charge: nobody to pay, and only half a cell.
func test_with_the_crew_gone_it_costs_nothing_and_comes_up_on_half_a_cell() -> void:
	_berth()
	_gs.stores = 100
	_run_dry()
	var session := _session()
	await session.run(session.tow(false))
	assert_int(_gs.stores).is_equal(100)
	assert_float(_gs.cell.left).is_equal_approx(_gs.cell.capacity * Cell.LIMP_SLEEP, 1.0)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")
	assert_str(_gs.ship_log.entries.back()["value"]).is_equal("BROUGHT HOME")

## A tow never takes the Stores below nothing: it takes what there is.
func test_a_tow_takes_only_the_stores_there_are() -> void:
	_berth()
	_gs.stores = 25
	_run_dry()
	var session := _session()
	await session.run(session.tow())
	assert_int(_gs.stores).is_equal(0)
	assert_str(_gs.ship_log.entries.back()["value"]).is_equal("HOME -25 CR")

## A load on the nose is let go where the ship died, stack and all: the ship comes home
## docked and unladen, a story piece waits out there. No wreck, no explosion.
func test_a_tow_leaves_the_freight_where_it_died_and_comes_home_docked() -> void:
	var berth := _berth()
	var load_ := Freight.spawn_section(_world, Sections.FUEL_TANK, Vector2(-5000, 860))
	_ship.global_position = Vector2(-5000, 800)
	assert_bool(_ship.carry(load_, true)).is_true()
	_run_dry()
	var session := _session()
	await session.run(session.tow())
	assert_bool(_ship.is_carrying()).is_false()
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")
	assert_float(_ship.global_position.distance_to(berth.global_position)).is_less(1.0)
	assert_int(get_tree().get_nodes_in_group("freight").size()).is_equal(1)
	assert_bool(load_.is_loose()).is_true()
	assert_float(load_.global_position.distance_to(Vector2(-5000, 860))).is_less(150.0)
	assert_bool(_ship.is_gone()).is_false()

## Plain cargo let go by a tow is lost: the night the tow ends clears it away (Freight.is_lost_cargo).
func test_a_tow_loses_a_plain_load() -> void:
	_berth()
	var load_ := Freight.spawn(_world, Vector2(-5000, 860))
	_ship.global_position = Vector2(-5000, 800)
	assert_bool(_ship.carry(load_, true)).is_true()
	_run_dry()
	var session := _session()
	await session.run(session.tow())
	await get_tree().process_frame
	assert_bool(is_instance_valid(load_)).is_false()
	assert_bool(_ship.is_carrying()).is_false()

## A hit on the reserve can run it out too (Ship.take_damage spends the cell): that is a
## tow, not a death.
func test_a_hit_on_the_last_of_the_reserve_depletes_the_cell_without_killing() -> void:
	_ship.gs = _gs
	_gs.cell.empty()
	_gs.cell.spend(Cell.RESERVE - 10.0)
	_ship.take_damage(50.0)  # 300 s of repair, far more than the 10 s left
	assert_bool(_gs.cell.is_depleted()).is_true()
	assert_bool(_ship.is_gone()).is_false()
	assert_bool(_ship.can_be_towed()).is_true()

## A tow is owed only out flying: never docked, in a Gate's berth or gone.
func test_only_a_ship_out_flying_can_be_towed() -> void:
	var berth := _berth()
	assert_bool(_ship.can_be_towed()).is_true()  # FlyingState
	_ship.dock_at(berth, true)
	assert_bool(_ship.can_be_towed()).is_false()
	_ship.tow_reset()
	_ship.take_damage(Ship.FATAL_DAMAGE)
	assert_bool(_ship.can_be_towed()).is_false()

## A death is still a death: the fatal line relaunches on a full cell.
func test_a_death_on_a_depleted_cell_still_relaunches_full() -> void:
	_berth()
	_run_dry()
	_destroy()
	var session := _session()
	await session.run(session.relaunch())
	assert_float(_gs.cell.left).is_equal_approx(_gs.cell.capacity, 1.0)  # a frame or two of flight
	assert_bool(_gs.cell.is_depleted()).is_false()

## A save whose reserve had run out loads depleted (Cell.restore) and quiet, wherever it
## was; Main tows it once the ship is out flying (never in a berth), as any tow.
func test_a_depleted_save_resumes_depleted_and_the_tow_then_puts_it_right() -> void:
	_berth()
	Calendar.restore(4)
	_gs.stores = 80
	_run_dry()
	_save_and_forget()
	_gs.cell.refill()
	_gs.stores = 0
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_bool(_gs.cell.is_depleted()).is_true()
	assert_int(_gs.stores).is_equal(80)
	await session.run(session.tow())
	assert_int(Calendar.day).is_equal(5)
	assert_float(_gs.cell.left).is_equal_approx(_gs.cell.capacity * Cell.BAD_SLEEP, 1.0)
	assert_int(_gs.stores).is_equal(80 - Economy.TOW_COST)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")

## On the line home the ship takes no hits and can't be towed twice; home, it can again.
func test_a_ship_on_the_tow_takes_no_hits() -> void:
	_ship.gs = _gs
	_ship.tow_reset()
	var before := _gs.cell.left
	_ship.take_damage(Ship.FATAL_DAMAGE * 3.0)
	assert_bool(_ship.is_gone()).is_false()
	assert_float(_gs.cell.left).is_equal(before)
	assert_bool(_ship.can_be_towed()).is_false()
	_ship.tow_done()
	_ship.take_damage(10.0)
	assert_float(_gs.cell.left).is_less(before)

# --- new game ---

## SRV-7 as far as a new game needs it: the station the ship wakes beside.
func _station() -> Node2D:
	var station := Node2D.new()
	station.add_to_group("space_stations")
	station.global_position = Vector2(-2000, 1500)
	_world.add_child(station)
	return station

func test_a_new_game_announces_the_planets_then_places_the_ship_then_saves() -> void:
	_home_port(_station())
	var session := _session()
	await session.run(session.new_game())
	assert_array(_events).contains_exactly(
		["cover", "planets_restored", "uncover", "live", "ship_respawned", "save"])

## The post-storm opening, as every new game opened before the prologue: the station
## wrecked, the ship adrift beside it.
func test_a_post_storm_new_game_saves_a_fresh_game_adrift_beside_the_station() -> void:
	var station := _station()
	_gs.stores = 40
	_gs.death_count = 5
	_gs.progress.flag(Progress.CORE_STARTED)
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Veld")
	_ship.drive.fuel = _ship.drive.max_fuel
	Freight.spawn(_world, Vector2(900, 900))
	_rough_up()

	var session := _session()
	await session.run(session.new_game(Progress.Stage.POST_STORM))

	# The ship: whole, adrift where a new game wakes, with the slow tumble, and flying
	_assert_whole()
	assert_float(_ship.drift_spin).is_equal(ShipSpawner.ADRIFT_SPIN)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	assert_bool(get_tree().get_nodes_in_group("freight").is_empty()).is_true()
	# The save: nothing earned, nothing carried, nowhere docked
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	assert_int(cfg.get_value("stats", "stores")).is_equal(0)
	assert_int(cfg.get_value("stats", "death_count")).is_equal(0)
	assert_float(cfg.get_value("stats", "fuel")).is_equal(_ship.drive.max_fuel)
	assert_str(cfg.get_value("stats", "docked_at")).is_equal("")
	var adrift := station.to_global(ShipSpawner.ADRIFT_OFFSET)
	assert_float(cfg.get_value("stats", "spawn_position_x")).is_equal_approx(adrift.x, 5.0)
	assert_float(cfg.get_value("stats", "spawn_position_y")).is_equal_approx(adrift.y, 5.0)
	assert_array(cfg.get_section_keys("cargo") if cfg.has_section("cargo") else []).is_empty()
	assert_array(cfg.get_value("wreck", "freight")).is_empty()
	for kind in Progress.KINDS:
		# a POST_STORM new game is given the gear the story it skipped needed (Gear.start)
		if kind == Progress.OWNED_GEAR or kind == Progress.GEAR_KEPT:
			continue
		assert_array(Array(_gs.progress.list(kind))).is_empty()
	assert_bool(cfg.get_value("sections", "core_started", false)).is_false()
	assert_array(Array(cfg.get_value("gates", "identified", PackedStringArray()))).is_empty()
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.POST_STORM)
	assert_str(cfg.get_value("progress", Progress.STAGE)[0]).is_equal("POST_STORM")
	assert_bool(RobotRadio.guide_awake).is_false()

# --- the prologue (#259) ---

## SRV-7's own port: a berth under the station, in the group the spawner looks for.
func _home_port(station: Node2D) -> Node2D:
	var port := _berth(station.global_position + Vector2(0, 200))
	port.reparent(station)
	port.add_to_group("space_ports")
	return port

## A new game opens on the prologue's first day: SRV-7 whole and its core running (no cold
## start, so UNIT-7 stays asleep), the ship docked at the station's port, nothing loose.
func test_a_new_game_opens_on_day_one_of_the_prologue_docked_at_a_whole_sr7() -> void:
	var station := _station()
	var port := _home_port(station)
	_berth(Vector2(9000, 0))  # another dock it must not pick
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Veld")
	RobotRadio.guide_awake = true
	var woken := [0]
	var on_line := func(_l, _c) -> void: woken[0] += 1
	RobotRadio.line_started.connect(on_line)
	_connections.append([RobotRadio.line_started, on_line])
	var session := _session()
	await session.run(session.new_game())

	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_1)
	assert_bool(_gs.progress.in_prologue()).is_true()
	assert_bool(_gs.station_whole()).is_true()
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_true()
	assert_bool(_gs.progress.holds(Progress.IDENTIFIED_GATES, "Veld")).is_false()
	assert_bool(RobotRadio.guide_awake).is_false()
	assert_int(woken[0]).is_equal(0)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")
	assert_float(_ship.global_position.distance_to(port.global_position)).is_less(1.0)
	assert_bool(get_tree().get_nodes_in_group("freight").is_empty()).is_true()
	assert_bool(_gs.ship_log.entries.is_empty()).is_true()  # nothing critical to log
	# The save holds it, and a continue keeps the robot asleep in a running SRV-7
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	assert_str(cfg.get_value("progress", Progress.STAGE)[0]).is_equal("DAY_1")
	assert_bool(cfg.get_value("sections", "core_started")).is_true()
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_PATH))  # the continue reads the file
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.DAY_1)
	assert_bool(_gs.station_whole()).is_true()
	assert_bool(RobotRadio.guide_awake).is_false()

## The dev panel's later days start the prologue on that day of the calendar.
func test_a_new_game_at_a_later_prologue_day_is_on_that_day() -> void:
	_home_port(_station())
	var session := _session()
	await session.run(session.new_game(Progress.Stage.HEADING))
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.HEADING)
	assert_int(Calendar.day).is_equal(3)
	assert_bool(_gs.station_whole()).is_true()

## A save from before the prologue has no stage: it continues POST_STORM, the game as it
## was, with UNIT-7 awake if its core runs.
func test_a_save_without_a_stage_resumes_post_storm() -> void:
	_berth()
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_PATH))  # as Main points it
	_gs.progress.flag(Progress.CORE_STARTED)
	_save_and_forget()
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	cfg.erase_section_key("progress", Progress.STAGE)
	cfg.save(SAVE_PATH)
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.POST_STORM)
	assert_bool(_gs.progress.in_prologue()).is_false()
	assert_bool(RobotRadio.guide_awake).is_true()

## A saved stage comes back as it was.
func test_a_saved_stage_round_trips() -> void:
	_berth()
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_PATH))  # as Main points it
	for stage in [Progress.Stage.ORDINARY, Progress.Stage.HEADING, Progress.Stage.POST_STORM]:
		_gs.progress.set_stage(stage)
		_save_and_forget()
		assert_int(_gs.progress.stage()).is_equal(Progress.Stage.POST_STORM)  # forgotten
		var session := _session()
		await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
		assert_int(_gs.progress.stage()).is_equal(stage)

## The wreck takes the whole, running SRV-7 back to the post-storm opening's: every piece
## off, nothing found, the core dead.
func test_wrecking_the_station_undoes_the_intact_one() -> void:
	_gs.make_station_intact()
	_gs.progress.mark(Progress.FOUND_SECTIONS, Sections.FUEL_TANK)
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Veld")
	_gs.wreck_station()
	for id in GameState.station_pieces():
		assert_bool(_gs.progress.holds(Progress.SEATED_SECTIONS, id)).is_false()
	assert_int(_gs.progress.count(Progress.FOUND_SECTIONS)).is_equal(0)
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_false()
	assert_int(_gs.sections_missing()).is_equal(GameState.MISSING_SECTIONS.size())
	assert_bool(_gs.progress.holds(Progress.IDENTIFIED_GATES, "Veld")).is_true()  # the rest stays

# --- resume ---

## The game as it was saved to SAVE_PATH, then everything the process would forget: a
## continue starts from the file and the ledger's store, not from what is in memory.
func _save_and_forget() -> void:
	Save.save(_gs, _ship, SAVE_PATH)
	_gs.stores = 0
	_gs.death_count = 0
	_gs.progress = _gs.progress.fresh()
	_ship.drive.fuel = 0.0
	_events.clear()

func test_a_resume_restores_the_world_then_places_the_ship_then_saves() -> void:
	_berth()
	_save_and_forget()
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_array(_events).contains_exactly(
		["cover", "planets_restored", "uncover", "live", "ship_respawned", "save"])

func test_a_resume_brings_the_save_back_and_saves_it_again() -> void:
	var berth := _berth()
	_gs.stores = 17
	_gs.death_count = 4
	_gs.progress.flag(Progress.CORE_STARTED)
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Veld")
	_ship.drive.fuel = _ship.drive.max_fuel * 0.5
	_ship.dock_at(berth, true)
	_save_and_forget()

	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))

	assert_int(_gs.stores).is_equal(17)
	assert_int(_gs.death_count).is_equal(4)
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_true()
	assert_bool(_gs.progress.holds(Progress.IDENTIFIED_GATES, "Veld")).is_true()
	assert_float(_ship.drive.fuel).is_between(_ship.drive.max_fuel * 0.5, _ship.drive.max_fuel * 0.55)  # recharging
	# Home: it was docked, so it comes back docked
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")
	assert_float(_ship.global_position.distance_to(berth.global_position)).is_less(1.0)
	# And the save written after the respawn holds all of it
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	assert_int(cfg.get_value("stats", "stores")).is_equal(17)
	assert_int(cfg.get_value("stats", "death_count")).is_equal(4)
	assert_float(cfg.get_value("stats", "fuel")).is_between(_ship.drive.max_fuel * 0.5, _ship.drive.max_fuel * 0.55)
	assert_array(Array(cfg.get_value("gates", "identified"))).contains_exactly(["Veld"])

func test_a_save_made_in_flight_comes_back_where_it_was() -> void:
	_berth()  # a dock it must not go home to
	_ship.global_position = Vector2(-4000, 2500)
	_ship.rotation = 1.2
	_ship.linear_velocity = Vector2(120, -80)
	_save_and_forget()
	_ship.global_position = Vector2(8000, 8000)
	_ship.rotation = 0.0
	_ship.linear_velocity = Vector2.ZERO
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	assert_float(_ship.global_position.distance_to(Vector2(-4000, 2500))).is_less(5.0)
	assert_float(_ship.rotation).is_equal_approx(1.2, 0.01)
	assert_vector(_ship.linear_velocity).is_equal_approx(Vector2(120, -80), Vector2(2, 2))


## A save from before saves said whether the ship was flying comes home, as it did.
func test_a_save_that_does_not_say_comes_home() -> void:
	var berth := _berth()
	_ship.global_position = Vector2(-4000, 2500)
	_save_and_forget()
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.erase_section_key("stats", SaveSnapshot.IN_FLIGHT_KEY)
	cfg.erase_section_key("stats", SaveSnapshot.ORBITS_KEY)
	cfg.save(SAVE_PATH)
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")
	assert_float(_ship.global_position.distance_to(berth.global_position)).is_less(1.0)


## The load reads the save once, at its start. Docking saves, and so can anything else that hears
## the planets come back or the ship placed: none of it changes what the resume restores. What
## is written here is a whole other save, so every read that went back to the file would show.
func test_a_write_during_the_load_does_not_change_what_comes_back() -> void:
	_berth()  # a dock it must not go home to
	_ship.global_position = Vector2(-4000, 2500)
	_ship.rotation = 1.2
	_ship.linear_velocity = Vector2(120, -80)
	_gs.stores = 17
	_gs.cell.restore(345.0)
	RobotRadio.load_seen(PackedStringArray(["first_scrap"]))
	var load_ := Freight.spawn(_world, Vector2(500, 900))
	load_.label = "LEFT HERE"
	Calendar.restore(8)
	_save_and_forget()

	var other := ConfigFile.new()
	other.set_value("stats", "stores", 999)
	other.set_value("stats", "fuel", 1.0)
	other.set_value("stats", "in_flight", false)
	other.set_value("stats", "aboard", "nowhere")
	other.set_value("stats", "spawn_position_x", 7777.0)
	other.set_value("calendar", "day", 40)
	other.set_value("cell", "left", 5.0)
	other.set_value("radio", "seen", PackedStringArray(["something_else"]))
	other.set_value("wreck", "freight", [])
	var written := [0]
	var overwrite := func() -> void:
		other.save(SAVE_PATH)
		written[0] += 1
	var session := _session()
	var launch := session.resume(SaveSnapshot.read(SAVE_PATH))
	# In the frame before the world is restored, again as it is, and once more as the ship is placed
	overwrite.call()
	EventBus.planets_restored.connect(overwrite)
	_connections.append([EventBus.planets_restored, overwrite])
	_spawner.spawn_complete.connect(overwrite)
	await session.run(launch)

	assert_int(written[0]).is_equal(3)
	assert_int(_gs.stores).is_equal(17)
	assert_float(_gs.cell.left).is_equal_approx(345.0, 1.0)
	assert_int(Calendar.day).is_equal(8)
	assert_array(Array(RobotRadio.seen_ids())).is_equal(["first_scrap"])
	var labels := get_tree().get_nodes_in_group("freight").map(func(f: Freight) -> String: return f.label)
	assert_array(labels).contains_exactly(["LEFT HERE"])
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
	assert_float(_ship.global_position.distance_to(Vector2(-4000, 2500))).is_less(5.0)
	# And the save the resume ends on holds what came back, not what was written meanwhile
	var after := SaveSnapshot.read(SAVE_PATH)
	assert_int(after.stores()).is_equal(17)
	assert_int(after.day()).is_equal(8)
	RobotRadio.reset()


## The one thing the load does read as it stands: a fact marked after it started is in the
## ledger's Store already, and the resumed ledger keeps it.
func test_a_fact_marked_during_the_load_is_kept() -> void:
	_berth()
	_gs.progress = Progress.new(Progress.FileStore.new(SAVE_PATH))
	_gs.progress.mark(Progress.IDENTIFIED_GATES, "Veld")
	_save_and_forget()
	_gs.progress = _gs.progress.resumed()  # as Main does, before the world runs
	var session := _session()
	var launch := session.resume(SaveSnapshot.read(SAVE_PATH))
	_gs.progress.mark(Progress.SIGHTED_BODIES, "Veld/Rook")
	await session.run(launch)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, "Veld/Rook")).is_true()
	assert_bool(_gs.progress.holds(Progress.IDENTIFIED_GATES, "Veld")).is_true()
	var after := Progress.new(Progress.FileStore.new(SAVE_PATH)).resumed()
	assert_bool(after.holds(Progress.SIGHTED_BODIES, "Veld/Rook")).is_true()


func test_a_resume_brings_the_day_back() -> void:
	_berth()
	Calendar.restore(23)
	_save_and_forget()
	Calendar.restore(Calendar.FIRST_DAY)
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_int(Calendar.day).is_equal(23)
	Calendar.restore(Calendar.FIRST_DAY)

## A save from before days kept each planet's angle and the encounter rings' turn instead
## of a day: it loads cleanly, on day one.
func test_a_save_from_before_days_resumes_on_day_one() -> void:
	_berth()
	Calendar.restore(9)
	_save_and_forget()
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	cfg.erase_section("calendar")
	cfg.set_value("planets", "Veld", 2.4)
	cfg.set_value("planets", "Veld/Rook", 0.7)
	cfg.save(SAVE_PATH)
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY)
	assert_array(_events).contains_exactly(
		["cover", "planets_restored", "uncover", "live", "ship_respawned", "save"])

## A real save written before days (main at 19c6b6b): per-planet angles under [planets], the
## encounter rings' `elapsed` clock, no [calendar] and no shift. Resumed into the real home
## system it comes up on day one with a full shift, every orbit where day one puts it, and
## nothing logged as an error on the way.
const PRE_DAYS_SAVE := "res://test/fixtures/pre_days_save.cfg"
const HOME_SYSTEM := "res://scenes/HomeSystem.tscn"

## Every error and warning logged while it is installed.
class ErrorCollector extends Logger:
	var errors: Array[String] = []
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		_lock.lock()
		errors.append("%d %s:%d %s: %s %s" % [error_type, file, line, function, code, rationale])
		_lock.unlock()

func test_a_real_save_from_before_days_resumes_on_day_one_with_a_full_shift() -> void:
	var cfg := ConfigFile.new()
	assert_int(cfg.load(PRE_DAYS_SAVE)).is_equal(OK)
	assert_bool(cfg.has_section("planets")).is_true()
	assert_bool(cfg.has_section_key("encounters", "elapsed")).is_true()
	assert_bool(cfg.has_section(SaveSnapshot.CALENDAR_SECTION)).is_false()
	assert_bool(cfg.has_section(SaveSnapshot.SHIFT_SECTION)).is_false()
	assert_int(cfg.save(SAVE_PATH)).is_equal(OK)
	# Start somewhere else, so landing on day one is the load's doing
	Calendar.restore(9)
	_gs.cell.empty()
	# The rings spawn under the top Node2D (Main, in the game): under the suite there is none
	remove_child(_world)
	get_tree().root.add_child(_world)
	var system := (load(HOME_SYSTEM) as PackedScene).instantiate() as Node2D
	_world.add_child(system)
	await get_tree().process_frame  # the geosync Gate locks a frame late

	var collector := ErrorCollector.new()
	OS.add_logger(collector)
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	await get_tree().process_frame
	OS.remove_logger(collector)

	assert_array(collector.errors).is_empty()
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY)
	assert_int(Calendar.FIRST_DAY).is_equal(1)
	assert_float(_gs.cell.left).is_equal(_gs.cell.capacity)
	assert_float(Cell.LENGTH).is_equal(1200.0)
	assert_bool(_gs.cell.is_exhausted()).is_false()
	var placed := 0
	for orbit in get_tree().get_nodes_in_group(Calendar.ORBIT_GROUP):
		var motion := orbit as OrbitalMotion
		var body := motion.get_parent() as Node2D if motion else null
		if not body or not system.is_ancestor_of(body) or not motion.initialized:
			continue
		# A descent body is shifted toward the ship by its parallax: its orbit place is under that
		var shift := (body as Planet).parallax_offset if body is Planet else Vector2.ZERO
		assert_vector(body.global_position - shift).override_failure_message(
			"%s is off day one" % system.get_path_to(body)) \
			.is_equal_approx(motion.position_on(1), Vector2(0.01, 0.01))
		placed += 1
	assert_int(placed).is_greater(10)
	# And what it saves back is the day-model save: a day, no angles, no ring clock
	var saved := ConfigFile.new()
	assert_int(saved.load(SAVE_PATH)).is_equal(OK)
	assert_int(SaveSnapshot.read(SAVE_PATH).day()).is_equal(1)
	assert_bool(saved.has_section("planets")).is_false()
	assert_bool(saved.has_section_key("encounters", "elapsed")).is_false()
	system.free()

## The clone that comes up after a loss starts its cell full, however far onto the reserve
## the last one ran it: a death is no night on the reserve.
func test_a_relaunch_comes_up_on_a_full_cell() -> void:
	_berth()
	_gs.cell.empty()
	_gs.cell.spend(100.0)
	_destroy()
	var session := _session()
	await session.run(session.relaunch())
	assert_float(_gs.cell.left).is_equal(_gs.cell.capacity)
	assert_bool(_gs.cell.is_exhausted()).is_false()

## A load brings the cell back exactly, and a save without one is a full one.
func test_a_resume_brings_the_cell_back_and_a_save_without_one_is_full() -> void:
	_berth()
	_gs.cell.restore(345.0)
	_save_and_forget()
	_gs.cell.refill()
	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_float(_gs.cell.left).is_equal_approx(345.0, 0.001)
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	cfg.erase_section(SaveSnapshot.CELL_SECTION)
	cfg.save(SAVE_PATH)
	_gs.cell.empty()
	var again := _session()
	await again.run(again.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_float(_gs.cell.left).is_equal(_gs.cell.capacity)

func test_a_new_game_starts_on_day_one() -> void:
	Calendar.restore(30)
	var session := _session()
	await session.run(session.new_game())
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY)
	Calendar.restore(30)
	await session.run(session.new_game(Progress.Stage.POST_STORM))
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY)

func test_a_resume_with_freight_clamped_comes_back_in_flight_carrying_it() -> void:
	_berth()  # a dock it must not go home to
	var where := Vector2(-4000, 2500)
	_ship.global_position = where
	var load_ := Freight.spawn(_world, where + Vector2(60, 0))
	load_.label = "TEST LOAD"
	assert_bool(_ship.carry(load_, true)).is_true()
	_save_and_forget()
	_ship.global_position = Vector2(8000, 8000)

	var session := _session()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))

	# Carried through the verb: CarryingState, holding the piece from the save
	assert_bool(_ship.is_carrying()).is_true()
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("CarryingState")
	assert_str(_ship.freight.label).is_equal("TEST LOAD")
	assert_int(get_tree().get_nodes_in_group("freight").size()).is_equal(1)
	assert_float(_ship.global_position.distance_to(where)).is_less(5.0)
	# The save after the respawn still has it on the nose
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_PATH)).is_equal(OK)
	var rows: Array = cfg.get_value("wreck", "freight")
	assert_int(rows.size()).is_equal(1)
	assert_bool(rows[0]["clamped"]).is_true()
	assert_str(rows[0]["label"]).is_equal("TEST LOAD")

func test_a_resume_boots_only_on_a_powered_station_and_only_the_prologue_new_game_does() -> void:
	_berth()
	_station()
	var screen := RecordingScreen.new(_events)
	var session := Session.new(get_tree(), _ship, _spawner, _gs, screen, func(_g, _s) -> void: pass)
	_save_and_forget()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_bool(screen.boots_asked).is_false()
	_gs.progress.flag(Progress.CORE_STARTED)
	_save_and_forget()
	await session.run(session.resume(SaveSnapshot.read(SAVE_PATH)))
	assert_bool(screen.boots_asked).is_true()
	await session.run(session.new_game(Progress.Stage.POST_STORM))
	assert_bool(screen.boots_asked).is_false()
	# The prologue's SRV-7 is running: its new game boots
	_home_port(_station())
	await session.run(session.new_game())
	assert_bool(screen.boots_asked).is_true()

# --- the Ship's reset ---

func test_relaunch_resets_every_flight_field_including_the_spin() -> void:
	_destroy()
	_ship.relaunch()
	_assert_reset()
	assert_float(_ship.rotation).is_equal(0.0)
	assert_float(_ship.drift_spin).is_equal(0.0)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")

func test_relaunch_comes_up_on_a_full_tank() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	_ship.drive.fuel = 0.0
	_destroy()
	_ship.relaunch()
	assert_float(_ship.drive.fuel).is_equal(_ship.drive.max_fuel)

func test_relaunch_lets_go_of_a_load_where_the_ship_was() -> void:
	var f := Freight.spawn(_world, Vector2(500, 0))
	_ship.carry(f, true)
	_ship.relaunch()
	assert_bool(_ship.is_carrying()).is_false()
	assert_bool(is_instance_valid(f)).is_true()

func test_a_ship_lost_and_relaunched_at_its_dock_comes_up_docked_and_still() -> void:
	var berth := _berth()
	_destroy()
	var session := _session()
	await session.run(session.relaunch())
	_assert_reset()
	assert_float(_ship.drift_spin).is_equal(0.0)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("LandedState")
	assert_float(_ship.global_position.distance_to(berth.global_position)).is_less(1.0)

func test_a_ship_taken_by_the_void_and_relaunched_adrift_carries_no_spin_from_before() -> void:
	# The adrift path: the spawner gives the clone the slow waking tumble, never the old one's
	var station := Node2D.new()
	_world.add_child(station)
	_rough_up()
	_ship.surrender_to_void()
	assert_bool(_ship.is_gone()).is_true()
	_ship.relaunch()
	assert_float(_ship.drift_spin).is_equal(0.0)
	await _spawner.spawn_adrift(station, false)
	_assert_whole()
	assert_float(_ship.drift_spin).is_equal(ShipSpawner.ADRIFT_SPIN)
	assert_str(_ship.state_machine.get_current_state_name()).is_equal("FlyingState")
