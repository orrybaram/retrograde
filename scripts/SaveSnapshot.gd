extends RefCounted
class_name SaveSnapshot

## One save file as it stood when it was read: parsed once, and every question a load asks of
## a save answered from that, old saves' keys included. A load (Session.resume) holds one from
## its first step to its last, so what the game writes to the file meanwhile (docking saves, the
## radio's tips write through) never changes what comes back. A save that isn't there reads as
## an empty one, every answer its default.
##
## The Progress ledger is not read here: it comes from its own Store (Progress.resumed), live,
## because a fact marked while the load runs holds (Save.load_into).
##
## Where each thing is kept in the file is here too; Save writes it.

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
## Under "stats": the ship was flying in the open, so a load puts it back there (in_flight).
## A save from before this was kept has none, and comes home.
const IN_FLIGHT_KEY := "in_flight"
## Under "stats": the bodies the ship was in orbit of (PlanetDescent.in_orbit).
const ORBITS_KEY := "orbits"
## When the save was made (unix time) and where the ship was, in words: what LOAD GAME shows.
const PILOT_SECTION := "pilot"
const SAVED_AT_KEY := "saved_at"
const PLACE_KEY := "place"

## Whether there was a save to read.
var found := false

var _cfg := ConfigFile.new()


## The save at `path`, read now. (`path` for the game save is Pilots.save_path().)
static func read(path: String) -> SaveSnapshot:
	var saved := SaveSnapshot.new()
	saved.found = saved._cfg.load(path) == OK
	if not saved.found:
		saved._cfg.clear()  # nothing from a file that broke off half way
	return saved


func stores() -> int:
	return int(_cfg.get_value("stats", "stores", 0))


func death_count() -> int:
	return int(_cfg.get_value("stats", "death_count", 0))


## The fuel left, or `full` for a save that doesn't say.
func fuel(full: float) -> float:
	return float(_cfg.get_value("stats", "fuel", full))


## The saved day, or day one for a save without one (one from before days).
func day() -> int:
	return maxi(Calendar.FIRST_DAY, int(_cfg.get_value(CALENDAR_SECTION, CALENDAR_DAY_KEY, Calendar.FIRST_DAY)))


## Seconds left in the Aux cell: an old save's shift, or `capacity` with neither.
func cell_left(capacity: float) -> float:
	var shift: Variant = _cfg.get_value(SHIFT_SECTION, SHIFT_LEFT_KEY, capacity)
	return float(_cfg.get_value(CELL_SECTION, CELL_LEFT_KEY, shift))


func cell_reserve() -> float:
	return float(_cfg.get_value(CELL_SECTION, CELL_RESERVE_KEY, Cell.RESERVE))


## Which radio tips were seen (RobotRadio.load_seen).
func radio_seen() -> PackedStringArray:
	return PackedStringArray(_cfg.get_value(RADIO_SECTION, RADIO_SEEN_KEY, PackedStringArray()))


## The saved deep-space field: harvested slots and claimed budgets.
## Feed straight to EncounterField.restore().
func encounters() -> Dictionary:
	return {
		"consumed": PackedStringArray(_cfg.get_value(ENCOUNTER_SECTION, ENCOUNTER_CONSUMED_KEY, PackedStringArray())),
		"claimed": PackedStringArray(_cfg.get_value(ENCOUNTER_SECTION, ENCOUNTER_CLAIMED_KEY, PackedStringArray())),
	}


## ore_id -> days until it refills. An old save's seconds-of-play timers come back as one day.
func ore_regrowth() -> Dictionary:
	var out := {}
	var old = _cfg.get_value(ORE_SECTION, ORE_REGROW_SECONDS_KEY, {})
	if old is Dictionary:
		for ore_id in old:
			if float(old[ore_id]) > 0.0:
				out[str(ore_id)] = 1
	var spent = _cfg.get_value(ORE_SECTION, ORE_REGROW_KEY, {})
	if spent is Dictionary:
		for ore_id in spent:
			if int(spent[ore_id]) > 0:
				out[str(ore_id)] = int(spent[ore_id])
	return out


