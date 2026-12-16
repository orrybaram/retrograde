extends Node
class_name GameState

## Global singleton holding persistent player progression: Stores, death count, dug-out
## ore seams, SRV-7's Cradle and the Progress ledger (every Record the player has earned).
## Populated by Save.load() at game start; serialized by Save.save() on dock/game-over.
## Emits stores_changed. There are no upgrades to track: the ship's limits are fixed until
## a found Component is fitted.

## The prologue's cell drain (cell_drain_rate): a full cell lasts Cell.LENGTH / this in
## flight, about seven minutes, and the reserve under two.
const PROLOGUE_CELL_DRAIN := 3.0

signal stores_changed

var stores: int = 0 :
	set(value):
		stores = value
		stores_changed.emit()

## Bodies that have been surveyed, keyed by Planet.save_key(). Nothing surveys a Body
## now: the planetary scan is gone and `ECHO` is not designed yet, so
## this stays empty in play and is not saved. A survey fills in a Record and surfaces the
## Body's ore seams, which stay dormant until then.
var scanned_planets: Dictionary = {}

## Dug-out ore seams: OreDeposit.ore_id() -> days left until they refill (int). Counted
## down as each day starts (EventBus.day_started), never by play time.
var spent_ore: Dictionary = {}

## The Progress ledger: the facts the player has earned (Visited Bodies, named Gates and
## wrecks, met Automatons, powered Gates, seated Sections, fitted Components, SRV-7's cold
## start), written through to its store as they are marked. In memory until Main points it
## at the save file, so a GameState made anywhere else never touches the player's save.
var progress := Progress.new() :
	set(value):
		progress = value
		sync_cell()

## The Components let go of into SRV-7's Cradle and waiting there to be fitted (Components
## ids, oldest first). The Cradle is always open, so any number can wait. Each is permanent
## until it is fitted, and one taken off the ship comes back here.
var cradled := PackedStringArray()

## Death counter - tracks total number of deaths (not displayed to player)
var death_count: int = 0

## The ship's log (ShipLog), and the mission time it is stamped with: seconds of play since
## the new game, counted only while the tree runs. Both are saved.
var ship_log := ShipLog.new()
var mission_time := 0.0

## The Aux cell (Cell): drained by the ship in free flight and spent by its pings, refilled
## when a day starts (full, or Cell.BAD_SLEEP after a night on the reserve), and saved. Its
## capacity follows the big cell (sync_cell).
var cell := Cell.new()

## The Sections that count as SRV-7's missing parts in the log: the ones that come home as
## Freight. The lower wing is pushed home (ArrayNudge) and never counted missing.
const MISSING_SECTIONS: Array[String] = [Sections.FUEL_TANK, Sections.SOLAR_ARRAY, Sections.DORSAL_ARM]

## The GameState of the game `node` is in, or null: none has been made, or `node` is not in the
## tree.
static func of(node: Node) -> GameState:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group("game_state") as GameState

func _ready() -> void:
	add_to_group("game_state")
	EventBus.section_seated.connect(_log_seated)
	EventBus.day_started.connect(_on_day_started)
	cell.level_changed.connect(_on_cell_level)
	EventBus.gear_fitted.connect(func(_id: String) -> void: sync_cell())
	sync_cell()
	EventBus.freight_clamped.connect(_on_freight_clamped)
	RobotRadio.crew_line_started.connect(_log_crew_line)
	RobotRadio.line_started.connect(_log_robot_line)

func _process(delta: float) -> void:
	mission_time += delta
	sync_cell()

## Seconds in a full Aux cell now: half again with the big cell (Gear.CELL, bought, or an
## a save that came with it).
func cell_capacity() -> float:
	return Cell.LENGTH * (Cell.BIG_CELL if Gear.owns(progress, Gear.CELL) else 1.0)

## Keeps the cell's capacity in step with the gear (Cell.set_capacity: a cell bought mid-day
## comes charged with what it adds). Asked every frame, at a new ledger (a load, a new game),
## at a purchase and before a day's refill, so nothing reads a stale capacity.
func sync_cell() -> void:
	cell.set_capacity(cell_capacity())

## A day has started: seams count one day nearer their refill, and the cell refills - full,
## or only Cell.BAD_SLEEP if it was run onto its reserve. A lost clone's relaunch fills it
## before the day ends, so it comes up full. A load restores the day without starting one
## (Calendar.restore), so it regrows nothing. In the prologue the morning's shift is picked from
## what the pilot has now (Mornings.pick), however the night went: a rest, a lost clone, a tow.
func _on_day_started(_day: int) -> void:
	if progress.in_prologue():
		progress.start_day(Mornings.pick(progress))
	tick_ore_regrowth()
	sync_cell()
	cell.refill(cell.rest_ratio())

