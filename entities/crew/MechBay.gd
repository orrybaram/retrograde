extends RefCounted
class_name MechBay

## SRV-7's mechanical bay with nobody in it: what the pilot finds poking round it (StationPage).
## From FIRST_DAY, the crew's first quiet day, it is one of the day's moments (CrewTalk) until the
## disc in it is found. Three spots to look at in any order, then the stuck drawer, then the disc,
## which clears the manual's regulator page (Manual). No hurry: what was looked at is kept in the
## ledger (Progress.BAY_LOOKED), so leaving and coming back goes on from there.
##
## Nobody says what the disc is for, and it opens nothing but the page.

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
## Back with only the drawer left, and back with it open: what the one reply is about, since the
## lines that set it up may be days old.
const ENTER_STUCK: Array = [["", "The mechanical bay. Still nobody. The *bottom drawer* is still stuck."]]
const ENTER_DISC: Array = [
	["", "The mechanical bay. Still nobody. The *bottom drawer* is hanging open, the way you left it."],
	["", "The disc is still in there on the rags. *SHIP MECHANICS DOCS*, it says."],
]
const SPOTS: Array[Dictionary] = [
	{"id": "tarp", "text": "Look under the tarp", "lines": [
		["", "Ollo's hot cutter, in pieces. There's a repair ticket tied to it."],
		["", "There are eleven more tickets under that one."],
	]},
	{"id": "drawers", "text": "Go through the drawers", "lines": [
		["", "Fuses. Fuses. A fork. Fuses."],
		["", "The *bottom drawer* is stuck."],
	]},
	{"id": "lockers", "text": "Check the lockers", "lines": [
		["", "Four lockers, three with names on tape."],
		["", "The fourth has a pair of gloves in it, about your size. No tape yet."],
	]},
]
## Once every spot has been looked at.
const KICK := {"id": "kick", "text": "Give the bottom drawer a kick", "lines": [
	["", "It comes open. Rags, mostly."],
	["", "Under them is a disc with *SHIP MECHANICS DOCS* written on it in marker."],
]}
## Once the drawer is open. The last of it: the bay is done with.
const LOAD := {"id": "load", "text": "Load up the disc", "lines": [
	["", "You take it out to the ship and feed it to the reader. It grinds for a while."],
	["", "One page of your *manual* comes back clean."],
]}
const LEAVE := {"id": "leave", "text": "Back to the corridor", "lines": [["", "You pull the hatch to behind you."]]}


## Whether the bay still has something in it on calendar `day`.
static func is_open(progress: Progress, day: int) -> bool:
	return day >= FIRST_DAY and not progress.flagged(Progress.MANUAL_DISC)


static func enter_lines(progress: Progress) -> Array:
	if progress.count(Progress.BAY_LOOKED) == 0:
		return ENTER
	var next: String = offers(progress)[0]["id"]
	if next == LOAD["id"]:
		return ENTER_DISC
	return ENTER_STUCK if next == KICK["id"] else ENTER_AGAIN


## What there is to do in it now, the way out last.
static func offers(progress: Progress) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if progress.holds(Progress.BAY_LOOKED, KICK["id"]):
		out.append(LOAD)
	else:
		for spot in SPOTS:
			if not progress.holds(Progress.BAY_LOOKED, spot["id"]):
				out.append(spot)
		if out.is_empty():
			out.append(KICK)
	out.append(LEAVE)
	return out


## `id` done: kept, and with the disc loaded the manual's page is clean for good.
static func do(progress: Progress, id: String) -> void:
	if id == LOAD["id"]:
		progress.flag(Progress.MANUAL_DISC)
	elif id != LEAVE["id"]:
		progress.mark(Progress.BAY_LOOKED, id)
