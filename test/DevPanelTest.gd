extends GdUnitTestSuite

## The dev panel's state edits (ui/DevPanel.gd). The panel itself is only keys and
## rows; what matters is that a row lands the game in the state it says it does, so
## these drive the rows directly rather than through the keyboard.

var _gs: GameState
var _panel: DevPanel


func before_test() -> void:
	_gs = auto_free(GameState.new()) as GameState
	_gs.set_process(false)
	add_child(_gs)


func after_test() -> void:
	Freight.clear_all(get_tree())
	RobotRadio.silence()


## The panel, built after whatever world the test wants it to read.
func _panel_in_tree() -> DevPanel:
	_panel = auto_free(DevPanel.new()) as DevPanel
	add_child(_panel)
	return _panel


func _planet(planet_name: String, type := Planet.PlanetType.ROCKY) -> Planet:
	var planet := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	planet.name = planet_name
	planet.radius = 400.0
	planet.planet_type = type
	planet.enable_orbiting = false
	add_child(planet)
	for grown in planet.get_ore_deposits():
		grown.free()
	return planet


func _gate(planet: Planet, core := false, broken := false) -> Gate:
	var gate := auto_free(load("res://entities/structures/Gate.tscn").instantiate()) as Gate
	gate.is_core = core
	gate.broken = broken
	gate.enable_orbiting = false
	planet.add_child(gate)
	return gate


## Run the row named `label` in `section` with `direction` (-1 / +1, or 0 for ENTER).
func _run(section: String, label: String, direction: int) -> void:
	for i in _panel._sections.size():
		if _panel._sections[i]["name"] != section:
			continue
		for row in _panel._sections[i]["build"].call():
			if row["label"] == label:
				row["act"].call(direction)
				return
	fail("no row '%s' in section '%s'" % [label, section])


func _read(section: String, label: String) -> String:
	for i in _panel._sections.size():
		if _panel._sections[i]["name"] != section:
			continue
		for row in _panel._sections[i]["build"].call():
			if row["label"] == label:
				return str(row["value"].call())
	return ""


# --- Modules -----------------------------------------------------------------

## The count maps onto Gates in save-key order, so the same number always brings the
## same Modules online, and the Core's Gate is never one of them.
func test_modules_online_powers_gates_in_order() -> void:
	_gate(_planet("Veld"))
	_gate(_planet("Crom"))
	_gate(_planet("Sun", Planet.PlanetType.SUN), true)
	_panel_in_tree()

	_run("PROGRESS", "MODULES ONLINE", 1)
	assert_int(_gs.titan_influence()).is_equal(1)
	assert_bool(_gs.progress.holds(Progress.POWERED_GATES, "Crom")).is_true()  # sorts before Veld

	_run("PROGRESS", "MODULES ONLINE", 1)
	assert_int(_gs.titan_influence()).is_equal(2)
	assert_bool(_gs.progress.holds(Progress.POWERED_GATES, "Veld")).is_true()
	assert_bool(_gs.progress.holds(Progress.POWERED_GATES, "Sun")).is_false()

	# Nothing goes backwards: LEFT takes no Module offline
	_run("PROGRESS", "MODULES ONLINE", -1)
	assert_int(_gs.titan_influence()).is_equal(2)
	assert_bool(_gs.progress.holds(Progress.POWERED_GATES, "Veld")).is_true()


## A Module the player powered themselves counts, and RIGHT brings the next one after it
## online rather than powering one that is already up.
func test_modules_online_skips_a_gate_already_powered() -> void:
	_gate(_planet("Veld"))
	_gate(_planet("Crom"))
	_gs.progress.mark(Progress.POWERED_GATES, "Crom")
	_panel_in_tree()
	_run("PROGRESS", "MODULES ONLINE", 1)
	assert_int(_gs.titan_influence()).is_equal(2)
	assert_bool(_gs.progress.holds(Progress.POWERED_GATES, "Veld")).is_true()


