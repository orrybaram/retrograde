class_name Manual

const SHIP := "1.1"
const CONTROLS := "4.1"
const ORBIT := "4.6"
const HARVESTING := "5.1"
const TOWING := "5.2"
const REGULATOR := "8.3"
const BAR := "█"

const KEY: Array[String] = ["PICKLE", "214"]
const KEY_HINT := &"MANUAL_KEY_HINT"
const KEY_START: Array[Array] = [["ADMIN", "PASSWORD", "BOSS"], ["1234", "0000", "1"]]
const KEY_ROOM := 4

const PAGES: Array[Dictionary] = [
	{"id": SHIP, "section": "1", "chapter": &"MANUAL_CHAPTER_INTRODUCTION", "title": "DEBA MARK 5", "row": "DEBA MK 5",
		"intro": &"MANUAL_SHIP_INTRO",
		"issuer": &"MANUAL_SHIP_ISSUED_BY",
		"property": &"MANUAL_SHIP_PROPERTY",
		"stats": [[&"MANUAL_SHIP_CREW", "1"], [&"MANUAL_SHIP_THRUST", "262"], [&"MANUAL_SHIP_CRUISE_SPEED", "300"], [&"MANUAL_SHIP_BOOST_TYPE", &"MANUAL_SHIP_ION_PULSE"],
			[&"MANUAL_SHIP_BOOST_CELL", "150"], [&"MANUAL_SHIP_BATTERY", "4.5 KW"], [&"MANUAL_SHIP_ANTENNA_RANGE", "280"],
			[&"MANUAL_SHIP_OPERATOR", Names.COMPANY_SHORT]],
		"checks": []},
	{"id": CONTROLS, "section": "4", "chapter": &"MANUAL_CHAPTER_NORMAL_PROCEDURES", "title": &"MANUAL_CONTROLS_TITLE",
		"intro": &"MANUAL_CONTROLS_INTRO",
		"checks": [[&"MANUAL_CONTROLS_MAIN_DRIVE", &"MANUAL_CONTROLS_THRUST_FORWARD"], [&"MANUAL_CONTROLS_NOSE_JETS", &"MANUAL_CONTROLS_REVERSE_BRAKE"], [&"MANUAL_CONTROLS_TURN_JETS", &"MANUAL_CONTROLS_NOSE_LEFT_RIGHT"],
			[&"MANUAL_CONTROLS_SIDE_JETS", &"MANUAL_CONTROLS_STRAFE_SIDEWAYS"], [&"MANUAL_CONTROLS_BOOST_CELL", &"MANUAL_CONTROLS_REGULATED"]],
		"note": &"MANUAL_CONTROLS_NOTE"},
	{"id": ORBIT, "section": "4", "chapter": &"MANUAL_CHAPTER_NORMAL_PROCEDURES", "title": &"MANUAL_ORBIT_TITLE",
		"checks": [[&"MANUAL_ORBIT_DUST_RING", &"MANUAL_ORBIT_ENTER"], [&"MANUAL_ORBIT_SPEED", &"MANUAL_ORBIT_MATCH_DUST"], [&"MANUAL_ORBIT_THRUST", &"MANUAL_ORBIT_OFF"], [&"MANUAL_ORBIT_STRAFE_JETS", &"MANUAL_ORBIT_BOTH_HOLD"],
			[&"MANUAL_ORBIT_FINS", &"MANUAL_ORBIT_OUT"]],
		"note": &"MANUAL_ORBIT_NOTE"},
	{"id": HARVESTING, "section": "5", "chapter": &"MANUAL_CHAPTER_SALVAGE", "title": &"MANUAL_HARVESTING_TITLE", "salvage": true,
		"checks": [[&"MANUAL_HARVESTING_CLOSE_IN"], [&"MANUAL_HARVESTING_START_THE_CUT"], [&"MANUAL_HARVESTING_STOP_IN_THE_BAND"]],
		"caution": &"MANUAL_HARVESTING_CAUTION",
		"note": &"MANUAL_HARVESTING_NOTE"},
	{"id": TOWING, "section": "5", "chapter": &"MANUAL_CHAPTER_SALVAGE", "title": &"MANUAL_TOWING_TITLE", "salvage": true,
		"checks": [[&"MANUAL_TOWING_LINE_UP_WITH_LUG"], [&"MANUAL_TOWING_CLAMP"], [&"MANUAL_TOWING_TOW_TO_CARGO_BAY"], [&"MANUAL_TOWING_RELEASE"]],
		"caution": &"MANUAL_TOWING_CAUTION",
		"rating": [&"MANUAL_TOWING_CAPACITY", &"MANUAL_TOWING_1_BLOCK"]},
	{"id": REGULATOR, "section": "8", "chapter": &"MANUAL_CHAPTER_SERVICING", "title": &"MANUAL_REGULATOR_TITLE", "clears": Progress.SERVICE_KEY,
		"locked": true,
		"checks": [[&"MANUAL_REGULATOR_BERTH", &"MANUAL_REGULATOR_CLEAR"], [&"MANUAL_REGULATOR_BOOST", &"MANUAL_REGULATOR_TAP_3_TIMES"], [&"MANUAL_REGULATOR_BOOST", &"MANUAL_REGULATOR_HOLD_3_SECONDS"], [&"MANUAL_REGULATOR_PIN", &"MANUAL_REGULATOR_BROKEN"]],
		"caution": &"MANUAL_REGULATOR_CAUTION",
		"note": &"MANUAL_REGULATOR_NOTE"},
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
	for c in Loc.t(text):
		if c == "{" or c == "}":
			under = c == "{"
		else:
			out += BAR if dark and under and c != " " and c != "," else c
	return out


static func texts(p: Dictionary) -> PackedStringArray:
	var out := PackedStringArray([Loc.t(p["title"])])
	for key in ["chapter", "intro", "caution", "note"]:
		if p.has(key):
			out.append(Loc.t(p[key]))
	out.append_array(p.get("rating", []).map(Loc.t))
	for check: Array in p.get("stats", []) + p["checks"]:
		out.append_array(check.map(Loc.t))
	return out


static func _has_bars(p: Dictionary) -> bool:
	return Array(texts(p)).any(func(t: String) -> bool: return t.contains("{"))
