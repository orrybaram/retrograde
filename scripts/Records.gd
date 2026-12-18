class_name Records

const PEOPLE := &"RECORD_SECTION_PEOPLE"
const ORGS := &"RECORD_SECTION_ORGS"
const SHIPS := &"RECORD_SECTION_SHIPS"
const BODIES := &"RECORD_SECTION_BODIES"
const SECTIONS: Array[StringName] = [PEOPLE, ORGS, SHIPS, BODIES]

const EMPLOYER := "seladyne"
const HOME_SHIP := "srv7"
const OWN_SHIP := "scrapper"
const CARRIER := "tallow"
const HAULER := "callow"
const HAULER_STORES := "callow_stores"
const LINER := "mallow"

const ALL: Array[Dictionary] = [
	{"section": PEOPLE, "key": "FOREMAN", "title": &"RECORD_FOREMAN_TITLE", "sub": &"RECORD_FOREMAN_SUB",
		"text": &"RECORD_FOREMAN_TEXT",
		"storm": &"RECORD_FOREMAN_STORM"},
	{"section": PEOPLE, "key": "DALLA", "title": "DALLA", "sub": &"RECORD_DALLA_SUB",
		"text": &"RECORD_DALLA_TEXT",
		"storm": &"RECORD_DALLA_STORM"},
	{"section": PEOPLE, "key": "BEX", "title": "BEX", "sub": &"RECORD_BEX_SUB",
		"text": &"RECORD_BEX_TEXT",
		"storm": &"RECORD_BEX_STORM"},
	{"section": PEOPLE, "key": "OLLO", "title": "OLLO", "sub": &"RECORD_OLLO_SUB",
		"text": &"RECORD_OLLO_TEXT",
		"storm": &"RECORD_OLLO_STORM"},
	{"section": PEOPLE, "key": "MOSS", "title": "MOSS", "sub": &"RECORD_MOSS_SUB",
		"text": &"RECORD_MOSS_TEXT"},
	{"section": PEOPLE, "key": Names.GUIDE, "title": Names.GUIDE_SHOWN, "sub": &"RECORD_GUIDE_SUB",
		"text": &"RECORD_GUIDE_TEXT"},

	{"section": ORGS, "key": EMPLOYER, "title": Names.COMPANY_FULL, "sub": &"RECORD_EMPLOYER_SUB",
		"text": &"RECORD_EMPLOYER_TEXT",
		"storm": &"RECORD_EMPLOYER_STORM"},

	{"section": SHIPS, "key": HOME_SHIP, "title": Names.STATION_FULL, "sub": &"RECORD_HOME_SHIP_SUB",
		"text": &"RECORD_HOME_SHIP_TEXT",
		"storm": &"RECORD_HOME_SHIP_STORM"},
	{"section": SHIPS, "key": OWN_SHIP, "title": "DEBA MK 5", "sub": &"RECORD_OWN_SHIP_SUB",
		"text": &"RECORD_OWN_SHIP_TEXT"},
	{"section": SHIPS, "key": CARRIER, "title": "MV TALLOW", "sub": &"RECORD_CARRIER_SUB",
		"text": &"RECORD_CARRIER_TEXT"},
	{"section": SHIPS, "key": HAULER, "title": "CALLOW", "sub": &"RECORD_HAULER_SUB",
		"text": &"RECORD_HAULER_TEXT"},
	{"section": SHIPS, "key": HAULER_STORES, "title": Names.HAULER_STORES, "sub": &"RECORD_HAULER_STORES_SUB",
		"text": &"RECORD_HAULER_STORES_TEXT"},

	{"section": SHIPS, "key": LINER, "title": "MALLOW", "sub": &"RECORD_LINER_SUB",
		"text": &"RECORD_LINER_TEXT"},

	{"section": BODIES, "key": "Sun", "title": &"RECORD_SUN_TITLE", "sub": &"RECORD_SUN_SUB",
		"text": &"RECORD_SUN_TEXT"},
	{"section": BODIES, "key": "Sun/TERRA-0", "title": "TERRA-0", "sub": &"RECORD_TERRA_0_SUB",
		"text": &"RECORD_TERRA_0_TEXT"},
	{"section": BODIES, "key": "Sun/Roke", "title": "ROKE", "sub": &"RECORD_ROKE_SUB",
		"text": &"RECORD_ROKE_TEXT"},
	{"section": BODIES, "key": "Roke/Cairn", "title": "CAIRN", "sub": &"RECORD_CAIRN_SUB", "moon_of": "Sun/Roke",
		"text": &"RECORD_CAIRN_TEXT"},
	{"section": BODIES, "key": "Sun/Sonder", "title": "SONDER", "sub": &"RECORD_SONDER_SUB",
		"text": &"RECORD_SONDER_TEXT"},
	{"section": BODIES, "key": "Sonder/Char", "title": "CHAR", "sub": &"RECORD_CHAR_SUB", "moon_of": "Sun/Sonder",
		"text": &"RECORD_CHAR_TEXT"},
	{"section": BODIES, "key": "Sun/Crom", "title": "CROM", "sub": &"RECORD_CROM_SUB",
		"text": &"RECORD_CROM_TEXT"},
	{"section": BODIES, "key": "Crom/Dross", "title": "DROSS", "sub": &"RECORD_DROSS_SUB", "moon_of": "Sun/Crom",
		"text": &"RECORD_DROSS_TEXT"},
	{"section": BODIES, "key": "Crom/Barrow", "title": "BARROW", "sub": &"RECORD_BARROW_SUB", "moon_of": "Sun/Crom",
		"text": &"RECORD_BARROW_TEXT"},
	{"section": BODIES, "key": "Sun/Veld", "title": "VELD", "sub": &"RECORD_VELD_SUB",
		"text": &"RECORD_VELD_TEXT"},
	{"section": BODIES, "key": "Veld/Rook", "title": "ROOK", "sub": &"RECORD_ROOK_SUB", "moon_of": "Sun/Veld",
		"text": &"RECORD_ROOK_TEXT"},
]


