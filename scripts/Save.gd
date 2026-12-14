extends Node
class_name Save

## Static save/load helpers using ConfigFile (user://save.cfg).
## Serializes GameState (Stores, death count), Ship stats (fuel),
## the day (Calendar) and the Aux cell (Cell), dug-out ore seams (days until they
## refill), the Progress ledger (every Record, see Progress.FileStore for where each kind
## goes), which radio tips were seen, what waits in SRV-7's Cradle, the ship's log, and every piece of
## Freight, where it is (a load clamped to the ship puts the ship back in flight with it on
## the nose, see Session.resume), and the story's stage (Progress.STAGE; a save without
## one predates the prologue and loads POST_STORM) with the prologue's tally (Progress.TALLY).

const RADIO_SECTION := "radio"
const RADIO_SEEN_KEY := "seen"
const ENCOUNTER_SECTION := "encounters"
const ENCOUNTER_CONSUMED_KEY := "consumed"
const ENCOUNTER_CLAIMED_KEY := "claimed"
## A save from before days kept per-planet angles in a "planets" section instead; it is
## ignored, and such a save loads on day one.
const CALENDAR_SECTION := "calendar"
const CALENDAR_DAY_KEY := "day"
## The Aux cell (Cell): seconds left in it and in its reserve. A save from before the cell
## kept the pilot's shift seconds under SHIFT_SECTION instead, read as the cell with a full
## reserve; a save with neither loads a full cell.
const CELL_SECTION := "cell"
const CELL_LEFT_KEY := "left"
const CELL_RESERVE_KEY := "reserve"
const SHIFT_SECTION := "shift"
const SHIFT_LEFT_KEY := "left"
const ORE_SECTION := "ore"
## ore_id -> days until the seam refills.
const ORE_REGROW_KEY := "regrow_days"
## A save from before days kept seconds of play under this key instead. Each seam it lists is
## read as one day off its refill, and the next save drops the key.
const ORE_REGROW_SECONDS_KEY := "regrow"
const SECTION_SECTION := "sections"
const SECTION_CRADLE_KEY := "cradled"
const OPENING_SECTION := "opening"
## The manual diagnostic (BootLog) hasn't passed yet: a continue runs it again from the top.
const DIAGNOSTIC_OWED_KEY := "diagnostic_owed"
const SHIP_LOG_SECTION := "ship_log"
const SHIP_LOG_ENTRIES_KEY := "entries"
const SHIP_LOG_TIME_KEY := "mission_time"
## Under "stats": the derelict the ship was inside (BigDerelict.key), "" when not aboard.
const ABOARD_KEY := "aboard"
## Under "stats": the ship was flying in the open, so a load puts it back there (load_in_flight).
## A save from before this was kept has none, and comes home.
const IN_FLIGHT_KEY := "in_flight"
## Under "stats": the bodies the ship was in orbit of (PlanetDescent.in_orbit).
const ORBITS_KEY := "orbits"
## When the save was made (unix time) and where the ship was, in words: what LOAD GAME shows.
const PILOT_SECTION := "pilot"
const SAVED_AT_KEY := "saved_at"
const PLACE_KEY := "place"

