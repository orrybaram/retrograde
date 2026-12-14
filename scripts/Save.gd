extends Node
class_name Save

## Static save/load helpers using ConfigFile. What is in a save, and where, is SaveSnapshot's:
## it reads the file, this writes it. Which file is the game save is Pilots' (Pilots.save_path),
## and `path` defaults to it in everything here that takes one.
## Serializes GameState (Stores, death count), Ship stats (fuel),
## the day (Calendar) and the Aux cell (Cell), dug-out ore seams (days until they
## refill), the Progress ledger (every Record, see Progress.FileStore for where each kind
## goes), which radio tips were seen, what waits in SRV-7's Cradle, the ship's log, and every piece of
## Freight, where it is (a load clamped to the ship puts the ship back in flight with it on
## the nose, see Session.resume), and the story's stage (Progress.STAGE; a save without
## one predates the prologue and loads POST_STORM) with the prologue's tally (Progress.TALLY).

## `path` defaults to the game save.
static func save(gs: GameState, ship: Ship, path: String = "") -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", gs.stores)
	cfg.set_value("stats", "death_count", gs.death_count)
	cfg.set_value(SaveSnapshot.PILOT_SECTION, SaveSnapshot.SAVED_AT_KEY, Time.get_unix_time_from_system())
	if ship:
		cfg.set_value("stats", "fuel", ship.drive.fuel)
		cfg.set_value("stats", "max_fuel", ship.drive.max_fuel)
		# Save spawn position and rotation (for docked state)
		cfg.set_value("stats", "spawn_position_x", ship.global_position.x)
		cfg.set_value("stats", "spawn_position_y", ship.global_position.y)
		cfg.set_value("stats", "spawn_rotation", ship.rotation)
		cfg.set_value("stats", "spawn_velocity_x", ship.linear_velocity.x)
		cfg.set_value("stats", "spawn_velocity_y", ship.linear_velocity.y)
		# Aboard a derelict: the ship is saved outside the breach, at rest, and a load
		# brings it back there (Session.resume), never inside
		var aboard := _aboard_key(ship)
		cfg.set_value("stats", SaveSnapshot.ABOARD_KEY, aboard)
		if aboard != "":
			var parked: Transform2D = ship.state_machine.current_state.park()
			cfg.set_value("stats", "spawn_position_x", parked.origin.x)
			cfg.set_value("stats", "spawn_position_y", parked.origin.y)
			cfg.set_value("stats", "spawn_rotation", parked.get_rotation())
			cfg.set_value("stats", "spawn_velocity_x", 0.0)
			cfg.set_value("stats", "spawn_velocity_y", 0.0)
		
		# Save dockable identifier if ship is docked
		var dockable_key = _get_dockable_key_from_ship(ship)
		if dockable_key != "":
			cfg.set_value("stats", "docked_at", dockable_key)
		else:
			cfg.set_value("stats", "docked_at", "")
		var machine := ship.get_node_or_null("StateMachine") as StateMachine
		cfg.set_value("stats", SaveSnapshot.IN_FLIGHT_KEY, machine != null and not machine.current_state is DockingState and not ship.is_gone())
		if ship.is_inside_tree():
			cfg.set_value("stats", SaveSnapshot.ORBITS_KEY, PlanetDescent.in_orbit(ship.get_tree()))
			cfg.set_value(SaveSnapshot.PILOT_SECTION, SaveSnapshot.PLACE_KEY, Whereabouts.of(ship))

	# Abandoned ships, and every piece of Freight
	if ship and ship.is_inside_tree():
		cfg.set_value("wreck", "derelicts", DerelictShip.snapshot_all(ship.get_tree()))
		cfg.set_value("wreck", "freight", Freight.snapshot_all(ship.get_tree()))

	# The day is where every body is: each orbit is a function of it (OrbitalMotion)
	cfg.set_value(SaveSnapshot.CALENDAR_SECTION, SaveSnapshot.CALENDAR_DAY_KEY, Calendar.day)
	cfg.set_value(SaveSnapshot.CELL_SECTION, SaveSnapshot.CELL_LEFT_KEY, gs.cell.left)
	cfg.set_value(SaveSnapshot.CELL_SECTION, SaveSnapshot.CELL_RESERVE_KEY, gs.cell.reserve)

	cfg.set_value(SaveSnapshot.RADIO_SECTION, SaveSnapshot.RADIO_SEEN_KEY, RobotRadio.seen_ids())
	cfg.set_value(SaveSnapshot.ORE_SECTION, SaveSnapshot.ORE_REGROW_KEY, gs.spent_ore.duplicate())
	for kind in Progress.KINDS:
		Progress.FileStore.put(cfg, kind, gs.progress.list(kind))
	# Where the story stands: a save without it predates the prologue, and loads POST_STORM
	Progress.FileStore.put(cfg, Progress.STAGE, PackedStringArray([Progress.Stage.keys()[gs.progress.stage()]]))
	# What the pilot delivered on each prologue day, for roll call's tally
	Progress.FileStore.put(cfg, Progress.TALLY, gs.progress.tally_keys())
	Progress.FileStore.put(cfg, Progress.BANKED, gs.progress.banked_keys())
	Progress.FileStore.put(cfg, Progress.SEED_BUMPS, gs.progress.seed_bump_keys())
	cfg.set_value(SaveSnapshot.SECTION_SECTION, SaveSnapshot.SECTION_CRADLE_KEY, gs.cradled)
	cfg.set_value(SaveSnapshot.SHIP_LOG_SECTION, SaveSnapshot.SHIP_LOG_ENTRIES_KEY, gs.ship_log.to_array())
	cfg.set_value(SaveSnapshot.SHIP_LOG_SECTION, SaveSnapshot.SHIP_LOG_TIME_KEY, gs.mission_time)
	if ship and ship.is_inside_tree():
		var boot_log := ship.get_tree().get_first_node_in_group("boot_log") as BootLog
		cfg.set_value(SaveSnapshot.OPENING_SECTION, SaveSnapshot.DIAGNOSTIC_OWED_KEY, boot_log != null and boot_log.is_owed())

	# Deep space doesn't refill, so remember which slots have already been stripped. Where
	# its rings stand is the day's (EncounterField.band_rotation): a save from before days
	# also kept an `elapsed` ring clock here, which nothing reads.
	if ship and ship.is_inside_tree():
		var field := EncounterField.get_instance(ship.get_tree())
		if field:
			var encounters := field.snapshot()
			cfg.set_value(SaveSnapshot.ENCOUNTER_SECTION, SaveSnapshot.ENCOUNTER_CONSUMED_KEY, encounters["consumed"])
			cfg.set_value(SaveSnapshot.ENCOUNTER_SECTION, SaveSnapshot.ENCOUNTER_CLAIMED_KEY, encounters["claimed"])

	return cfg.save(_file(path))

