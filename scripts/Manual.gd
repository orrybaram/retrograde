class_name Manual

## The ship's own handbook, as data: what the Log's MANUAL tab (ManualTab) shows. Author a page
## here; the tab only lists and draws them.
##
## It came with the ship, and most of it is blacked out. What the black hides already works
## (Regulator, PlanetDescent.fins_out): the manual only says how. Dalla says on day 1 that the
## controls are in here and how to open it (CrewDays.DALLA_MANUAL); nobody mentions the rest. That the boost is regulated is in the open; how to take the regulator off is not. Words
## in `{braces}` are under a bar while the page is dark (is_dark), and the bars are the length of
## what they hide, letter for letter.
##
## Write it as a working handbook: numbered by section, checklists of item and action, CAUTION
## and NOTE set apart. Plain words, no jokes and no attitude; those belong to the crew.
##
## A page's `clears` is the ledger flag that lifts its bars for good. A page with bars and no
## `clears` stays dark. The orbit page's other half is a second copy, for after the storm (#357).
##
## The regulator page is `locked` as well: the Foreman's service key clears it, typed into the
## page's lock (ServiceLock) from words and numbers the pilot has found. The key is a dumb one, his
## dead goldfish and the shift she came aboard, and the halves are in different corners of SRV-7's
## mechanical bay (MechBay). The lock offers only what has been found: KEY_START, out of the
## manual itself, then each find's word and number in the order they were found, so its two
## columns stay even.

const CONTROLS := "4.1"
const REGULATOR := "8.3"
const ORBIT := "4.6"
## What stands for each letter under a bar (ManualTab draws them solid).
const BAR := "█"

## The Foreman's service key, in the order it goes in, and his hint for it.
const KEY: Array[String] = ["PICKLE", "214"]
const KEY_HINT := "MY BEST GIRL + THE SHIFT SHE CAME ABOARD"
const KEY_BY := "FOREMAN"
## What the lock offers before anything is found: off the manual's own cover (DEBA, revision 9).
const KEY_START: Array[String] = ["DEBA", "9"]
## The most picks the key line takes.
const KEY_ROOM := 4

## A page: its handbook `section` and `title`, an optional `intro` line, the checklist (`checks`,
## each [item, action], drawn with a dotted leader between), then an optional `caution` (boxed),
## `note` and `foot`. In the order of their numbers, so a section's pages are together: the tab
## heads each section once. The controls page's items are numbered on its drawing (ManualFigure).
const PAGES: Array[Dictionary] = [
	{"id": CONTROLS, "section": "SECTION 4  NORMAL PROCEDURES", "title": "PREFLIGHT",
		"intro": "CHECK EACH STATION IN ORDER. NUMBERS MATCH FIG 4.1.",
		"checks": [["MAIN DRIVE", "THRUST, FORWARD"], ["NOSE JETS", "REVERSE, BRAKE"], ["TURN JETS", "NOSE LEFT, RIGHT"],
			["SIDE JETS", "STRAFE, SIDEWAYS"], ["BOOST CELL", "REGULATED"]],
		"note": "APPLY THRUST TO UNDOCK. REGULATOR REMOVAL, SEE 8.3.",
		"foot": "DEBA MK 5 OPERATING MANUAL, REVISION 9"},
	{"id": ORBIT, "section": "SECTION 4  NORMAL PROCEDURES", "title": "{ORBIT}, ENTRY",
		"checks": [["{DUST RING}", "{ENTER}"], ["{SPEED}", "{MATCH DUST}"], ["{THRUST}", "{OFF}"], ["{STRAFE JETS}", "{BOTH}, HOLD"],
			["{FINS}", "{OUT}"]],
		"note": "{THE SHIP WILL DROP INTO ORBIT}. {TO LEAVE}, {FLY OUT PAST THE RING}."},
	{"id": REGULATOR, "section": "SECTION 8  SERVICING", "title": "REGULATOR, REMOVAL", "clears": Progress.SERVICE_KEY,
		"locked": true,
		"checks": [["{BERTH}", "{CLEAR}"], ["{BOOST}", "{TAP} 3 {TIMES}"], ["{BOOST}", "{HOLD} 3 {SECONDS}"], ["{PIN}", "{BROKEN}"]],
		"caution": "{THE HULL WILL SHAKE}. DO NOT {RELEASE BOOST UNTIL THE PIN BREAKS}.",
		"note": "REMOVAL VOIDS THE WARRANTY."},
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


## Whether `p` is dark behind the service lock: what ServiceLock opens on.
static func is_locked(p: Dictionary, progress: Progress) -> bool:
	return p.get("locked", false) and is_dark(p, progress)


## What the lock offers, as [words, numbers]: KEY_START, then each bay find's in the order found.
static func key_columns(progress: Progress) -> Array:
	var words: Array[String] = [KEY_START[0]]
	var numbers: Array[String] = [KEY_START[1]]
	if progress:
		for id in progress.list(Progress.BAY_LOOKED):
			var found := MechBay.finds(id)
			if not found.is_empty():
				words.append(found[0])
				numbers.append(found[1])
	return [words, numbers]


## Whether `picked`, in order, is the key.
static func fits(picked: Array) -> bool:
	return Array(picked) == Array(KEY)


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