## `path` defaults to the game save.
static func save(gs: GameState, ship: Ship, path: String = "") -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", gs.stores)
	cfg.set_value("stats", "death_count", gs.death_count)
	cfg.set_value(PILOT_SECTION, SAVED_AT_KEY, Time.get_unix_time_from_system())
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
		cfg.set_value("stats", ABOARD_KEY, aboard)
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
		cfg.set_value("stats", IN_FLIGHT_KEY, machine != null and not machine.current_state is DockingState and not ship.is_gone())
		if ship.is_inside_tree():
			cfg.set_value("stats", ORBITS_KEY, PlanetDescent.in_orbit(ship.get_tree()))
			cfg.set_value(PILOT_SECTION, PLACE_KEY, Whereabouts.of(ship))

	# Abandoned ships, and every piece of Freight
	if ship and ship.is_inside_tree():
		cfg.set_value("wreck", "derelicts", DerelictShip.snapshot_all(ship.get_tree()))
		cfg.set_value("wreck", "freight", Freight.snapshot_all(ship.get_tree()))

	# The day is where every body is: each orbit is a function of it (OrbitalMotion)
	cfg.set_value(CALENDAR_SECTION, CALENDAR_DAY_KEY, Calendar.day)
	cfg.set_value(CELL_SECTION, CELL_LEFT_KEY, gs.cell.left)
	cfg.set_value(CELL_SECTION, CELL_RESERVE_KEY, gs.cell.reserve)

	cfg.set_value(RADIO_SECTION, RADIO_SEEN_KEY, RobotRadio.seen_ids())
	cfg.set_value(ORE_SECTION, ORE_REGROW_KEY, gs.spent_ore.duplicate())
	for kind in Progress.KINDS:
		Progress.FileStore.put(cfg, kind, gs.progress.list(kind))
	# Where the story stands: a save without it predates the prologue, and loads POST_STORM
	Progress.FileStore.put(cfg, Progress.STAGE, PackedStringArray([Progress.Stage.keys()[gs.progress.stage()]]))
	# What the pilot delivered on each prologue day, for roll call's tally
	Progress.FileStore.put(cfg, Progress.TALLY, gs.progress.tally_keys())
	Progress.FileStore.put(cfg, Progress.BANKED, gs.progress.banked_keys())
	Progress.FileStore.put(cfg, Progress.SEED_BUMPS, gs.progress.seed_bump_keys())
	cfg.set_value(SECTION_SECTION, SECTION_CRADLE_KEY, gs.cradled)
	cfg.set_value(SHIP_LOG_SECTION, SHIP_LOG_ENTRIES_KEY, gs.ship_log.to_array())
	cfg.set_value(SHIP_LOG_SECTION, SHIP_LOG_TIME_KEY, gs.mission_time)
	if ship and ship.is_inside_tree():
		var boot_log := ship.get_tree().get_first_node_in_group("boot_log") as BootLog
		cfg.set_value(OPENING_SECTION, DIAGNOSTIC_OWED_KEY, boot_log != null and boot_log.is_owed())

	# Deep space doesn't refill, so remember which slots have already been stripped. Where
	# its rings stand is the day's (EncounterField.band_rotation): a save from before days
	# also kept an `elapsed` ring clock here, which nothing reads.
	if ship and ship.is_inside_tree():
		var field := EncounterField.get_instance(ship.get_tree())
		if field:
			var encounters := field.snapshot()
			cfg.set_value(ENCOUNTER_SECTION, ENCOUNTER_CONSUMED_KEY, encounters["consumed"])
			cfg.set_value(ENCOUNTER_SECTION, ENCOUNTER_CLAIMED_KEY, encounters["claimed"])

	return cfg.save(path if path != "" else Playtest.save_path())

## The key of the derelict the ship was inside when the save was made (BigDerelict.key),
## or "" for a save made anywhere else.
static func load_aboard(path: String = "") -> String:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return ""
	return str(cfg.get_value("stats", ABOARD_KEY, ""))

## Whether the save was made flying in the open.
static func load_in_flight(path: String = "") -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(_file(path)) == OK and bool(cfg.get_value("stats", IN_FLIGHT_KEY, false))

## The bodies the ship was in orbit of, or null for a save that doesn't say.
static func load_orbits(path: String = "") -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK or not cfg.has_section_key("stats", ORBITS_KEY):
		return null
	return PackedStringArray(cfg.get_value("stats", ORBITS_KEY))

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
	return path if path != "" else Playtest.save_path()

## Writes only the radio show-once flags into an existing save, keeping the rest.
## With no save yet this does nothing (a flags-only file would enable CONTINUE);
## the next full save() writes them. `path` is the save file (RobotRadio.save_path).
static func save_radio_seen(ids: PackedStringArray, path: String) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	cfg.set_value(RADIO_SECTION, RADIO_SEEN_KEY, ids)
	cfg.save(path)

static func load_radio_seen(path: String = "") -> PackedStringArray:
	var cfg := ConfigFile.new()
	if cfg.load(path if path != "" else Playtest.save_path()) != OK:
		return PackedStringArray()
	return PackedStringArray(cfg.get_value(RADIO_SECTION, RADIO_SEEN_KEY, PackedStringArray()))

## The saved deep-space field: harvested slots and claimed budgets.
## Feed straight to EncounterField.restore().
static func load_encounters(path: String = "") -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path if path != "" else Playtest.save_path()) != OK:
		return {}
	return {
		"consumed": PackedStringArray(cfg.get_value(ENCOUNTER_SECTION, ENCOUNTER_CONSUMED_KEY, PackedStringArray())),
		"claimed": PackedStringArray(cfg.get_value(ENCOUNTER_SECTION, ENCOUNTER_CLAIMED_KEY, PackedStringArray())),
	}

## Writes only the spent-ore regrow timers into an existing save, keeping the rest. With no
## save yet this does nothing; the next full save() writes them.
static func save_ore_regrowth(spent: Dictionary, path: String = "") -> void:
	var file := path if path != "" else Playtest.save_path()
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	cfg.set_value(ORE_SECTION, ORE_REGROW_KEY, spent.duplicate())
	if cfg.has_section_key(ORE_SECTION, ORE_REGROW_SECONDS_KEY):
		cfg.erase_section_key(ORE_SECTION, ORE_REGROW_SECONDS_KEY)
	cfg.save(file)