## A block was let go of into SRV-7's cargo bay (ScrapIntake.seat): in the prologue it counts toward the day's tally
## (Progress.record_delivery), read out at roll call (RollCall).
func progress_delivery(value: int) -> void:
	progress.record_delivery(value)

## Everything said over the radio goes in the ship's log, with no cue on the HUD: crew lines as
## they came through (garbled on a weak channel), and UNIT-7's.
func _log_crew_line(line: RadioLine, vars: Dictionary) -> void:
	var noise := RandomNumberGenerator.new()  # never RNG.rng
	ship_log.add_comm(mission_time, line.speaker_name(),
		CrewChannel.garble(line.display_text(vars), RobotRadio.crew_signal, noise), Calendar.day)
	if line.speaker_name() in CrewChannel.REGULARS and line.text != "":
		progress.mark(Progress.MET_CREW, line.speaker_name())

func _log_robot_line(line: RadioLine, conversation: RadioConversation) -> void:
	ship_log.add_comm(mission_time, line.speaker_name(),
		line.display_text(conversation.vars if conversation else {}), Calendar.day)

## The cell ran low or onto its reserve: the bus tells the radio
## (EventBus.cell_level_changed), and the log has the reserve (with the HUD's cue). A refill says nothing.
func _on_cell_level(level: Cell.Level) -> void:
	Sfx.play(&"cell_low" if level > cell.was else &"cell_refill")
	match level:
		Cell.Level.RESERVE:
			write_log(ShipLog.SYS, "PILOT", "EXHAUSTED - REST", ShipLog.ERR)
	EventBus.cell_level_changed.emit(level)

## Write one line to the ship's log, stamped now (EventBus.ship_log_written). `cue` false
## writes it silently: no LOG UPDATED on the HUD.
func write_log(source: String, name: String, value: String, status := ShipLog.INFO, cue := true) -> void:
	var entry := ship_log.add(mission_time, source, name, value, status, Calendar.day)
	EventBus.ship_log_written.emit(entry, cue)

## A new game's first lines, written silently: the station is critical and its Sections are
## missing. They are there when the player first opens the Log, with nothing on the HUD.
## The storm's aftermath (StormAftermath) writes the same lines with `cue`: news, as the
## pilot comes out of the derelict to it.
func open_ship_log(cue := false) -> void:
	write_log(ShipLog.SYS, Names.STATION + " STATUS", "CRITICAL", ShipLog.ERR, cue)
	_log_missing(cue)

## The CALLOW's seed drawer is on the nose (ScrapBlock.seeds, asked by name: this class names
## no freight): the first time, its Record is earned and the log says so, with the HUD's cue.
func _on_freight_clamped(freight: Node) -> void:
	if freight.get(&"seeds") == true and progress.flag(Progress.SEEDS_FOUND):
		write_log(ShipLog.SYS, Names.HAULER_STORES, "RECORDED")

## Whether the log tells of the station's parts yet - finds and seatings: only once the fuel
## tank is seated, which writes FUEL TANK SEATED and SECTIONS MISSING 2.
func station_logged() -> bool:
	return progress.holds(Progress.SEATED_SECTIONS, Sections.FUEL_TANK)

## How many of MISSING_SECTIONS are not seated yet.
func sections_missing() -> int:
	return MISSING_SECTIONS.filter(func(id: String) -> bool:
		return not progress.holds(Progress.SEATED_SECTIONS, id)).size()

## Section `id` has been found: up close (`how` CONTACT, its Lug answering a Sweep) or from
## its Mount (LOCATED). The first time only, and never once it is home: it goes in the
## ledger, which puts it on the minimap, and in the log once the station is (station_logged).
## Returns whether it was news.
func find_section(id: String, how: String) -> bool:
	if not id in MISSING_SECTIONS or progress.holds(Progress.FOUND_SECTIONS, id) \
			or progress.holds(Progress.SEATED_SECTIONS, id):
		return false
	progress.mark(Progress.FOUND_SECTIONS, id)
	if station_logged():
		write_log(ShipLog.SONAR, Sections.label(id), how)
	return true

## Seating the fuel tank opens the log to the station's parts (station_logged); every
## seating logs itself and the new count.
func _log_seated(id: String) -> void:
	if not station_logged():
		return
	write_log(ShipLog.MOUNT, Sections.label(id), "SEATED")
	if id in MISSING_SECTIONS:
		_log_missing()

func _log_missing(cue := true) -> void:
	var n := sections_missing()
	write_log(ShipLog.SYS, "SECTIONS MISSING", str(n), ShipLog.WARN if n > 0 else ShipLog.INFO, cue)

func is_planet_scanned(key: String) -> bool:
	return scanned_planets.has(key)

func mark_planet_scanned(key: String) -> void:
	scanned_planets[key] = true

