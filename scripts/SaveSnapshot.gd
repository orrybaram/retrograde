extends RefCounted
class_name SaveSnapshot

const RADIO_SECTION := "radio"
const RADIO_SEEN_KEY := "seen"
const ENCOUNTER_SECTION := "encounters"
const ENCOUNTER_CONSUMED_KEY := "consumed"
const ENCOUNTER_CLAIMED_KEY := "claimed"
const CALENDAR_SECTION := "calendar"
const CALENDAR_DAY_KEY := "day"
const CELL_SECTION := "cell"
const CELL_LEFT_KEY := "left"
const CELL_RESERVE_KEY := "reserve"
const SHIFT_SECTION := "shift"
const SHIFT_LEFT_KEY := "left"
const ORE_SECTION := "ore"
const ORE_REGROW_KEY := "regrow_days"
const ORE_REGROW_SECONDS_KEY := "regrow"
const SECTION_SECTION := "sections"
const SECTION_CRADLE_KEY := "cradled"
const OPENING_SECTION := "opening"
const DIAGNOSTIC_OWED_KEY := "diagnostic_owed"
const SHIP_LOG_SECTION := "ship_log"
const SHIP_LOG_ENTRIES_KEY := "entries"
const SHIP_LOG_TIME_KEY := "mission_time"
const ABOARD_KEY := "aboard"
const IN_FLIGHT_KEY := "in_flight"
const ORBITS_KEY := "orbits"
const PILOT_SECTION := "pilot"
const SAVED_AT_KEY := "saved_at"
const PLACE_KEY := "place"

var found := false

var _cfg := ConfigFile.new()


static func read(path: String) -> SaveSnapshot:
	var saved := SaveSnapshot.new()
	saved.found = saved._cfg.load(path) == OK
	if not saved.found:
		saved._cfg.clear()
	return saved


func stores() -> int:
	return int(_cfg.get_value("stats", "stores", 0))


func death_count() -> int:
	return int(_cfg.get_value("stats", "death_count", 0))


func fuel(full: float) -> float:
	return float(_cfg.get_value("stats", "fuel", full))


func day() -> int:
	return maxi(Calendar.FIRST_DAY, int(_cfg.get_value(CALENDAR_SECTION, CALENDAR_DAY_KEY, Calendar.FIRST_DAY)))


func cell_left(capacity: float) -> float:
	var shift: Variant = _cfg.get_value(SHIFT_SECTION, SHIFT_LEFT_KEY, capacity)
	return float(_cfg.get_value(CELL_SECTION, CELL_LEFT_KEY, shift))


func cell_reserve() -> float:
	return float(_cfg.get_value(CELL_SECTION, CELL_RESERVE_KEY, Cell.RESERVE))


func radio_seen() -> PackedStringArray:
	return PackedStringArray(_cfg.get_value(RADIO_SECTION, RADIO_SEEN_KEY, PackedStringArray()))


func encounters() -> Dictionary:
	return {
		"consumed": PackedStringArray(_cfg.get_value(ENCOUNTER_SECTION, ENCOUNTER_CONSUMED_KEY, PackedStringArray())),
		"claimed": PackedStringArray(_cfg.get_value(ENCOUNTER_SECTION, ENCOUNTER_CLAIMED_KEY, PackedStringArray())),
	}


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


func diagnostic_owed() -> bool:
	return bool(_cfg.get_value(OPENING_SECTION, DIAGNOSTIC_OWED_KEY, false))


func cradled() -> PackedStringArray:
	var v: Variant = _cfg.get_value(SECTION_SECTION, SECTION_CRADLE_KEY, PackedStringArray())
	var ids := PackedStringArray([v]) if v is String else PackedStringArray(v)
	var known := PackedStringArray()
	for id in ids:
		if Components.exists(id):
			known.append(id)
	return known


func ship_log_entries() -> Array:
	return _cfg.get_value(SHIP_LOG_SECTION, SHIP_LOG_ENTRIES_KEY, [])


func mission_time() -> float:
	return float(_cfg.get_value(SHIP_LOG_SECTION, SHIP_LOG_TIME_KEY, 0.0))


func derelicts() -> Array:
	return _cfg.get_value("wreck", "derelicts", [])


func freight() -> Array:
	return _cfg.get_value("wreck", "freight", [])

func belt() -> Dictionary:
	return _cfg.get_value("wreck", "belt", {})


func old_hold_value() -> int:
	var items: Dictionary = {}
	if _cfg.has_section("cargo"):
		for k in _cfg.get_section_keys("cargo"):
			if GemData.is_gem(k):
				items[k] = int(items.get(k, 0)) + int(_cfg.get_value("cargo", k, 0))
	for row in _cfg.get_value("wreck", "gems", []):
		if row is Array and not row.is_empty() and GemData.is_gem(str(row[0])):
			items[str(row[0])] = int(items.get(str(row[0]), 0)) + 1
	return GemData.hold_value(items)


func aboard() -> String:
	return str(_cfg.get_value("stats", ABOARD_KEY, ""))


func in_flight() -> bool:
	return bool(_cfg.get_value("stats", IN_FLIGHT_KEY, false))


func orbits() -> Variant:
	if not _cfg.has_section_key("stats", ORBITS_KEY):
		return null
	return PackedStringArray(_cfg.get_value("stats", ORBITS_KEY))


func dockable_key() -> String:
	return str(_cfg.get_value("stats", "docked_at", ""))


func spawn_position() -> Vector2:
	return Vector2(float(_cfg.get_value("stats", "spawn_position_x", 0.0)),
		float(_cfg.get_value("stats", "spawn_position_y", 0.0)))


func spawn_rotation() -> float:
	return float(_cfg.get_value("stats", "spawn_rotation", 0.0))


func spawn_velocity() -> Vector2:
	return Vector2(float(_cfg.get_value("stats", "spawn_velocity_x", 0.0)),
		float(_cfg.get_value("stats", "spawn_velocity_y", 0.0)))


func place() -> String:
	return str(_cfg.get_value(PILOT_SECTION, PLACE_KEY, Loc.t(&"WHERE_DOCKED") if dockable_key() != "" else Loc.t(&"WHERE_OPEN_FLIGHT")))


func saved_at(otherwise: float) -> float:
	return float(_cfg.get_value(PILOT_SECTION, SAVED_AT_KEY, otherwise))