## ore_id -> days until it refills. An old save's seconds-of-play timers come back as one day.
static func load_ore_regrowth(path: String = "") -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path if path != "" else Playtest.save_path()) != OK:
		return {}
	var out := {}
	var old = cfg.get_value(ORE_SECTION, ORE_REGROW_SECONDS_KEY, {})
	if old is Dictionary:
		for ore_id in old:
			if float(old[ore_id]) > 0.0:
				out[str(ore_id)] = 1
	var spent = cfg.get_value(ORE_SECTION, ORE_REGROW_KEY, {})
	if spent is Dictionary:
		for ore_id in spent:
			if int(spent[ore_id]) > 0:
				out[str(ore_id)] = int(spent[ore_id])
	return out

## Writes whether the diagnostic is still owed into an existing save the moment it passes,
## so quitting before the next full save doesn't run it again. With no save yet this does
## nothing.
static func save_diagnostic_owed(owed: bool, path: String = "") -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return
	cfg.set_value(OPENING_SECTION, DIAGNOSTIC_OWED_KEY, owed)
	cfg.save(_file(path))

## Whether the save was left mid-diagnostic. A save from before this was kept owes none.
static func load_diagnostic_owed(path: String = "") -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return false
	return bool(cfg.get_value(OPENING_SECTION, DIAGNOSTIC_OWED_KEY, false))

## Writes what is waiting in SRV-7's Cradle into an existing save the moment it changes,
## in flight: the Components in it, and the saved Freight without any of them,
## so a reload never brings one back loose as well as in the Cradle. With no save yet this
## does nothing; the next full save() writes it.
static func save_cradled(ids: PackedStringArray, path: String = "") -> void:
	var file := path if path != "" else Playtest.save_path()
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	cfg.set_value(SECTION_SECTION, SECTION_CRADLE_KEY, ids)
	var rows: Array = cfg.get_value("wreck", "freight", [])
	cfg.set_value("wreck", "freight", rows.filter(func(row): return not (row is Dictionary and row.get("component", "") in ids)))
	cfg.save(file)

## Writes a scrap block's delivery (ScrapIntake) into an existing save the moment it goes
## in, in flight: the Stores, and the saved Freight as it now stands, without the block,
## so a reload never pays it twice or brings it back loose. With no save yet this does
## nothing; the next full save() writes it.
static func save_delivery(stores: int, tree: SceneTree, path: String = "") -> void:
	var file := path if path != "" else Playtest.save_path()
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

## The Components waiting in SRV-7's Cradle, oldest first. A save from before the Cradle has
## none; one from when it held a single Component (a String) has that one. One the game no
## longer has (an old save's Cargo Bay) is left out.
static func load_cradled(path: String = "") -> PackedStringArray:
	var cfg := ConfigFile.new()
	if cfg.load(path if path != "" else Playtest.save_path()) != OK:
		return PackedStringArray()
	var v: Variant = cfg.get_value(SECTION_SECTION, SECTION_CRADLE_KEY, PackedStringArray())
	var ids := PackedStringArray([v]) if v is String else PackedStringArray(v)
	var known := PackedStringArray()
	for id in ids:
		if Components.exists(id):
			known.append(id)
	return known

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