## ENTER tops the row out, so the last Module's worth of Titan influence can be
## looked at without five Gates to fly to. The Core's Gate is still not a Module.
func test_enter_brings_every_module_online() -> void:
	for planet_name in ["TERRA-0", "Roke", "Sonder", "Crom", "Veld"]:
		_gate(_planet(planet_name))
	_gate(_planet("Sun", Planet.PlanetType.SUN), true)
	_panel_in_tree()
	_run("PROGRESS", "MODULES ONLINE", 0)
	assert_int(_gs.titan_influence()).is_equal(Gate.MODULE_COUNT)
	assert_bool(_gs.progress.holds(Progress.POWERED_GATES, "Sun")).is_false()


## Powering the broken Veld Gate here fits its four chunks too, so the ring never lights
## round open holes, and the loose floater goes.
func test_modules_online_fits_the_broken_gates_chunks() -> void:
	var veld := _gate(_planet("Veld"), false, true)
	veld.ensure_floater()
	assert_int(_chunks().size()).is_equal(1)
	_panel_in_tree()
	_run("PROGRESS", "MODULES ONLINE", 0)
	assert_bool(veld.is_powered()).is_true()
	assert_int(veld.fitted_count()).is_equal(GateChunks.COUNT)
	assert_int(_chunks().size()).is_equal(0)


func test_modules_row_never_goes_below_zero() -> void:
	_gate(_planet("Veld"))
	_panel_in_tree()
	_run("PROGRESS", "MODULES ONLINE", -1)
	assert_int(_gs.titan_influence()).is_equal(0)


# --- Gates and planets -------------------------------------------------------

## Naming is all-or-nothing, the Core's Gate is named along with the rest, and it is for good.
func test_naming_gates_covers_the_core_too() -> void:
	_gate(_planet("Veld"))
	_gate(_planet("Sun", Planet.PlanetType.SUN), true)
	_panel_in_tree()

	_run("PROGRESS", "GATES NAMED", 0)
	assert_int(_gs.progress.list(Progress.IDENTIFIED_GATES).size()).is_equal(2)
	assert_str(_read("PROGRESS", "GATES NAMED")).is_equal("2 / 2")

	# Nothing goes backwards: a named Gate stays named
	_run("PROGRESS", "GATES NAMED", -1)
	assert_str(_read("PROGRESS", "GATES NAMED")).is_equal("2 / 2")


## A running core stays running: LEFT on SRV-7 CORE puts nothing back cold.
func test_sr7_core_is_never_put_back_cold() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	_panel_in_tree()
	_run("PROGRESS", Names.STATION + " CORE", -1)
	assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).is_true()
	assert_str(_read("PROGRESS", Names.STATION + " CORE")).is_equal("ON")


func test_refill_ore_seams_clears_every_regrow_timer() -> void:
	_gs.spend_ore("Veld:0", 2)
	_panel_in_tree()
	_run("PROGRESS", "REFILL ORE SEAMS", 0)
	assert_int(_gs.ore_regrow_left("Veld:0")).is_equal(0)


func test_death_count_steps_and_floors_at_zero() -> void:
	_panel_in_tree()
	_run("PROGRESS", "DEATHS", 1)
	_run("PROGRESS", "DEATHS", 1)
	assert_int(_gs.death_count).is_equal(2)
	_run("PROGRESS", "DEATHS", -1)
	_run("PROGRESS", "DEATHS", -1)
	_run("PROGRESS", "DEATHS", -1)
	assert_int(_gs.death_count).is_equal(0)


# --- Ship --------------------------------------------------------------------

func test_no_damage_flag_stops_hits_landing() -> void:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	ship.add_to_group("ship")
	add_child(ship)
	ship.gs = auto_free(GameState.new()) as GameState
	_panel_in_tree()

	_run("SHIP", "NO DAMAGE", 1)
	ship.take_damage(500.0)
	assert_bool(ship.is_gone()).is_false()
	assert_float(ship.gs.cell.left).is_equal(ship.gs.cell.capacity)

	_run("SHIP", "NO DAMAGE", -1)
	ship.take_damage(10.0)
	assert_float(ship.gs.cell.left).is_less(ship.gs.cell.capacity)


func test_crash_deals_a_fatal_hit() -> void:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	ship.add_to_group("ship")
	add_child(ship)
	ship.dev_invulnerable = true
	_panel_in_tree()

	_run("SHIP", "CRASH", 0)
	assert_bool(ship.is_destroyed()).is_true()