static func earned(gs: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if gs == null:
		return out
	for record in ALL:
		if is_earned(record, gs):
			out.append(record)
	return out


static func is_earned(record: Dictionary, gs: GameState) -> bool:
	var p := gs.progress
	match record["key"]:
		EMPLOYER, HOME_SHIP, OWN_SHIP:
			return true
		CARRIER:
			return p.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)
		HAULER:
			return p.count(Progress.IDENTIFIED_WRECKS) > 0 \
				and p.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)
		HAULER_STORES:
			return p.flagged(Progress.SEEDS_FOUND)
		LINER:
			return p.count(Progress.GLOBE_PARTS_UP) >= GlobeParts.ALL.size()
		Names.GUIDE:
			return p.holds(Progress.MET_AUTOMATONS, Names.GUIDE)
		MossCarrier.CALLSIGN:
			return p.holds(Progress.MET_CREW, MossCarrier.CALLSIGN) or gs.ship_log.has_comm_from(MossCarrier.CALLSIGN)
	if record["section"] == BODIES:
		return p.holds(Progress.VISITED_BODIES, record["key"])
	return p.holds(Progress.MET_CREW, record["key"]) or p.flagged(Progress.STORM_HIT) \
		or gs.ship_log.has_comm_from(record["key"])


static func paragraphs(record: Dictionary, gs: GameState) -> Array[String]:
	var out: Array[String] = [Loc.t(record["text"])]
	if has_storm_line(record, gs):
		out.append(Loc.t(record["storm"]))
	if gs and record["key"] == Names.GUIDE:
		for note in Automatons.GUIDE.notes_at(gs.titan_influence()).slice(1):
			out.append(note.replace("\n", " "))
	return out


static func has_storm_line(record: Dictionary, gs: GameState) -> bool:
	return gs != null and record.has("storm") and gs.progress.flagged(Progress.STORM_HIT) \
		and not gs.progress.in_prologue()