## `path` defaults to the game save, as it does for every loader here.
static func load_into(gs: GameState, ship: Ship, path: String = "") -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return
	
	gs.stores = int(cfg.get_value("stats", "stores", 0))
	gs.death_count = int(cfg.get_value("stats", "death_count", 0))
	RobotRadio.load_seen(load_radio_seen(path))
	# Surveys are not kept: an old save's planetary scans stay behind, so its seams stay
	# dormant with everyone else's.
	gs.scanned_planets.clear()
	gs.spent_ore = load_ore_regrowth(path)
	# Every Record comes back from the ledger's own store, then an old save's half-seated
	# lit station is made whole (GameState.repair_station).
	gs.progress = gs.progress.resumed()
	gs.repair_station()
	gs.cradled = load_cradled(path)
	gs.ship_log = ShipLog.from_array(cfg.get_value(SHIP_LOG_SECTION, SHIP_LOG_ENTRIES_KEY, []))
	gs.mission_time = float(cfg.get_value(SHIP_LOG_SECTION, SHIP_LOG_TIME_KEY, 0.0))
	# Quietly: a pilot saved tired is not a fresh warning. An old save's shift is the cell.
	var cell_left: Variant = cfg.get_value(SHIFT_SECTION, SHIFT_LEFT_KEY, gs.cell.capacity)
	cell_left = cfg.get_value(CELL_SECTION, CELL_LEFT_KEY, cell_left)
	gs.cell.restore(float(cell_left), float(cfg.get_value(CELL_SECTION, CELL_RESERVE_KEY, Cell.RESERVE)))
	# The prologue's SRV-7 runs with UNIT-7 still asleep: only after the storm does a
	# running core mean it is awake. Woken in the derelict (the storm hit), it is awake
	# whatever the core, and the crew channel stays cut.
	var storm_hit := gs.progress.flagged(Progress.STORM_HIT)
	RobotRadio.guide_awake = storm_hit or (gs.progress.flagged(Progress.CORE_STARTED) and not gs.progress.in_prologue())
	RobotRadio.crew_off = storm_hit
	RobotRadio.crew_signal = 0.0 if storm_hit else 1.0
	
	# A save from when the ship had a hold: there is nowhere to put its gems now, so what
	# they were worth is paid into the Stores (the next save drops the section).
	gs.stores += old_hold_value(cfg)

	# Load the fuel. An old save's bought upgrades are ignored: the ship's limits are
	# fixed, so a fuller tank is clamped back down to them. An old save's hull_strength /
	# max_hull are ignored too: there is no hull (a hit costs the Aux cell).
	if ship:
		# Restored quietly (clamped to the tank): a load is not the tank changing, and the
		# radio would take a low tank for a fresh warning. The HUD reads it every frame.
		ship.drive.restore(float(cfg.get_value("stats", "fuel", ship.drive.max_fuel)))
		ship.refit(gs)

## What an old save's hold ("cargo") and the gems it left floating at wrecks are worth in
## Stores. A save made since the hold came out has neither: 0.
static func old_hold_value(cfg: ConfigFile) -> int:
	var items: Dictionary = {}
	if cfg.has_section("cargo"):
		for k in cfg.get_section_keys("cargo"):
			# Items from the retired tier system (scrap, salvage, ...) are worth nothing.
			if GemData.is_gem(k):
				items[k] = int(items.get(k, 0)) + int(cfg.get_value("cargo", k, 0))
	for row in cfg.get_value("wreck", "gems", []):
		if row is Array and not row.is_empty() and GemData.is_gem(str(row[0])):
			items[str(row[0])] = int(items.get(str(row[0]), 0)) + 1
	return GemData.hold_value(items)

## Respawn saved abandoned ships into `world`, drawn with `hull`'s polygons.
static func restore_derelicts(world: Node, hull: Node2D, path: String = "") -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return
	DerelictShip.restore_all(world, hull, cfg.get_value("wreck", "derelicts", []))

## Put saved Freight back into `world` (pieces left on derelicts come back with those).
## Returns the piece that was clamped to the ship, for the caller to clamp again, or null.
## Freight decides which rows come back: none for a Section `progress` holds as seated.
static func restore_freight(world: Node, progress: Progress, path: String = "") -> Freight:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return null
	return Freight.restore_all(world, cfg.get_value("wreck", "freight", []), progress)

## The ship's velocity when it was saved (it only matters for a ship saved in flight).
static func load_spawn_velocity(path: String = "") -> Vector2:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return Vector2.ZERO
	return Vector2(float(cfg.get_value("stats", "spawn_velocity_x", 0.0)),
		float(cfg.get_value("stats", "spawn_velocity_y", 0.0)))

## The saved day, or day one for a save without one (one from before days).
static func load_day(path: String = "") -> int:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return Calendar.FIRST_DAY
	return maxi(Calendar.FIRST_DAY, int(cfg.get_value(CALENDAR_SECTION, CALENDAR_DAY_KEY, Calendar.FIRST_DAY)))

## Load spawn position from save file
## Returns Vector2.ZERO if no save file or no spawn position saved
static func load_spawn_position(path: String = "") -> Vector2:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return Vector2.ZERO
	
	var x = float(cfg.get_value("stats", "spawn_position_x", 0.0))
	var y = float(cfg.get_value("stats", "spawn_position_y", 0.0))
	return Vector2(x, y)

## Load spawn rotation from save file
## Returns 0.0 if no save file or no rotation saved
static func load_spawn_rotation(path: String = "") -> float:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return 0.0
	
	return float(cfg.get_value("stats", "spawn_rotation", 0.0))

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

## Load dockable key from save file
## Returns empty string if no save file or no dockable saved
static func load_dockable_key(path: String = "") -> String:
	var cfg := ConfigFile.new()
	if cfg.load(_file(path)) != OK:
		return ""
	
	return str(cfg.get_value("stats", "docked_at", ""))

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

## Check if a save file exists
static func save_exists() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(Playtest.save_path()) == OK
