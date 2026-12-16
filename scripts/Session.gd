extends RefCounted
class_name Session

## Brings a clone up: the one pipeline behind every way the game puts the ship in the world.
## Each way in is a Launch, a small description of how it differs; the pipeline around it,
## and its order, is always this:
##
##   reset -> cover -> unpause, a frame -> world restored -> ship placed -> uncover
##     -> live (Main: PLAYING) -> EventBus.ship_respawned -> save -> wake from black
##
## The world is restored before the ship is placed: a resumed save has to put the orbits
## back before any dock on them is found. The save comes last, after the respawn has been
## announced, so it records the world every listener has already reacted to (and no save
## ever holds a clone the game hasn't announced).
##
## A RefCounted Main drives, not a node or an autoload: it holds no state between launches,
## and a test can build one around a bare ship with a quiet Screen and its own save.
## Every way in runs through it: new_game(), resume(), relaunch() and tow().

## Emitted once the clone is up and uncovered, just before the respawn is announced. Main
## goes to PLAYING on it.
signal live

## How one way of bringing a clone up differs from the others. Every step may await.
class Launch extends RefCounted:
	## Whether the boot terminal covers this spawn (a powered SRV-7); otherwise the dark does.
	var boots := false
	## Before anything shows: put the ship and anything the clone doesn't keep back.
	var reset: Callable = func() -> void: pass
	## Put the world the clone wakes into in place, and say so.
	var restore_world: Callable = func() -> void: pass
	## Put the ship where it comes up.
	var place_ship: Callable = func() -> void: pass

## What the player sees while the ship is placed. This one shows nothing and never wakes
## (tests); Main's covers the spawn with the boot terminal or the dark.
class Screen extends RefCounted:
	## Hide the spawn; returns whether the boot terminal is what hides it.
	func cover(_boots: bool) -> bool:
		return false

	## Take the cover away; `wake` leaves the dark up for wake_up().
	func uncover(_booting: bool, _wake: bool) -> void:
		pass

	## Whether this launch wakes up out of the dark.
	func wakes() -> bool:
		return false

	## Hold the dark for a beat, then bring the world up.
	func wake_up() -> void:
		pass

## A launch is under way (run): from its start until the clone is live. The ship leaving a
## derelict meanwhile (InteriorHost.leave) is the launch clearing the way, not the pilot
## flying out (StormAftermath waits for the respawn instead).
static var _launching := false

var _tree: SceneTree
var _ship: Ship
var _spawner: ShipSpawner
var _gs: GameState
var _screen: Screen
## What the last tow() took from the Stores.
var tow_cost := 0
## (gs, ship) -> void. Save.save in the game.
var _save: Callable


func _init(tree: SceneTree, ship: Ship, spawner: ShipSpawner, gs: GameState, screen: Screen = null, save := Callable()) -> void:
	_tree = tree
	_ship = ship
	_spawner = spawner
	_gs = gs
	_screen = screen if screen else Screen.new()
	_save = save if save.is_valid() else func(state: GameState, ship_: Ship) -> void: Save.save(state, ship_)


## Bring a clone up as `launch` describes. A ship inside a derelict is brought out first
## (InteriorHost.leave), so every launch starts from the world, thawed.
func run(launch: Launch) -> void:
	_launching = true
	_tree.call_group("interior_host", "leave")
	await launch.reset.call()
	var polygon := _ship.ship_polygon if _ship else null
	if polygon:
		polygon.visible = false  # never seen where it was before it is placed
	var wake := _screen.wakes()
	var booting := _screen.cover(launch.boots)
	_tree.paused = false  # the spawner needs physics
	await _tree.process_frame

	await launch.restore_world.call()
	await launch.place_ship.call()

	await _screen.uncover(booting, wake)
	if polygon:
		polygon.visible = true
	_tree.paused = false
	_launching = false
	live.emit()
	EventBus.ship_respawned.emit()
	if _gs and _ship:
		_save.call(_gs, _ship)
	if wake:
		await _screen.wake_up()


