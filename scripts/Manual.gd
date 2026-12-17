class_name Manual

const SHIP := "1.1"
const CONTROLS := "4.1"
const ORBIT := "4.6"
const HARVESTING := "5.1"
const TOWING := "5.2"
const REGULATOR := "8.3"
const BAR := "█"

const KEY: Array[String] = ["PICKLE", "214"]
const KEY_HINT := "MY BEST GIRL + THE SHIFT SHE CAME ABOARD"
const KEY_START: Array[Array] = [["ADMIN", "PASSWORD", "BOSS"], ["1234", "0000", "1"]]
const KEY_ROOM := 4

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


static func pages(progress: Progress) -> Array[Dictionary]:
	return PAGES.filter(func(p: Dictionary) -> bool: return not p.get("salvage", false) or has_salvage(progress))


static func has_salvage(progress: Progress) -> bool:
	return progress != null and (progress.flagged(Progress.SALVAGE_TAUGHT) \
		or progress.flagged(Progress.MANUAL_MARKED) or progress.stage() != Progress.Stage.DAY_1)


static func is_marked(p: Dictionary, progress: Progress) -> bool:
	return p.get("salvage", false) and progress != null and progress.flagged(Progress.MANUAL_MARKED)


static func is_new(p: Dictionary, progress: Progress) -> bool:
	return is_marked(p, progress) and not progress.holds(Progress.MARKS_SEEN, p["id"])


static func is_dark(p: Dictionary, progress: Progress) -> bool:
	if not _has_bars(p):
		return false
	return not p.has("clears") or progress == null or not progress.flagged(p["clears"])


static func is_locked(p: Dictionary, progress: Progress) -> bool:
	return p.get("locked", false) and is_dark(p, progress)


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


static func fits(picked: Array) -> bool:
	return Array(picked) == Array(KEY)


static func shown(text: String, dark: bool) -> String:
	var out := ""
	var under := false
	for c in text:
		if c == "{" or c == "}":
			under = c == "{"
		else:
			out += BAR if dark and under and c != " " and c != "," else c
	return out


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
