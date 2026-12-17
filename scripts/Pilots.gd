extends RefCounted
class_name Pilots

const COUNT := 3
const SAVE_FILE := "user://save.cfg"

static var save_file := SAVE_FILE

static var current := 1


static func path(first: String, pilot: int) -> String:
	return first if pilot == 1 else "%s_%d.%s" % [first.get_basename(), pilot, first.get_extension()]


static func save_path(pilot := 0) -> String:
	return path(save_file, pilot if pilot > 0 else current)


static func exists(pilot: int) -> bool:
	return not card(pilot).is_empty()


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
		"at": saved.saved_at(FileAccess.get_modified_time(file)),
	}


static func last_flown() -> int:
	var best := 0
	var latest := -INF
	for pilot in range(1, COUNT + 1):
		var c := card(pilot)
		if not c.is_empty() and float(c["at"]) > latest:
			best = pilot
			latest = c["at"]
	return best


static func first_empty() -> int:
	for pilot in range(1, COUNT + 1):
		if not exists(pilot):
			return pilot
	return 0


static func erase(pilot: int) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path(pilot)))


static func span(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	if minutes < 1:
		return Loc.t(&"TIME_UNDER_A_MINUTE")
	if minutes < 60:
		return Loc.t(&"TIME_MINUTES") % minutes
	return Loc.t(&"TIME_HOURS_MINUTES") % [minutes / 60, minutes % 60]


static func ago(at: float, now := Time.get_unix_time_from_system()) -> String:
	var s := maxf(now - at, 0.0)
	if s < 60.0:
		return Loc.t(&"TIME_JUST_NOW")
	if s < 3600.0:
		return Loc.t(&"TIME_MINUTES_AGO") % int(s / 60.0)
	if s < 86400.0:
		return Loc.t(&"TIME_HOURS_AGO") % int(s / 3600.0)
	var days := int(s / 86400.0)
	return Loc.t(&"TIME_DAY_AGO") if days == 1 else Loc.t(&"TIME_DAYS_AGO") % days