## A new game: the world as the scene starts it, nothing earned, and the story at `stage`
## (Progress.Stage). A new game opens on the prologue, DAY_1: SRV-7 whole and running
## (GameState.make_station_intact), its core started with no cold start, so UNIT-7 stays
## asleep; the ship docked at the station's port, and the boot terminal covers the spawn.
## The prologue's later stages (the dev panel's warps) are the same on a later day, with what
## the story would have given the pilot by then (Mornings.seed_for, day_for).
## POST_STORM is the game as it opened before the prologue (the station wrecked, see
## GameState.wreck_station): the ship adrift outside SRV-7 with its dock's arm still in, SRV-7
## dark, so nothing boots and the dark covers the spawn. Either way the planets are
## announced before the ship is placed, as on a resume; EncounterField waits for the respawn
## to load the cells around the ship.
func new_game(stage := Progress.Stage.DAY_1) -> Launch:
	var launch := Launch.new()
	var prologue := stage != Progress.Stage.POST_STORM
	launch.boots = prologue  # only the prologue's SRV-7 is running
	launch.reset = func() -> void:
		_clear_world()
		if _gs:
			_gs.reset_all_state()
			Mornings.seed_for(_gs.progress, stage)
			_gs.progress.set_stage(stage)
			Gear.start(_gs.progress)
			_gs.sync_cell()
			if prologue:
				_gs.make_station_intact()
		RobotRadio.reset()
		RobotRadio.guide_awake = false  # UNIT-7 sleeps through the prologue and the wreck's dark
		var field := EncounterField.get_instance(_tree)
		if field:
			field.reset()
		# Every body where the scene starts it, on the prologue's own day
		Calendar.restore(Mornings.day_for(stage))
		Rest.clear()
		if _ship:
			_ship.reset_to_initial_state()
	launch.restore_world = func() -> void:
		EventBus.planets_restored.emit()
		if _gs and not prologue:
			_gs.open_ship_log()
	launch.place_ship = func() -> void:
		if not _spawner:
			return
		# The planets were announced with the ship still where the last game left it. One they took
		# it to be in orbit of pushes its station out, and the dock would be read from there
		PlanetDescent.set_orbits(_tree, [])
		var station := await _spawner.find_home_station()
		if not station:
			push_warning("Session: no home station for a new game")
		elif prologue:
			await _spawner.spawn_docked_at(station)
		else:
			await _spawner.spawn_adrift(station)
	return launch


## Continue the save in `saved` (the game save when null): read once, here at the start, so
## nothing written to the file while the load runs (docking saves) changes what comes back. Only
## the ledger is read as it stands (Save.load_into). The world comes back in the order
## it depends on: the save's state, then its wrecks and Freight swapped in in one step (so no
## save in between can drop them), the deep-space field, the day (which places every body), and only then are the
## planets announced; a physics frame settles them before the ship is placed. A ship saved
## in flight comes back where it was, heading and speed the same, in the orbit it was in and
## carrying what it had clamped; one saved docked comes home, and so does one from before saves
## said which (SaveSnapshot.in_flight). A save made with the ship inside a derelict (SaveSnapshot.aboard) comes back in flight
## at rest outside its breach (BigDerelict.breach_park), never inside. It boots if the save's
## SRV-7 is powered, which the ledger says before anything loads.
func resume(saved: SaveSnapshot = null) -> Launch:
	if saved == null:
		saved = Save.snapshot()
	var launch := Launch.new()
	launch.boots = _gs != null and _gs.progress.resumed().flagged(Progress.CORE_STARTED)
	# Handed from restore_world to place_ship (a lambda can't reassign a captured local)
	var held := {"clamped": null}
	launch.restore_world = func() -> void:
		if _gs and _ship:
			Save.load_into(_gs, _ship, saved)
			_clear_world()
			var world := _ship.get_parent()
			DerelictShip.restore_all(world, _ship.ship_polygon, saved.derelicts())
			# Freight decides which rows come back: none for a Section the ledger holds as seated
			held.clamped = Freight.restore_all(world, saved.freight(), _gs.progress)
		var field := EncounterField.get_instance(_tree)
		if field:
			field.restore(saved.encounters())
		Calendar.restore(saved.day())
		Rest.clear()
		EventBus.planets_restored.emit()
		await _tree.physics_frame
	launch.place_ship = func() -> void:
		if not _spawner:
			return
		var clamped: Variant = held.clamped
		var orbits: Variant = saved.orbits()
		if orbits != null:
			PlanetDescent.set_orbits(_tree, [])
		if clamped != null:
			await _spawner.spawn_in_flight(saved.spawn_position(), saved.spawn_rotation(), saved.spawn_velocity())
			if is_instance_valid(clamped) and not _ship.carry(clamped, true):
				Freight.unpack_stack(clamped)
		elif saved.aboard() != "":
			var at := Transform2D(saved.spawn_rotation(), saved.spawn_position())
			var d := BigDerelict.find_by_key(_tree, saved.aboard())
			if d:
				at = d.breach_park()
			await _spawner.spawn_in_flight(at.origin, at.get_rotation(), Vector2.ZERO)
		elif saved.in_flight():
			await _spawner.spawn_in_flight(saved.spawn_position(), saved.spawn_rotation(), saved.spawn_velocity())
		else:
			if saved.dockable_key() == "":
				PlanetDescent.set_orbits(_tree, [])  # not coming back to where it was: see new_game
			await _spawner.spawn_home(saved)
		if orbits != null:
			PlanetDescent.set_orbits(_tree, orbits)
	return launch