## The derelict the ship is inside, by its key (BoardedState.aboard_key), or "".
## Asked by duck type, so this file names no ship state it doesn't already.
static func _aboard_key(ship: Ship) -> String:
	var machine := ship.get_node_or_null("StateMachine") as StateMachine
	var state: Node = machine.current_state if machine else null
	if state and state.has_method("aboard_key") and state.has_method("park"):
		return state.aboard_key()
	return ""

## The save file at `path`, or the game save when none is given.
static func _file(path: String) -> String:
	return path if path != "" else Pilots.save_path()

## Writes only the radio show-once flags into an existing save, keeping the rest.
## With no save yet this does nothing (a flags-only file would enable CONTINUE);
## the next full save() writes them. `path` is the save file (RobotRadio.save_path).
static func save_radio_seen(ids: PackedStringArray, path: String) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	cfg.set_value(SaveSnapshot.RADIO_SECTION, SaveSnapshot.RADIO_SEEN_KEY, ids)
	cfg.save(path)

## Writes only the spent-ore regrow timers into an existing save, keeping the rest. With no
## save yet this does nothing; the next full save() writes them.
static func save_ore_regrowth(spent: Dictionary, path: String = "") -> void:
	var file := _file(path)
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	cfg.set_value(SaveSnapshot.ORE_SECTION, SaveSnapshot.ORE_REGROW_KEY, spent.duplicate())
	if cfg.has_section_key(SaveSnapshot.ORE_SECTION, SaveSnapshot.ORE_REGROW_SECONDS_KEY):
		cfg.erase_section_key(SaveSnapshot.ORE_SECTION, SaveSnapshot.ORE_REGROW_SECONDS_KEY)
	cfg.save(file)