func test_infinite_fuel_flag_leaves_the_tank_alone() -> void:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	ship.add_to_group("ship")
	add_child(ship)
	_panel_in_tree()

	_run("SHIP", "INFINITE FUEL", 1)
	var before := ship.drive.fuel
	ship.drive.tick(0.0, true)  # boost held with thrust on
	assert_bool(ship.drive.try_burn(1.0)).is_true()  # the engine still fires
	assert_float(ship.drive.fuel).is_equal(before)

	_run("SHIP", "INFINITE FUEL", -1)
	ship.drive.try_burn(1.0)
	assert_float(ship.drive.fuel).is_equal(before - ship.drive.burn_rate)


func test_stores_row_steps_and_floors_at_zero() -> void:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	ship.add_to_group("ship")
	add_child(ship)
	_panel_in_tree()

	_run("SHIP", "CREDITS", 0)
	assert_int(_gs.stores).is_equal(DevPanel.STORES_JUMP)
	_run("SHIP", "CREDITS", -1)
	assert_int(_gs.stores).is_equal(DevPanel.STORES_JUMP - DevPanel.STORES_STEP)

	_gs.stores = 10
	_run("SHIP", "CREDITS", -1)
	assert_int(_gs.stores).is_equal(0)


# --- Guards ------------------------------------------------------------------

## No ship in the tree (the start menu, a respawn in flight): the ship and warp
## sections come back empty instead of reaching through a null.
func test_sections_are_empty_without_a_ship() -> void:
	_panel_in_tree()
	assert_array(_panel._ship_rows()).is_empty()
	# Only the story warps, which start a new game rather than move the ship
	assert_array(_panel._warp_rows().map(func(r: Dictionary) -> String: return r["label"])) \
		.contains_exactly(["STORY: DAY 1", "STORY: DAY 2", "STORY: ORDINARY SHIFT", "STORY: HEADING", "STORY: REMINDER",
		"STORY: STONE OUT", "STORY: OPEN SHIFT", "STORY: POST-STORM", "STORY: HEADING + STORM", "STORM HITS"])


## It only opens during play, so it can't pause over the start menu.
func test_will_not_open_without_a_running_game() -> void:
	_panel_in_tree()
	assert_bool(_panel.can_open()).is_false()


# --- Day ---------------------------------------------------------------------

func test_the_day_rows_step_jump_and_reset_the_calendar() -> void:
	Calendar.restore(4)
	_panel_in_tree()
	_run("DAYS", "DAY", 1)
	assert_int(Calendar.day).is_equal(5)
	_run("DAYS", "DAY", -1)
	assert_int(Calendar.day).is_equal(4)
	_run("DAYS", "DAY +%d" % DevPanel.DAY_JUMP, 1)
	assert_int(Calendar.day).is_equal(4 + DevPanel.DAY_JUMP)
	assert_str(_read("DAYS", "DAY")).is_equal(str(4 + DevPanel.DAY_JUMP))
	_run("DAYS", "DAY", 0)
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY)


## MOSS's carrier (#351): the row forces it in or out whatever the day, and ENTER hands it
## back to its schedule.
func test_the_moss_row_forces_the_carrier_in_or_out() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	Calendar.restore(3)
	var station := auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	add_child(station)
	await get_tree().process_frame
	var carrier := MossCarrier.find(get_tree())
	assert_bool(carrier.present).is_false()
	_panel_in_tree()
	_run("DAYS", "MOSS", 1)
	assert_bool(carrier.is_parked()).override_failure_message("forced in, and parked at once").is_true()
	assert_str(_read("DAYS", "MOSS")).is_equal("IN (FORCED)")
	_run("DAYS", "MOSS", -1)
	assert_bool(carrier.present).is_false()
	_run("DAYS", "MOSS", 0)
	assert_int(MossCarrier.force).is_equal(MossCarrier.Force.AUTO)
	assert_str(_read("DAYS", "MOSS")).is_equal("OUT")
	Calendar.restore(Calendar.FIRST_DAY)