## Every piece of SRV-7 that has to go home for the station to be whole: the three Sections
## that come back as Freight, and the right solar wing that is nudged back (Sections).
static func station_pieces() -> Array:
	return Sections.DATA.keys() + [Sections.SOLAR_ARRAY_2]

## Whether every piece of SRV-7 is home. The core only listens once it is (CoreHousing), so
## a running core means the station is whole - see `repair_station`.
func station_whole() -> bool:
	for id in station_pieces():
		if not progress.holds(Progress.SEATED_SECTIONS, id):
			return false
	return true

## Every piece home at once.
func mark_station_whole() -> void:
	for id in station_pieces():
		progress.mark(Progress.SEATED_SECTIONS, id)

## How fast free flight runs the Aux cell down, as a multiple of real time. The
## prologue's shifts are short (PROLOGUE_CELL_DRAIN): a few runs out to the ring and the day
## is done, so the three days lead to the storm without an hour of scrapping first.
func cell_drain_rate() -> float:
	return PROLOGUE_CELL_DRAIN if progress.in_prologue() else 1.0


## Seconds of flight until the reserve runs out, by the clock on the wall: the prologue's
## faster drain counted. INF while there is cell left.
func reserve_seconds() -> float:
	return cell.reserve / cell_drain_rate() if cell.on_reserve() else INF


## SRV-7 as the prologue has it: every piece home and the core running, written straight
## into the ledger. Nothing cold-starts it, so nothing wakes UNIT-7 (CoreHousing.cold_start
## is what does). The station's nodes show it on the next refresh (planets_restored, or
## SpaceStation.refresh_all).
func make_station_intact() -> void:
	mark_station_whole()
	progress.flag(Progress.CORE_STARTED)

## SRV-7 as the storm leaves it, and as the game opened before the prologue: the three
## Sections cut away (each Mount leaves its piece floating outside, Mount.ensure_section),
## the lower wing hanging off true and the core dead. The ledger's one way backwards with
## the dev panel's: it takes back the seatings, the finds and the cold start. The station's
## nodes show it on the next refresh (planets_restored, or SpaceStation.refresh_all).
func wreck_station() -> void:
	for id in station_pieces():
		progress.unmark(Progress.SEATED_SECTIONS, id)
		progress.unmark(Progress.FOUND_SECTIONS, id)
	progress.unmark(Progress.CORE_STARTED, Progress.CORE_STARTED)

## The core does not listen until the station is whole (CoreHousing.listens), so a save
## that kept the cold start and lost the seated list - one written before a new game owned
## its save file from its first frame - comes back whole and lit, never lit with its
## Sections still floating outside it. Runs on a continue, once the ledger is resumed.
func repair_station() -> void:
	if progress.flagged(Progress.CORE_STARTED) and not station_whole():
		mark_station_whole()

## How awake the Titan is, 0 to 5: one step per Module online. Every "wrongness"
## effect reads from this. (The Core in the sun is a separate final state, not step 6.)
func titan_influence() -> int:
	return progress.count(Progress.POWERED_GATES)

## The Components on the ship now: every one ever fitted, less any taken off again. The
## ledger only gains (FITTED_COMPONENTS is "has been fitted"), so taking one off puts it
## back in `cradled` instead of unmarking it; each Component is one of a kind, so one
## waiting in the Cradle is not on the ship. The save format is unchanged. One the game no
## longer has (an old save's Cargo Bay) is not on the ship either.
func fitted() -> PackedStringArray:
	var on := PackedStringArray()
	for id in progress.list(Progress.FITTED_COMPONENTS):
		if Components.exists(id) and not id in cradled:
			on.append(id)
	return on

func spend_ore(ore_id: String, regrow_days: int) -> void:
	spent_ore[ore_id] = maxi(regrow_days, 1)

## Days until a spent ore seam refills (0 when it can be harvested).
func ore_regrow_left(ore_id: String) -> int:
	return int(spent_ore.get(ore_id, 0))

## `days` days have started: every spent seam counts down, and those at 0 are whole again.
func tick_ore_regrowth(days := 1) -> void:
	for ore_id in spent_ore.keys():
		var left: int = int(spent_ore[ore_id]) - days
		if left <= 0:
			spent_ore.erase(ore_id)
		else:
			spent_ore[ore_id] = left

## Reset all game state to initial values for a new game.
## This clears Stores and all other persistent state.
func reset_all_state() -> void:
	stores = 0
	scanned_planets.clear()
	spent_ore.clear()
	progress = progress.fresh()
	cradled.clear()
	death_count = 0
	ship_log = ShipLog.new()
	mission_time = 0.0
	cell.restore(cell.capacity)

	# Emit signals for any listeners
	stores_changed.emit()