## The ship was lost (destroyed, or taken by the Void) and the next clone comes up at
## home, on the next day: the bodies are placed for it and the rings refill as any day
## does (Calendar.end_day), before the ship is placed at its dock's new position. Nothing
## else is rebuilt. The clone keeps its fitted spec and Stores, and starts a full cell.
func relaunch() -> Launch:
	var launch := Launch.new()
	launch.boots = StationPower.is_powered(_gs)
	launch.reset = func() -> void:
		if _ship:
			_ship.relaunch()
		if _gs:
			_gs.cell.refill()  # the new clone comes up on a full cell
	launch.restore_world = func() -> void:
		Calendar.end_day()
	launch.place_ship = func() -> void:
		if _spawner:
			PlanetDescent.set_orbits(_tree, [])  # lost in orbit, home is not: see new_game
			await _spawner.spawn_home(Save.snapshot())
	return launch


## The cell's reserve ran out (Cell.depleted) and SRV-7 tows the ship home: the same clone,
## so unlike a relaunch it keeps the fitted spec and its tank. Any Freight on the nose,
## stack and all, is let go where the ship died: a story piece waits out there to be fetched,
## and plain cargo is gone with the night (Freight.is_lost_cargo). The day ends as any does (Calendar.end_day) and the cell comes up at
## Cell.BAD_SLEEP, the night on the reserve; the tow costs Economy.TOW_COST Stores (never
## below 0), and the log says so. Home is the dock, as for a relaunch.
##
## With the crew gone (`crew` false: Progress.crew_about) nobody tows it: UNIT-7 limps it home
## on its own charge. That costs no Stores, but the cell only comes up at Cell.LIMP_SLEEP.
##
## The boot terminal never covers it: the ride home is what the pilot sees instead (Main).
func tow(crew := true) -> Launch:
	var launch := Launch.new()
	launch.reset = func() -> void:
		if _ship:
			_ship.let_go_all()  # let go where the ship died, stack and all (plain cargo is lost overnight)
			_ship.tow_reset()
	launch.restore_world = func() -> void:
		Calendar.end_day()
		if _gs:
			# GameState refills on the day's start already; a bare one (tests) has no ear
			_gs.cell.refill(Cell.BAD_SLEEP if crew else Cell.LIMP_SLEEP)
			if crew:
				tow_cost = mini(Economy.TOW_COST, _gs.stores)
				_gs.stores -= tow_cost
				_gs.write_log(ShipLog.SYS, Names.STATION + " TOW", "HOME -%d CR" % tow_cost, ShipLog.WARN)
			else:
				_gs.write_log(ShipLog.SYS, Names.GUIDE_SHOWN, "BROUGHT HOME", ShipLog.WARN)
	launch.place_ship = func() -> void:
		if _spawner:
			PlanetDescent.set_orbits(_tree, [])  # lost in orbit, home is not: see new_game
			# SRV-7 itself, wherever the ship last docked: that is where it is taken
			var station := await _spawner.find_home_station()
			if station:
				await _spawner.spawn_docked_at(station)
			else:
				await _spawner.spawn_home(Save.snapshot())
	return launch


## Whether a launch is bringing a clone up right now (run).
static func is_launching() -> bool:
	return _launching


## Everything a new game or a load replaces: abandoned ships, every piece of Freight (the
## one on the ship's nose included).
func _clear_world() -> void:
	DerelictShip.clear_all(_tree)
	Freight.clear_all(_tree)