## Writes whether the diagnostic is still owed into an existing save the moment it passes,
## so quitting before the next full save doesn't run it again. With no save yet this does
## nothing.
static func save_diagnostic_owed(owed: bool, path: String = "") -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return
	cfg.set_value(SaveSnapshot.OPENING_SECTION, SaveSnapshot.DIAGNOSTIC_OWED_KEY, owed)
	cfg.save(_file(path))

## Writes what is waiting in SRV-7's Cradle into an existing save the moment it changes,
## in flight: the Components in it, and the saved Freight without any of them,
## so a reload never brings one back loose as well as in the Cradle. With no save yet this
## does nothing; the next full save() writes it.
static func save_cradled(ids: PackedStringArray, path: String = "") -> void:
	var file := _file(path)
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	cfg.set_value(SaveSnapshot.SECTION_SECTION, SaveSnapshot.SECTION_CRADLE_KEY, ids)
	var rows: Array = cfg.get_value("wreck", "freight", [])
	cfg.set_value("wreck", "freight", rows.filter(func(row): return not (row is Dictionary and row.get("component", "") in ids)))
	cfg.save(file)

## Writes a scrap block's delivery (ScrapIntake) into an existing save the moment it goes
## in, in flight: the Stores, and the saved Freight as it now stands, without the block,
## so a reload never pays it twice or brings it back loose. With no save yet this does
## nothing; the next full save() writes it.
static func save_delivery(stores: int, tree: SceneTree, path: String = "") -> void:
	var file := _file(path)
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	cfg.set_value("stats", "stores", stores)
	cfg.set_value("wreck", "freight", Freight.snapshot_all(tree))
	# `stores` already holds an old save's hold (load_into paid it out): drop the hold so
	# the next load can't pay it again
	if cfg.has_section("cargo"):
		cfg.erase_section("cargo")
	if cfg.has_section_key("wreck", "gems"):
		cfg.erase_section_key("wreck", "gems")
	cfg.save(file)

## Helper function to get a unique key for a planet
## Uses planet name, and for moons includes parent name
static func _get_planet_key(planet: Planet) -> String:
	if not planet:
		return ""
	
	var planet_name = planet.name
	if planet_name == "":
		return ""
	
	# Check if this is a moon (has a parent planet)
	var parent = planet.get_parent()
	if parent is Planet:
		var parent_planet = parent as Planet
		var parent_name = parent_planet.name
		if parent_name != "":
			return parent_name + "/" + planet_name
	
	return planet_name

## Put what `saved` holds into `gs` and `ship`. A save that wasn't there changes nothing.
static func load_into(gs: GameState, ship: Ship, saved: SaveSnapshot) -> void:
	if not saved.found:
		return
	
	gs.stores = saved.stores()
	gs.death_count = saved.death_count()
	RobotRadio.load_seen(saved.radio_seen())
	# Surveys are not kept: an old save's planetary scans stay behind, so its seams stay
	# dormant with everyone else's.
	gs.scanned_planets.clear()
	gs.spent_ore = saved.ore_regrowth()
	# Every Record comes back from the ledger's own store, then an old save's half-seated
	# lit station is made whole (GameState.repair_station). Read live, not from `saved`: the
	# world has run a frame since the load started, and a fact marked in it is in the Store
	gs.progress = gs.progress.resumed()
	gs.repair_station()
	gs.cradled = saved.cradled()
	gs.ship_log = ShipLog.from_array(saved.ship_log_entries())
	gs.mission_time = saved.mission_time()
	# Quietly: a pilot saved tired is not a fresh warning. After the ledger, which says how big
	# the cell is.
	gs.cell.restore(saved.cell_left(gs.cell.capacity), saved.cell_reserve())
	# The prologue's SRV-7 runs with UNIT-7 still asleep: only after the storm does a
	# running core mean it is awake. Woken in the derelict (the storm hit), it is awake
	# whatever the core, and the crew channel stays cut.
	var storm_hit := gs.progress.flagged(Progress.STORM_HIT)
	RobotRadio.guide_awake = storm_hit or (gs.progress.flagged(Progress.CORE_STARTED) and not gs.progress.in_prologue())
	RobotRadio.crew_off = storm_hit
	RobotRadio.crew_signal = 0.0 if storm_hit else 1.0
	
	# A save from when the ship had a hold: there is nowhere to put its gems now, so what
	# they were worth is paid into the Stores (the next save drops the section).
	gs.stores += saved.old_hold_value()
	
	# Load the fuel. An old save's bought upgrades are ignored: the ship's limits are
	# fixed, so a fuller tank is clamped back down to them. An old save's hull_strength /
	# max_hull are ignored too: there is no hull (a hit costs the Aux cell).
	if ship:
		# Restored quietly (clamped to the tank): a load is not the tank changing, and the
		# radio would take a low tank for a fresh warning. The HUD reads it every frame.
		ship.drive.restore(saved.fuel(ship.drive.max_fuel))
		ship.refit(gs)

