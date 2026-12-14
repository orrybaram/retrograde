class_name Manual

## The ship's own handbook, as data: what the Log's MANUAL tab (ManualTab) shows. Author a page
## here; the tab only lists and draws them.
##
## It came with the ship, and most of it is blacked out. What the black hides already works
## (Regulator, PlanetDescent.fins_out): the manual only says how, and nobody tells the pilot to
## look. That the boost is regulated is in the open; how to take the regulator off is not. Words
## in `{braces}` are under a bar while the page is dark (is_dark), and the bars are the length of
## what they hide, letter for letter.
##
## A page's `clears` is the ledger flag that lifts its bars for good: the disc out of SRV-7's
## mechanical bay (MechBay) for the regulator. A page with bars and no `clears` stays dark. The
## orbit page's other half is a second copy, for after the storm (#357).

const CONTROLS := "2.1"
const REGULATOR := "4.3"
const ORBIT := "6.1"
## What stands for each letter under a bar (ManualTab draws them solid).
const BAR := "█"

const PAGES: Array[Dictionary] = [
	{"id": CONTROLS, "title": "CONTROLS", "intro": "READ THIS BEFORE YOU TOUCH ANYTHING.",
		"steps": ["THRUST. GOES.", "REVERSE. STOPS.", "TURN. LEFT OR RIGHT.", "STRAFE. LEFT OR RIGHT.",
			"BOOST. REGULATED FOR NOVICE PILOTS."],
		"foot": "DEBA MK 5 HANDBOOK, REV 9"},
	{"id": REGULATOR, "title": "REGULATOR, REMOVAL", "clears": Progress.MANUAL_DISC,
		"intro": "EVERY HULL LEAVES THE YARD WITH A {BURN}. THE REGULATOR KEEPS IT SHUT.",
		"steps": ["{CLEAR OF THE BERTH}.", "{TAP BOOST} THREE {TIMES}. THE {PIN WILL KNOCK}.",
			"THEN {HOLD BOOST}. {COUNT THREE}.", "{IT WILL SHAKE}. DO NOT {LET GO}."],
		"foot": "REMOVAL VOIDS YOUR COVER."},
	{"id": ORBIT, "title": "{ORBIT}, ENTRY",
		"intro": "{A WORLD SEEN SMALL IS SEEN FROM ABOVE}. THIS IS THE {WAY DOWN}.",
		"steps": ["{FIND THE RING}. ITS {DUST} KEEPS {ITS OWN PACE}.", "{MATCH THE DUST} UNTIL IT {STANDS STILL}.",
			"{THRUST OFF}. HOLD {BOTH STRAFE JETS}. {THE FINS COME OUT}.", "HOLD UNTIL {SHE DROPS}."],
		"foot": "{TO COME BACK UP, FLY OUT}."},
]


static func page(id: String) -> Dictionary:
	for p in PAGES:
		if p["id"] == id:
			return p
	return {}


## Whether `p` still has its bars, by what `progress` holds.
static func is_dark(p: Dictionary, progress: Progress) -> bool:
	if not _has_bars(p):
		return false
	return not p.has("clears") or progress == null or not progress.flagged(p["clears"])


## `text` as it reads: the words in braces, or a BAR for each of their letters while `dark`.
static func shown(text: String, dark: bool) -> String:
	var out := ""
	var under := false
	for c in text:
		if c == "{" or c == "}":
			under = c == "{"
		else:
			out += BAR if dark and under and c != " " and c != "," else c
	return out


static func _has_bars(p: Dictionary) -> bool:
	return ([p["title"], p["intro"], p["foot"]] + p["steps"]).any(func(t: String) -> bool: return t.contains("{"))
