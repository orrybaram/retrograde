extends RefCounted
class_name MechBay

## SRV-7's mechanical bay with nobody in it: what the pilot finds poking round it (StationPage).
## From FIRST_DAY, the crew's first quiet day, it is one of the day's moments (CrewTalk) until the
## Foreman's service key has gone into the manual (Manual, ServiceLock). Five spots to look at in
## any order, then the stuck drawer. The two halves of the key are in different spots: his dead
## goldfish's name on her empty tank, the shift she came aboard on a photo in his coat. The drawer
## has the shift she died, the one wrong number that fits the hint.
##
## Every find gives the lock one word and one number (`finds`), so its two columns stay even. The
## lines mark none of them: the pilot reads the bay, not a list. A spot looked at stays on offer,
## dimmed, so nothing that matters is said only once. What was looked at is kept in the ledger
## (Progress.BAY_LOOKED), in the order it was found.

## The first day of CrewTalk.DAYS with no chats.
const FIRST_DAY := 4
const ID := "bay"
const PLACE := "MECHANICAL BAY"
## The moment, as CrewTalk offers it: nobody's, so it is never one person twice.
const MOMENT := {"id": ID, "who": "", "place": PLACE, "text": "Look in on the mechanical bay"}

const ENTER: Array = [
	["", "The mechanical bay. Nobody's in. One work light is on over the bench, and something under a tarp is ticking as it cools."],
	["", "You've never been in here without somebody telling you not to touch things."],
]
const ENTER_AGAIN: Array = [["", "The mechanical bay. Still nobody."]]
## Back with the drawer kicked open: what the reply about it is about, since the kick may be days old.
const ENTER_OPEN: Array = [["", "The mechanical bay. Still nobody. The bottom drawer is hanging open, the way you left it."]]
## A spot is {id, text (the first time), again (after), lines, finds: [word, number] or none}.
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
## Once every spot has been looked at.
const KICK := {"id": "kick", "text": "Give the bottom drawer a kick", "again": "Look in the bottom drawer again",
	"finds": ["R.I.P.", "1039"], "lines": [
	["", "It comes open. Rags, mostly."],
	["", "Under them, a little plastic sign with marker on it: R.I.P. SHIFT 1039."],
]}
const LEAVE := {"id": "leave", "text": "Back to the corridor", "lines": [["", "You pull the hatch to behind you."]]}


## Whether the bay still has something in it on calendar `day`.
static func is_open(progress: Progress, day: int) -> bool:
	return day >= FIRST_DAY and not progress.flagged(Progress.SERVICE_KEY)


## The moment as offered now: dimmed once the drawer is open, with nothing new left in here.
static func moment(progress: Progress) -> Dictionary:
	return MOMENT.merged({"dim": progress.holds(Progress.BAY_LOOKED, KICK["id"])})


static func enter_lines(progress: Progress) -> Array:
	if progress.count(Progress.BAY_LOOKED) == 0:
		return ENTER
	return ENTER_OPEN if progress.holds(Progress.BAY_LOOKED, KICK["id"]) else ENTER_AGAIN


## What there is to do in it now, the way out last: every spot, the drawer once they have all been
## looked at, each by its `again` and dimmed once done.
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


## `id` done: kept, in the order found.
static func do(progress: Progress, id: String) -> void:
	if id != LEAVE["id"]:
		progress.mark(Progress.BAY_LOOKED, id)


## The word and number spot `id` gives the lock, or [] (the lockers, the way out).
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