## Whether the save was left mid-diagnostic. A save from before this was kept owes none.
func diagnostic_owed() -> bool:
	return bool(_cfg.get_value(OPENING_SECTION, DIAGNOSTIC_OWED_KEY, false))


## The Components waiting in SRV-7's Cradle, oldest first. A save from before the Cradle has
## none; one from when it held a single Component (a String) has that one. One the game no
## longer has (an old save's Cargo Bay) is left out.
func cradled() -> PackedStringArray:
	var v: Variant = _cfg.get_value(SECTION_SECTION, SECTION_CRADLE_KEY, PackedStringArray())
	var ids := PackedStringArray([v]) if v is String else PackedStringArray(v)
	var known := PackedStringArray()
	for id in ids:
		if Components.exists(id):
			known.append(id)
	return known


## The ship's log as it was saved (ShipLog.from_array).
func ship_log_entries() -> Array:
	return _cfg.get_value(SHIP_LOG_SECTION, SHIP_LOG_ENTRIES_KEY, [])


## Seconds played.
func mission_time() -> float:
	return float(_cfg.get_value(SHIP_LOG_SECTION, SHIP_LOG_TIME_KEY, 0.0))


## Abandoned ships' rows (DerelictShip.restore_all).
func derelicts() -> Array:
	return _cfg.get_value("wreck", "derelicts", [])


## Loose and clamped Freight's rows (Freight.restore_all).
func freight() -> Array:
	return _cfg.get_value("wreck", "freight", [])


## What an old save's hold ("cargo") and the gems it left floating at wrecks are worth in
## Stores. A save made since the hold came out has neither: 0.
func old_hold_value() -> int:
	var items: Dictionary = {}
	if _cfg.has_section("cargo"):
		for k in _cfg.get_section_keys("cargo"):
			# Items from the retired tier system (scrap, salvage, ...) are worth nothing.
			if GemData.is_gem(k):
				items[k] = int(items.get(k, 0)) + int(_cfg.get_value("cargo", k, 0))
	for row in _cfg.get_value("wreck", "gems", []):
		if row is Array and not row.is_empty() and GemData.is_gem(str(row[0])):
			items[str(row[0])] = int(items.get(str(row[0]), 0)) + 1
	return GemData.hold_value(items)


# --- Where the ship was ------------------------------------------------------

## The key of the derelict the ship was inside when the save was made (BigDerelict.key),
## or "" for a save made anywhere else.
func aboard() -> String:
	return str(_cfg.get_value("stats", ABOARD_KEY, ""))


## Whether the save was made flying in the open.
func in_flight() -> bool:
	return bool(_cfg.get_value("stats", IN_FLIGHT_KEY, false))


## The bodies the ship was in orbit of, or null for a save that doesn't say.
func orbits() -> Variant:
	if not _cfg.has_section_key("stats", ORBITS_KEY):
		return null
	return PackedStringArray(_cfg.get_value("stats", ORBITS_KEY))


## The dock the ship was in (Save.find_dockable_by_key), or "" when it was in none.
func dockable_key() -> String:
	return str(_cfg.get_value("stats", "docked_at", ""))


func spawn_position() -> Vector2:
	return Vector2(float(_cfg.get_value("stats", "spawn_position_x", 0.0)),
		float(_cfg.get_value("stats", "spawn_position_y", 0.0)))


func spawn_rotation() -> float:
	return float(_cfg.get_value("stats", "spawn_rotation", 0.0))


## The ship's velocity when it was saved (it only matters for a ship saved in flight).
func spawn_velocity() -> Vector2:
	return Vector2(float(_cfg.get_value("stats", "spawn_velocity_x", 0.0)),
		float(_cfg.get_value("stats", "spawn_velocity_y", 0.0)))


# --- What LOAD GAME shows (Pilots.card) --------------------------------------

## Where the ship was, in words. A save from before this was kept says only docked or not.
func place() -> String:
	return str(_cfg.get_value(PILOT_SECTION, PLACE_KEY, "DOCKED" if dockable_key() != "" else "OPEN FLIGHT"))


## When the save was made (unix time), or `otherwise` for a save that doesn't say.
func saved_at(otherwise: float) -> float:
	return float(_cfg.get_value(PILOT_SECTION, SAVED_AT_KEY, otherwise))