## Get dockable key from ship's current state
## Returns empty string if ship is not docked
static func _get_dockable_key_from_ship(ship: Ship) -> String:
	if not ship:
		return ""
	
	# Both docked states hold what the ship is clamped to: a port, or a Gate.
	var state_machine = ship.get_node_or_null("StateMachine") as StateMachine
	if not state_machine:
		return ""
	
	var current_state = state_machine.current_state
	var locked_dockable: Node2D = null
	if current_state is LandedState:
		locked_dockable = (current_state as LandedState).locked_dockable
	elif current_state is GateDockedState:
		locked_dockable = (current_state as GateDockedState).locked_dockable
	if not locked_dockable or not is_instance_valid(locked_dockable):
		return ""
	
	return _get_dockable_key(locked_dockable)

## Get a unique key for a dockable entity
## Format: "PlanetName/SpacePort" or "PlanetName/SpaceStation/SpacePort" or "ParentPlanet/MoonName/SpacePort"
static func _get_dockable_key(dockable: Node2D) -> String:
	if not dockable or not is_instance_valid(dockable):
		return ""
	
	# Build path from dockable up to planet
	var path_parts: Array[String] = []
	var current: Node = dockable
	
	# Walk up the tree to find the planet, collecting node names
	while current:
		if current is Planet:
			# Found the planet - get its key (handles moons)
			var planet_key = _get_planet_key(current as Planet)
			if planet_key == "":
				return ""
			# Build full path: planet_key/path_to_dockable
			path_parts.reverse()
			return planet_key + "/" + "/".join(path_parts)
		else:
			# Add this node's name to path
			if current.name != "":
				path_parts.append(current.name)
		current = current.get_parent()
	
	return ""

## Find a dockable entity by its key
## Returns the dockable Node2D if found, null otherwise
static func find_dockable_by_key(tree: SceneTree, dockable_key: String) -> Node2D:
	if dockable_key == "":
		return null
	
	# Split the key into parts. Saves from before SRV-7 was rebuilt name its port on the old
	# dock arm
	var parts = dockable_key.replace("DockArm/Slide/SpacePort", "PilotPad/SpacePort").split("/")
	if parts.size() < 2:
		return null
	
	# Find the planet (could be "PlanetName" or "ParentPlanet/MoonName")
	var planets = tree.get_nodes_in_group("planets")
	var planet: Planet = null
	
	# Try to match planet key (could be 1 or 2 parts for moons)
	for i in range(1, min(3, parts.size())):
		var potential_planet_key = "/".join(parts.slice(0, i))
		for planet_node in planets:
			if planet_node is Planet:
				var p = planet_node as Planet
				if _get_planet_key(p) == potential_planet_key:
					planet = p
					# Remaining parts are the path to dockable
					var dockable_path = parts.slice(i)
					return _find_dockable_in_node(planet, dockable_path)
	
	return null

## Helper to find dockable in a node's subtree following the path
static func _find_dockable_in_node(root: Node, path_parts: Array) -> Node2D:
	if path_parts.is_empty():
		# Check if root itself is dockable
		if root is Node2D and root.is_in_group("dockable"):
			return root as Node2D
		return null
	
	var current_part = path_parts[0]
	var remaining_parts = path_parts.slice(1)
	
	# Search children for matching name
	for child in root.get_children():
		if child.name == current_part:
			# Check if this is the dockable we're looking for
			if remaining_parts.is_empty():
				if child is Node2D and child.is_in_group("dockable"):
					return child as Node2D
			else:
				# Recurse into child
				var found = _find_dockable_in_node(child, remaining_parts)
				if found:
					return found
	
	return null

## The save at `path` (the game save when empty) as it stands now.
static func snapshot(path: String = "") -> SaveSnapshot:
	return SaveSnapshot.read(_file(path))

## Check if a save file exists
static func save_exists() -> bool:
	return snapshot().found