## With the home sky loaded: a row per sky event that names its next day and jumps to it.
## No whole-cycle row: the Kepler sky doesn't repeat within Calendar.MAX_LOOKAHEAD.
func test_the_day_rows_find_the_grand_alignment_and_jump_to_it() -> void:
	var system := (load("res://scenes/HomeSystem.tscn") as PackedScene).instantiate() as Node2D
	add_child(system)
	await get_tree().process_frame
	Calendar.restore(5)
	_panel_in_tree()
	assert_str(_read("DAYS", "GRAND ALIGNMENT")).is_equal("DAY %d" % Almanac.ALIGNMENT_DAY)
	_run("DAYS", "GRAND ALIGNMENT", 1)
	assert_int(Calendar.day).is_equal(Almanac.ALIGNMENT_DAY)
	assert_str(_read("DAYS", "GRAND ALIGNMENT")).is_equal("TODAY")
	system.free()
	Calendar.restore(Calendar.FIRST_DAY)


# --- The chart ---------------------------------------------------------------

## CHART ALL draws the whole chart; UNCHART takes the sightings and the Void back.
func test_chart_all_and_unchart() -> void:
	var sun := _planet("Sun", Planet.PlanetType.SUN)
	var veld := _planet("Veld")
	_panel_in_tree()

	_run("PROGRESS", "CHART ALL", 0)
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, sun.save_key())).is_true()
	assert_bool(_gs.progress.holds(Progress.SIGHTED_BODIES, veld.save_key())).is_true()
	assert_bool(_gs.progress.flagged(Progress.VOID_CHARTED)).is_true()

	_run("PROGRESS", "UNCHART", 0)
	assert_array(Array(_gs.progress.list(Progress.SIGHTED_BODIES))).is_empty()
	assert_bool(_gs.progress.flagged(Progress.VOID_CHARTED)).is_false()


# --- Story warps (#259) ------------------------------------------------------

## Main as far as the warps need it: a new game through the real Session at the stage
## asked for, with no ship to place.
const MAIN_SOURCE := """extends Node
var gs: GameState
var asked: Array = []
func start_game(stage := Progress.Stage.DAY_1, diagnose := true) -> void:
	asked.append([stage, diagnose])
	var session := Session.new(get_tree(), null, null, gs)
	await session.run(session.new_game(stage))
"""

func _main() -> Node:
	var script := GDScript.new()
	script.source_code = MAIN_SOURCE
	script.reload()
	var main := auto_free(Node.new()) as Node
	main.set_script(script)
	main.set("gs", _gs)
	main.add_to_group("main")
	add_child(main)
	return main


## Each story warp starts a new game at its stage, without the manual diagnostic: the
## prologue's days on a whole, running SRV-7, post-storm on the wreck.
func test_the_story_warps_start_a_new_game_at_their_stage() -> void:
	var main := _main()
	_panel_in_tree()
	var warps := {
		"STORY: DAY 1": Progress.Stage.DAY_1,
		"STORY: DAY 2": Progress.Stage.JOB,
		"STORY: ORDINARY SHIFT": Progress.Stage.ORDINARY,
		"STORY: HEADING": Progress.Stage.HEADING,
		"STORY: REMINDER": Progress.Stage.REMIND,
		"STORY: STONE OUT": Progress.Stage.STONE_OUT,
		"STORY: OPEN SHIFT": Progress.Stage.OPEN,
		"STORY: POST-STORM": Progress.Stage.POST_STORM,
	}
	for label in warps:
		_run("WARP", label, 0)
		await await_idle_frame()
		await await_idle_frame()
		var stage: Progress.Stage = warps[label]
		assert_array(main.get("asked").back()).is_equal([stage, false])
		assert_int(_gs.progress.stage()).override_failure_message(label).is_equal(stage)
		var prologue := stage != Progress.Stage.POST_STORM
		assert_bool(_gs.station_whole()).override_failure_message(label).is_equal(prologue)
		assert_bool(_gs.progress.flagged(Progress.CORE_STARTED)).override_failure_message(label).is_equal(prologue)
		assert_bool(RobotRadio.guide_awake).is_false()
		assert_bool(OddReturn.storm_on(_gs.progress)).override_failure_message(label).is_false()
	Calendar.restore(Calendar.FIRST_DAY)


