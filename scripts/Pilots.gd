extends RefCounted
class_name Pilots

## The three pilots: one save file each, and nothing shared between them (the settings are the
## machine's, Settings). Pilot 1's is the save the game always had. Which file the game reads and
## writes is `current`'s: Playtest.save_path() asks here, and Main.fly_as changes who it is.

const COUNT := 3

## Who is flying, 1 to COUNT.
static var current := 1


## `pilot`'s file, next to pilot 1's (`first`): save.cfg, save_2.cfg, save_3.cfg.
static func path(first: String, pilot: int) -> String:
	return first if pilot == 1 else "%s_%d.%s" % [first.get_basename(), pilot, first.get_extension()]


static func exists(pilot: int) -> bool:
	return not card(pilot).is_empty()


## What a pilot's save says about it, or {} for none: day, credits, place, played (s), at
## (unix time it was made).
static func card(pilot: int) -> Dictionary:
	var file := Playtest.save_path(pilot)
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return {}
	return {
		"day": Save.load_day(file),
		"credits": int(cfg.get_value("stats", "stores", 0)),
		"place": str(cfg.get_value(Save.PILOT_SECTION, Save.PLACE_KEY, "DOCKED" if str(cfg.get_value("stats", "docked_at", "")) != "" else "OPEN FLIGHT")),
		"played": float(cfg.get_value(Save.SHIP_LOG_SECTION, Save.SHIP_LOG_TIME_KEY, 0.0)),
		# A save from before this was kept: when the file was last written
		"at": float(cfg.get_value(Save.PILOT_SECTION, Save.SAVED_AT_KEY, FileAccess.get_modified_time(file))),
	}


## Whoever saved last, or 0 with no pilots at all.
static func last_flown() -> int:
	var best := 0
	var latest := -INF
	for pilot in range(1, COUNT + 1):
		var c := card(pilot)
		if not c.is_empty() and float(c["at"]) > latest:
			best = pilot
			latest = c["at"]
	return best


## The first pilot with no save, or 0 when all three are in use.
static func first_empty() -> int:
	for pilot in range(1, COUNT + 1):
		if not exists(pilot):
			return pilot
	return 0


static func erase(pilot: int) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Playtest.save_path(pilot)))


## "2 H 14 MIN", "6 MIN", "UNDER A MINUTE".
static func span(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	if minutes < 1:
		return "UNDER A MINUTE"
	if minutes < 60:
		return "%d MIN" % minutes
	return "%d H %02d MIN" % [minutes / 60, minutes % 60]


## How long ago `at` was: "JUST NOW", "12 MIN AGO", "3 H AGO", "2 DAYS AGO".
static func ago(at: float, now := Time.get_unix_time_from_system()) -> String:
	var s := maxf(now - at, 0.0)
	if s < 60.0:
		return "JUST NOW"
	if s < 3600.0:
		return "%d MIN AGO" % int(s / 60.0)
	if s < 86400.0:
		return "%d H AGO" % int(s / 3600.0)
	var days := int(s / 86400.0)
	return "%d DAY%s AGO" % [days, "" if days == 1 else "S"]
