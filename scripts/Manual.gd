class_name Manual

## The ship's own handbook, as data: what the Log's SHIP tab (ManualTab) shows. Author a page
## here; the tab only lists and draws them.
##
## It came with the ship, and most of it is blacked out. What the black hides already works
## (Regulator, PlanetDescent.fins_out): the manual only says how. Dalla points at it
## once the pilot's first block is in (CrewLines.LESSON, CUT_MANUAL); nobody mentions the rest. That the boost is regulated is in the open; how to take the regulator off is not. Words
## in `{braces}` are under a bar while the page is dark (is_dark), and the bars are the length of
## what they hide, letter for letter.
##
## Write it as a working handbook: numbered by section, checklists of item and action, CAUTION
## and NOTE set apart. Plain words, no jokes and no attitude; those belong to the crew.
##
## It opens on the ship itself: her stats as printed, not what she has now, and a drawing of her.
##
## A page's `clears` is the ledger flag that lifts its bars for good. A page with bars and no
## `clears` stays dark. The orbit page's other half is a second copy, for after the storm (#357).
##
## The regulator page is `locked` as well: the Foreman's service key clears it, typed into the
## page's lock (ServiceLock) from words and numbers the pilot has found. The key is a dumb one, his
## dead goldfish and the shift she came aboard, and the halves are in different corners of SRV-7's
## mechanical bay (MechBay). The lock offers KEY_START, what anyone would try
## first, then each find's word and number in the order they were found.

##
## The salvage pages are not there from the start: Dalla's lesson puts them in (has_salvage). They
## can be had a second time, off MOSS (TraderStock.MARKED_PAGES): the same pages with another
## pilot's marks over them (is_marked, drawn by ManualPen). The printed page is wrong about one
## thing, CAPACITY, and the marks say so: blocks stack (Ship.stack). Until the pilot has been on a
## page since it was marked it is new (is_new): its row in the list glows.

const SHIP := "1.1"
const CONTROLS := "4.1"
const ORBIT := "4.6"
const HARVESTING := "5.1"
const TOWING := "5.2"
const REGULATOR := "8.3"
## What stands for each letter under a bar (ManualTab draws them solid).
const BAR := "█"

## The Foreman's service key, in the order it goes in, and his hint for it.
const KEY: Array[String] = ["PICKLE", "214"]
const KEY_HINT := "MY BEST GIRL + THE SHIFT SHE CAME ABOARD"
## What the lock offers before anything is found, [words, numbers]: everyone's first guess.
const KEY_START: Array[Array] = [["ADMIN", "PASSWORD", "BOSS"], ["1234", "0000", "1"]]
## The most picks the key line takes.
const KEY_ROOM := 4

## A page: its handbook `section` and `title` (`row` where the list calls it something shorter),
## an optional `intro` line, `stats` ([name, value]), the checklist (`checks`, each [item, action],
## drawn with a dotted leader between, or just [step]), then an optional `caution` (boxed),
## `rating` ([what, how much], under the steps and no part of them) and `note`. In the order of
## their numbers, so a section's pages are together: the tab heads each section once. The controls
## page's items are numbered on its drawing (ManualFigure).
const PAGES: Array[Dictionary] = [
	{"id": SHIP, "section": "SECTION 1  INTRODUCTION", "title": "DEBA MARK 5", "row": "DEBA MK 5",
		"intro": "OPERATING MANUAL, REVISION 9",
		"stats": [["CREW", "1"], ["THRUST", "262"], ["CRUISE SPEED", "300"], ["BOOST TYPE", "ION PULSE"],
			["BOOST CELL", "150"], ["BATTERY", "4.5 KW"], ["ANTENNA RANGE", "280"]],
		"checks": []},
	{"id": CONTROLS, "section": "SECTION 4  NORMAL PROCEDURES", "title": "PREFLIGHT",
		"intro": "CHECK EACH STATION IN ORDER. NUMBERS MATCH FIG 4.1.",
		"checks": [["MAIN DRIVE", "THRUST, FORWARD"], ["NOSE JETS", "REVERSE, BRAKE"], ["TURN JETS", "NOSE LEFT, RIGHT"],
			["SIDE JETS", "STRAFE, SIDEWAYS"], ["BOOST CELL", "REGULATED"]],
		"note": "APPLY THRUST TO UNDOCK. REGULATOR REMOVAL, SEE 8.3."},
	{"id": ORBIT, "section": "SECTION 4  NORMAL PROCEDURES", "title": "{ORBIT}, ENTRY",
		"checks": [["{DUST RING}", "{ENTER}"], ["{SPEED}", "{MATCH DUST}"], ["{THRUST}", "{OFF}"], ["{STRAFE JETS}", "{BOTH}, HOLD"],
			["{FINS}", "{OUT}"]],
		"note": "{THE SHIP WILL DROP INTO ORBIT}. {TO LEAVE}, {FLY OUT PAST THE RING}."},
	{"id": HARVESTING, "section": "SECTION 5  SALVAGE", "title": "HARVESTING", "salvage": true,
		"checks": [["CLOSE IN"], ["START THE CUT"], ["STOP IN THE BAND"]],
		"caution": "A LATE CUT SPOILS THE YIELD.",
		"note": "SCRAP PAYS MORE THAN PLATING."},
	{"id": TOWING, "section": "SECTION 5  SALVAGE", "title": "TOWING", "salvage": true,
		"checks": [["LINE UP WITH LUG"], ["CLAMP"], ["TOW TO CARGO BAY"], ["RELEASE"]],
		"caution": "TURN SLOWLY UNDER LOAD.",
		"rating": ["CAPACITY", "1 BLOCK"]},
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


## The pages in the manual now, in order.
static func pages(progress: Progress) -> Array[Dictionary]:
	return PAGES.filter(func(p: Dictionary) -> bool: return not p.get("salvage", false) or has_salvage(progress))


## Whether the salvage pages are in: Dalla's lesson is over, or the first day is (a save from
## before they were, or a lesson cut short), or MOSS's copy was bought.
static func has_salvage(progress: Progress) -> bool:
	return progress != null and (progress.flagged(Progress.SALVAGE_TAUGHT) \
		or progress.flagged(Progress.MANUAL_MARKED) or progress.stage() != Progress.Stage.DAY_1)


## Whether `p` is the copy with a pilot's marks on it.
static func is_marked(p: Dictionary, progress: Progress) -> bool:
	return p.get("salvage", false) and progress != null and progress.flagged(Progress.MANUAL_MARKED)


## Whether `p` has marks on it the pilot hasn't looked at yet (Progress.MARKS_SEEN).
static func is_new(p: Dictionary, progress: Progress) -> bool:
	return is_marked(p, progress) and not progress.holds(Progress.MARKS_SEEN, p["id"])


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
	var words: Array[String] = []
	words.assign(KEY_START[0])
	var numbers: Array[String] = []
	numbers.assign(KEY_START[1])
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
	for key in ["section", "intro", "caution", "note"]:
		if p.has(key):
			out.append(p[key])
	out.append_array(p.get("rating", []))
	for check: Array in p.get("stats", []) + p["checks"]:
		out.append_array(check)
	return out


static func _has_bars(p: Dictionary) -> bool:
	return Array(texts(p)).any(func(t: String) -> bool: return t.contains("{"))