## Day 3 no longer has the storm (#290): its own warp starts day 3 with the storm set to come,
## so the shower, the storm lines, the wake and the aftermath can still be played.
func test_the_storm_warp_starts_day_3_with_the_storm_on() -> void:
	var main := _main()
	_panel_in_tree()
	_run("WARP", "STORY: HEADING + STORM", 0)
	for i in 6:
		await await_idle_frame()
	assert_array(main.get("asked").back()).is_equal([Progress.Stage.HEADING, false])
	assert_int(_gs.progress.stage()).is_equal(Progress.Stage.HEADING)
	assert_bool(_gs.progress.flagged(Progress.STORM_ARMED)).is_true()
	assert_bool(OddReturn.storm_on(_gs.progress)).is_true()
	assert_bool(OddReturn.wake_pending(_gs.progress)).is_true()
	Calendar.restore(Calendar.FIRST_DAY)


## The TALLOW has no console now (#294): STORM HITS is the wake, only with the storm armed.
func test_storm_hits_is_the_wake_with_the_storm_armed() -> void:
	RobotRadio.reset()
	var odd := auto_free(OddReturn.new()) as OddReturn
	odd.set_process(false)
	add_child(odd)
	_panel_in_tree()
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_run("WARP", "STORM HITS", 0)
	assert_bool(_gs.progress.flagged(Progress.STORM_HIT)).override_failure_message("plain day 3: no storm").is_false()
	_gs.progress.flag(Progress.STORM_ARMED)
	_run("WARP", "STORM HITS", 0)
	assert_bool(_gs.progress.flagged(Progress.STORM_HIT)).is_true()
	assert_bool(RobotRadio.crew_off).is_true()
	assert_bool(StormAftermath.due(_gs.progress)).override_failure_message("flying out runs the aftermath").is_true()
	RobotRadio.reset()
	RobotRadio.guide_awake = false


# --- The Veld Gate's chunks (#371) ---------------------------------------------

## Chunks loose in the world, by id.
func _chunks() -> Array[int]:
	var out: Array[int] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.is_chunk() and not block.is_queued_for_deletion():
			out.append(block.chunk)
	out.sort()
	return out


func _fitted() -> Array[int]:
	var out: Array[int] = []
	for id in GateChunks.COUNT:
		if _gs.progress.holds(Progress.FITTED_STONES, str(id)):
			out.append(id)
	return out


func test_chunks_fitted_steps_through_the_order_and_powers_at_four() -> void:
	var veld := _gate(_planet("Veld"), false, true)
	veld.ensure_floater()
	_panel_in_tree()
	assert_str(_read("PROGRESS", "CHUNKS FITTED")).is_equal("0 / 4")

	# The floater first: its loose copy goes
	_run("PROGRESS", "CHUNKS FITTED", 1)
	assert_array(_fitted()).is_equal([GateChunks.FLOATER])
	assert_array(_chunks()).is_empty()

	# Stone 1 next, then a loose stone 2 goes as it is fitted
	_run("PROGRESS", "CHUNKS FITTED", 1)
	assert_array(_fitted()).is_equal([GateChunks.STONE_1, GateChunks.FLOATER])
	veld.spawn_loose_chunk(GateChunks.STONE_2)
	_run("PROGRESS", "CHUNKS FITTED", 1)
	assert_array(_chunks()).is_empty()
	assert_bool(veld.is_powered()).is_false()

	# The fourth powers it, as a real fit does
	RobotRadio.silence()
	_run("PROGRESS", "CHUNKS FITTED", 1)
	assert_str(_read("PROGRESS", "CHUNKS FITTED")).is_equal("4 / 4")
	assert_bool(veld.is_powered()).is_true()
	_run("PROGRESS", "CHUNKS FITTED", 1)  # capped at four
	assert_int(_fitted().size()).is_equal(4)

	# Below four the ring goes dark again; at none the floater is back
	_run("PROGRESS", "CHUNKS FITTED", -1)
	assert_array(_fitted()).is_equal([GateChunks.STONE_1, GateChunks.STONE_2, GateChunks.FLOATER])
	assert_bool(veld.is_powered()).is_false()
	for i in 4:
		_run("PROGRESS", "CHUNKS FITTED", -1)
	assert_str(_read("PROGRESS", "CHUNKS FITTED")).is_equal("0 / 4")
	assert_array(_chunks()).is_equal([GateChunks.FLOATER])

	# ENTER fits all four
	_run("PROGRESS", "CHUNKS FITTED", 0)
	assert_int(_fitted().size()).is_equal(4)
	assert_bool(veld.is_powered()).is_true()
	assert_array(_chunks()).is_empty()


