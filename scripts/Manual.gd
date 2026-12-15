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
## Write it as a working handbook: numbered by section, checklists of item and action, CAUTION
## and NOTE set apart. Plain words, no jokes and no attitude; those belong to the crew.
##
## A page's `clears` is the ledger flag that lifts its bars for good: the disc out of SRV-7's
## mechanical bay (MechBay) for the regulator. A page with bars and no `clears` stays dark. The
## orbit page's other half is a second copy, for after the storm (#357).

const CONTROLS := "4.1"
const REGULATOR := "8.3"
const ORBIT := "4.6"
## What stands for each letter under a bar (ManualTab draws them solid).
const BAR := "█"

## A page: its handbook `section` and `title`, an optional `intro` line, the checklist (`checks`,
## each [item, action], drawn with a dotted leader between), then an optional `caution` (boxed),
## `note` and `foot`. The controls page's items are numbered on its drawing (ManualFigure).
const PAGES: Array[Dictionary] = [
	{"id": CONTROLS, "section": "SECTION 4  NORMAL PROCEDURES", "title": "PREFLIGHT",
		"intro": "CHECK EACH STATION IN ORDER. NUMBERS MATCH FIG 4.1.",
		"checks": [["MAIN DRIVE", "THRUST, FORWARD"], ["NOSE JETS", "REVERSE, BRAKE"], ["TURN JETS", "NOSE LEFT, RIGHT"],
			["SIDE JETS", "STRAFE, SIDEWAYS"], ["BOOST CELL", "REGULATED"]],
		"note": "APPLY THRUST TO UNDOCK. REGULATOR REMOVAL, SEE 8.3.",
		"foot": "DEBA MK 5 OPERATING MANUAL, REVISION 9"},
	{"id": REGULATOR, "section": "SECTION 8  SERVICING", "title": "REGULATOR, REMOVAL", "clears": Progress.MANUAL_DISC,
		"checks": [["{BERTH}", "{CLEAR}"], ["{BOOST}", "{TAP} 3 {TIMES}"], ["{BOOST}", "{HOLD} 3 {SECONDS}"], ["{PIN}", "{BROKEN}"]],
		"caution": "{THE HULL WILL SHAKE}. DO NOT {RELEASE BOOST UNTIL THE PIN BREAKS}.",
		"note": "REMOVAL VOIDS THE WARRANTY."},
	{"id": ORBIT, "section": "SECTION 4  NORMAL PROCEDURES", "title": "{ORBIT}, ENTRY",
		"checks": [["{DUST RING}", "{ENTER}"], ["{SPEED}", "{MATCH DUST}"], ["{THRUST}", "{OFF}"], ["{STRAFE JETS}", "{BOTH}, HOLD"],
			["{FINS}", "{OUT}"]],
		"note": "{THE SHIP WILL DROP INTO ORBIT}. {TO LEAVE}, {FLY OUT PAST THE RING}."},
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


## Every line of `p`'s text, the checklist's items and actions among them.
static func texts(p: Dictionary) -> PackedStringArray:
	var out := PackedStringArray([p["title"]])
	for key in ["section", "intro", "caution", "note", "foot"]:
		if p.has(key):
			out.append(p[key])
	for check: Array in p["checks"]:
		out.append_array(check)
	return out


static func _has_bars(p: Dictionary) -> bool:
	return Array(texts(p)).any(func(t: String) -> bool: return t.contains("{"))
