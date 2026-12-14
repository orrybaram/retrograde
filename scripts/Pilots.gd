extends RefCounted
class_name Pilots

## The three pilots: one save file each, and nothing shared between them (the settings are the
## machine's, Settings). Pilot 1's is the save the game always had. Which file the game reads and
## writes is `current`'s (save_path), and Main.fly_as changes who it is.

const COUNT := 3
## Pilot 1's save, the player's own.
const SAVE_FILE := "user://save.cfg"

## Pilot 1's file in this run: the player's, or one of its own for a playtest or the test suite
## (the Playtest driver sets it before anything is read), so neither ever touches the player's.
static var save_file := SAVE_FILE

## Who is flying, 1 to COUNT.
static var current := 1


## `pilot`'s file, next to pilot 1's (`first`): save.cfg, save_2.cfg, save_3.cfg.
static func path(first: String, pilot: int) -> String:
	return first if pilot == 1 else "%s_%d.%s" % [first.get_basename(), pilot, first.get_extension()]


## The save of `pilot`, or of whoever is flying.
static func save_path(pilot := 0) -> String:
	return path(save_file, pilot if pilot > 0 else current)


static func exists(pilot: int) -> bool:
	return not card(pilot).is_empty()


## What a pilot's save says about it, or {} for none: day, credits, place, played (s), at
## (unix time it was made).
static func card(pilot: int) -> Dictionary:
	var file := save_path(pilot)
	var saved := SaveSnapshot.read(file)
	if not saved.found:
		return {}
	return {
		"day": saved.day(),
		"credits": saved.stores(),
		"place": saved.place(),
		"played": saved.mission_time(),
		# A save from before this was kept: when the file was last written
		"at": saved.saved_at(FileAccess.get_modified_time(file)),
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path(pilot)))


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