func test_spawn_chunk_spawns_the_lowest_one_not_already_out() -> void:
	var veld := _gate(_planet("Veld"), false, true)
	veld.ensure_floater()  # the floater is already out
	_gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))
	_panel_in_tree()

	_run("PROGRESS", "SPAWN CHUNK AT VELD GATE", 0)
	# Stone 2 is never spawned: it lives in its boulder (Gate.ensure_stone_2)
	assert_array(_chunks()).is_equal([GateChunks.STONE_3, GateChunks.FLOATER])
	# Loose, just outside its own hole
	var spawned: ScrapBlock = null
	for node in get_tree().get_nodes_in_group("freight"):
		if node is ScrapBlock and (node as ScrapBlock).chunk == GateChunks.STONE_3:
			spawned = node
	assert_bool(spawned.lodged).is_false()
	var hole := veld.hole_for(GateChunks.STONE_3)
	assert_float(spawned.global_position.distance_to(hole.global_position)).is_less(140.0)
	assert_float(spawned.global_position.distance_to(veld.global_position)).is_greater(Gate.RADIUS)

	# Every chunk it spawns is out: nothing more, and the note says so
	_run("PROGRESS", "SPAWN CHUNK AT VELD GATE", 0)
	assert_int(_chunks().size()).is_equal(2)
	var note := ""
	for row in _panel._progress_rows():
		if row["label"] == "SPAWN CHUNK AT VELD GATE":
			note = row["note"]
	assert_str(note).contains("already loose")


func test_spawn_chunk_skips_stone_1_while_it_is_still_in_the_tallow() -> void:
	var veld := _gate(_planet("Veld"), false, true)
	veld.ensure_floater()  # the floater is already out
	_panel_in_tree()

	_run("PROGRESS", "SPAWN CHUNK AT VELD GATE", 0)
	assert_array(_chunks()).is_equal([GateChunks.STONE_3, GateChunks.FLOATER])  # stone 2 lives in its rock

	# Out of the TALLOW (towed and let go somewhere, then lost): now it can be spawned
	_gs.progress.mark(Progress.ARTIFACT_OUT, "tallow")
	_run("PROGRESS", "SPAWN CHUNK AT VELD GATE", 0)
	assert_array(_chunks()).is_equal([GateChunks.STONE_1, GateChunks.STONE_3, GateChunks.FLOATER])


func test_spawn_chunk_says_stone_1_is_still_in_the_tallow() -> void:
	_gate(_planet("Veld"), false, true)
	for id in [GateChunks.STONE_2, GateChunks.STONE_3, GateChunks.FLOATER]:
		_gs.progress.mark(Progress.FITTED_STONES, str(id))
	_panel_in_tree()

	_run("PROGRESS", "SPAWN CHUNK AT VELD GATE", 0)
	assert_array(_chunks()).is_empty()
	var note := ""
	for row in _panel._progress_rows():
		if row["label"] == "SPAWN CHUNK AT VELD GATE":
			note = row["note"]
	assert_str(note).contains("stone 1 is still in the TALLOW")


# --- The CALLOW's seed drawer --------------------------------------------------------

func _seed_drawers() -> Array[ScrapBlock]:
	var out: Array[ScrapBlock] = []
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.seeds and not block.is_queued_for_deletion():
			out.append(block)
	return out


