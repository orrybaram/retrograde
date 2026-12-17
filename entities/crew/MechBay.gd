extends RefCounted
class_name MechBay

const FIRST_DAY := 4
const ID := "bay"
const PLACE := &"BAY_PLACE"
const MOMENT := {"id": ID, "who": "", "place": PLACE, "text": &"BAY_MOMENT_TEXT"}

const ENTER: Array = [
	["", &"BAY_ENTER_1"],
	["", &"BAY_ENTER_2"],
]
const ENTER_AGAIN: Array = [["", &"BAY_ENTER_AGAIN"]]
const ENTER_OPEN: Array = [["", &"BAY_ENTER_OPEN"]]
const SPOTS: Array[Dictionary] = [
	{"id": "tarp", "text": &"BAY_SPOTS_TARP_TEXT", "again": &"BAY_SPOTS_TARP_AGAIN", "finds": ["CUTTER", "11"], "lines": [
		["", &"BAY_SPOTS_TARP_1"],
		["", &"BAY_SPOTS_TARP_2"],
	]},
	{"id": "drawers", "text": &"BAY_SPOTS_DRAWERS_TEXT", "again": &"BAY_SPOTS_DRAWERS_AGAIN", "finds": ["FORK", "40"], "lines": [
		["", &"BAY_SPOTS_DRAWERS_1"],
		["", &"BAY_SPOTS_DRAWERS_2"],
	]},
	{"id": "lockers", "text": &"BAY_SPOTS_LOCKERS_TEXT", "again": &"BAY_SPOTS_LOCKERS_AGAIN", "lines": [
		["", &"BAY_SPOTS_LOCKERS_1"],
		["", &"BAY_SPOTS_LOCKERS_2"],
	]},
	{"id": "bench", "text": &"BAY_SPOTS_BENCH_TEXT", "again": &"BAY_SPOTS_BENCH_AGAIN", "finds": ["PICKLE", "3"], "lines": [
		["", &"BAY_SPOTS_BENCH_1"],
		["", &"BAY_SPOTS_BENCH_2"],
	]},
	{"id": "coat", "text": &"BAY_SPOTS_COAT_TEXT", "again": &"BAY_SPOTS_COAT_AGAIN", "finds": ["FOREMAN", "214"], "lines": [
		["", &"BAY_SPOTS_COAT_1"],
		["", &"BAY_SPOTS_COAT_2"],
	]},
]
const KICK := {"id": "kick", "text": &"BAY_KICK_TEXT", "again": &"BAY_KICK_AGAIN",
	"finds": ["R.I.P.", "1039"], "lines": [
	["", &"BAY_KICK_1"],
	["", &"BAY_KICK_2"],
]}
const LEAVE := {"id": "leave", "text": &"BAY_LEAVE_TEXT", "lines": [["", &"BAY_LEAVE"]]}


static func is_open(progress: Progress, day: int) -> bool:
	return day >= FIRST_DAY and not progress.flagged(Progress.SERVICE_KEY)


static func moment(progress: Progress) -> Dictionary:
	return MOMENT.merged({"dim": progress.holds(Progress.BAY_LOOKED, KICK["id"])})


static func enter_lines(progress: Progress) -> Array:
	if progress.count(Progress.BAY_LOOKED) == 0:
		return ENTER
	return ENTER_OPEN if progress.holds(Progress.BAY_LOOKED, KICK["id"]) else ENTER_AGAIN


static func offers(progress: Progress) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all_seen := true
	for spot in SPOTS:
		out.append(_as_offered(spot, progress))
		all_seen = all_seen and progress.holds(Progress.BAY_LOOKED, spot["id"])
	if all_seen or progress.holds(Progress.BAY_LOOKED, KICK["id"]):
		out.append(_as_offered(KICK, progress))
	out.append(LEAVE)
	return out


static func do(progress: Progress, id: String) -> void:
	if id != LEAVE["id"]:
		progress.mark(Progress.BAY_LOOKED, id)


static func finds(id: String) -> Array:
	for spot in SPOTS + [KICK]:
		if spot["id"] == id:
			return spot.get("finds", [])
	return []


static func _as_offered(spot: Dictionary, progress: Progress) -> Dictionary:
	if not progress.holds(Progress.BAY_LOOKED, spot["id"]):
		return spot
	var again := spot.duplicate()
	again["text"] = spot["again"]
	again["dim"] = true
	return again
