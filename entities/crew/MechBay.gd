extends RefCounted
class_name MechBay

const FIRST_DAY := 4
const ID := "bay"
const PLACE := "MECHANICAL BAY"
const MOMENT := {"id": ID, "who": "", "place": PLACE, "text": "Look in on the mechanical bay"}

const ENTER: Array = [
	["", "The mechanical bay. Nobody's in. One work light is on over the bench, and something under a tarp is ticking as it cools."],
	["", "You've never been in here without somebody telling you not to touch things."],
]
const ENTER_AGAIN: Array = [["", "The mechanical bay. Still nobody."]]
const ENTER_OPEN: Array = [["", "The mechanical bay. Still nobody. The bottom drawer is hanging open, the way you left it."]]
const SPOTS: Array[Dictionary] = [
	{"id": "tarp", "text": "Look under the tarp", "again": "Look under the tarp again", "finds": ["CUTTER", "11"], "lines": [
		["", "Ollo's hot cutter, in pieces. There's a repair ticket tied to it."],
		["", "There are 11 more tickets under that one."],
	]},
	{"id": "drawers", "text": "Go through the drawers", "again": "Go through the drawers again", "finds": ["FORK", "40"], "lines": [
		["", "A box of 40 fuses, one missing. A fork."],
		["", "The bottom drawer is stuck."],
	]},
	{"id": "lockers", "text": "Check the lockers", "again": "Check the lockers again", "lines": [
		["", "Four lockers, three with names on tape: Bex, Dalla, Ollo."],
		["", "The fourth has a pair of gloves in it, about your size. No tape yet."],
	]},
	{"id": "bench", "text": "Look under the bench", "again": "Look under the bench again", "finds": ["PICKLE", "3"], "lines": [
		["", "A fish tank with no water in it. Gravel, and a plastic castle with 3 towers, one snapped off."],
		["", "A brass plate is screwed to the lid: PICKLE. Somebody keeps it polished."],
	]},
	{"id": "coat", "text": "Go through the coat by the hatch", "again": "Go through the coat again", "finds": ["FOREMAN", "214"], "lines": [
		["", "On the hook by the hatch, a work coat with FOREMAN stencilled across the back."],
		["", "A photo in the pocket: a fish in a bag, held up to the bridge window. On the back: FIRST DAY HOME. SHIFT 214."],
	]},
]
const KICK := {"id": "kick", "text": "Give the bottom drawer a kick", "again": "Look in the bottom drawer again",
	"finds": ["R.I.P.", "1039"], "lines": [
	["", "It comes open. Rags, mostly."],
	["", "Under them, a little plastic sign with marker on it: R.I.P. SHIFT 1039."],
]}
const LEAVE := {"id": "leave", "text": "Back to the corridor", "lines": [["", "You pull the hatch to behind you."]]}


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