## SPAWN SEED DRAWER brings the one there is to the nose, out of its pod, and only makes one
## when there is none; CALLOW POD parks nose-on to its Lug.
func test_the_seed_drawer_is_warped_to_and_brought_to_the_nose() -> void:
	var pod := auto_free(CallowPod.new()) as CallowPod
	_planet("Veld").add_child(pod)
	pod.ensure_drawer()
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	add_child(ship)
	_panel_in_tree()

	_run("WARP", "CALLOW POD (SEED DRAWER)", 0)
	var drawer := _seed_drawers()[0]
	assert_float(ship.to_global(Ship.NOSE).distance_to(drawer.lug_global())).is_less(Freight.MAGNET_RANGE)
	assert_float(Vector2.RIGHT.rotated(ship.rotation).dot(drawer.lug_facing_global())).is_equal_approx(-1.0, 0.001)

	ship.global_position = Vector2(5000, 5000)
	_run("SHIP", "SPAWN SEED DRAWER", 0)
	assert_int(_seed_drawers().size()).is_equal(1)
	assert_bool(drawer.lodged).is_false()
	assert_float(ship.to_global(Ship.NOSE).distance_to(drawer.lug_global())).is_less(10.0)

	Freight.clear_all(get_tree())
	_run("SHIP", "SPAWN SEED DRAWER", 0)
	assert_int(_seed_drawers().size()).is_equal(1)
	Freight.clear_all(get_tree())
	NavSystem.track_home()


## SEEDS IN THE BAY and SEED BUMPS set up the trade's two facts without the tow: the count
## follows the drawer into the bay, and OFF starts the drawer over in its pod.
func test_the_seeds_go_in_the_bay_and_back_with_their_bumps() -> void:
	var pod := auto_free(CallowPod.new()) as CallowPod
	_planet("Veld").add_child(pod)
	pod.ensure_drawer()
	_panel_in_tree()
	_run("PROGRESS", "SEED BUMPS", 1)
	_run("PROGRESS", "SEED BUMPS", 1)
	assert_int(_seed_drawers()[0].bumps).is_equal(2)

	_run("PROGRESS", "SEEDS IN THE BAY", 1)
	assert_int(_seed_drawers().size()).is_equal(0)
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).is_true()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_FOUND)).is_true()
	assert_int(_gs.progress.seed_bumps()).is_equal(2)
	_run("PROGRESS", "SEED BUMPS", 1)
	assert_int(_gs.progress.seed_bumps()).is_equal(3)
	assert_str(_read("PROGRESS", "SEED BUMPS")).is_equal("3")
	_run("PROGRESS", "SEED BUMPS", 0)
	assert_int(_gs.progress.seed_bumps()).is_equal(0)

	_run("PROGRESS", "SEEDS IN THE BAY", -1)
	assert_int(_seed_drawers().size()).is_equal(1)
	assert_object(_seed_drawers()[0].lodged_in).is_same(pod)
	assert_str(_read("PROGRESS", "SEED BUMPS")).is_equal("0")
	Freight.clear_all(get_tree())


## SEEDS TRADED swaps MOSS's stone for the seeds without the talk, and undoes it. Stone 3 off
## his berth counts as out: SPAWN CHUNK makes no second one.
func test_the_seeds_are_traded_and_untraded() -> void:
	var station := auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	add_child(station)
	var veld := _gate(_planet("Veld"), false, true)
	veld.ensure_floater()
	await get_tree().process_frame
	_panel_in_tree()
	_run("PROGRESS", "SEEDS TRADED", 1)
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).is_true()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_TRADED)).is_true()
	assert_object(MossCarrier.find_stone(get_tree()).lodged_in).is_same(MossCarrier.find(get_tree()))
	_run("PROGRESS", "SPAWN CHUNK AT VELD GATE", 0)
	assert_int(_chunks().count(GateChunks.STONE_3)).is_equal(1)

	_run("PROGRESS", "SEEDS TRADED", -1)
	assert_bool(_gs.progress.flagged(Progress.SEEDS_TRADED)).is_false()
	assert_bool(_gs.progress.flagged(Progress.SEEDS_HELD)).override_failure_message("he can be asked again").is_true()
	assert_object(MossCarrier.find_stone(get_tree())).is_null()
	Freight.clear_all(get_tree())
