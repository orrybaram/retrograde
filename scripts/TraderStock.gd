class_name TraderStock

const GEAR := "gear"
const GOODS := "goods"
const SUPPLY := "supply"
const PAGES := "pages"

const MARKED_PAGES := "marked_pages"

const BEER := "beer"
const MOUTHWASH := "mouthwash"
const SUPPLY_DAY := "@"
const SUPPLY_COUNT := "#"

const ITEMS: Array[Dictionary] = [
	{"id": Gear.CELL, "label": "BIG CELL", "cost": 300, "sort": GEAR,
		"text": "Fifty percent more battery. Meant for a tug, but it'll fit a DEBA if you rip out the stock harness.",
		"says": "Warranty was probably already voided years ago. Enjoy the extra juice."},
	{"id": MARKED_PAGES, "label": "DATA DISK", "cost": 100, "sort": PAGES,
		"text": "No label. It fits a DEBA's drive. Whoever had it last kept notes.",
		"says": "Out of a DEBA like yours. Last pilot had opinions."},
	{"id": StationGoods.FERN, "label": "FERN", "cost": 120, "sort": GOODS,
		"text": "Hardy. Grows in over three days.",
		"says": "Water it when you remember. It'll manage the rest."},
	{"id": StationGoods.VINE, "label": "CLIMBING VINE", "cost": 220, "sort": GOODS,
		"text": "Climbs whatever it can reach.",
		"says": "Give it something to climb and stand back."},
	{"id": StationGoods.MARIGOLD, "label": "MARIGOLD", "cost": 300, "sort": GOODS,
		"text": "Orange flowers.",
		"says": "Keep it where the light is. It pays you back in colour."},
	{"id": BEER, "label": "CASE OF BEER", "cost": 40, "sort": SUPPLY,
		"text": "Twenty-four cans, warm. For the crew. One case a visit.",
		"says_each": ["Don't tell them where you got it.", "Last one till next run.", "Share it round."]},
	{"id": MOUTHWASH, "label": "MOUTHWASH", "cost": 5, "sort": SUPPLY,
		"text": "Mint. One bottle.",
		"says_each": ["There's more.", "Plenty more.", "Take another. There's pods of it.", "Don't ask.",
			"I've got more than I'll ever need.", "Mint."]},
]


static func item(id: String) -> Dictionary:
	for i in ITEMS:
		if i["id"] == id:
			return i
	return {}


static func owns(gs: GameState, id: String) -> bool:
	match item(id).get("sort", ""):
		GEAR:
			return Gear.owns(gs.progress, id)
		GOODS:
			return StationGoods.owns(gs.progress, id)
		PAGES:
			return gs.progress.flagged(Progress.MANUAL_MARKED)
	return false


static func is_open(gs: GameState, aboard: bool) -> bool:
	return aboard and gs != null and gs.progress.in_prologue() \
		and not gs.progress.flagged(Progress.STORM_HIT)


static func refusal(gs: GameState, id: String, aboard: bool) -> String:
	var it := item(id)
	if it.is_empty():
		return CrewLines.MOSS_NO_SUCH
	if not is_open(gs, aboard):
		return CrewLines.MOSS_CLOSED
	if owns(gs, id):
		return CrewLines.MOSS_OWNED
	if sold_out(gs, id):
		return CrewLines.MOSS_BEER_GONE
	if gs.stores < int(it["cost"]):
		return CrewLines.MOSS_SHORT % (int(it["cost"]) - gs.stores)
	return ""


static func sold_out(gs: GameState, id: String) -> bool:
	return id == BEER and gs != null and bought_on(gs.progress, BEER, Calendar.day) > 0


static func buy(gs: GameState, id: String, aboard: bool, day: int) -> String:
	var why := refusal(gs, id, aboard)
	if why != "":
		return why
	var it := item(id)
	gs.stores -= int(it["cost"])
	match it["sort"]:
		GEAR:
			Gear.grant(gs.progress, id)
		PAGES:
			gs.progress.flag(Progress.MANUAL_MARKED)
		SUPPLY:
			record_supply(gs.progress, id, day)
			var answer := crew_answer(gs.progress, id)
			if not answer.is_empty():
				RobotRadio.crew(answer[0], answer[1])
		_:
			StationGoods.record(gs.progress, id, day)
	return ""


static func says(gs: GameState, id: String) -> String:
	var it := item(id)
	if not it.has("says_each"):
		return it.get("says", "")
	var each: Array = it["says_each"]
	var n := bought(gs.progress, id)
	return each[clampi(n - 1, 0, each.size() - 1)]


static func crew_answer(progress: Progress, id: String) -> Array:
	var n := bought(progress, id)
	match id:
		BEER:
			return CrewLines.BEER_CREW[n - 1] if n > 0 and n <= CrewLines.BEER_CREW.size() else []
		MOUTHWASH:
			return CrewLines.MOUTHWASH_CREW if n == 1 else []
	return []


static func bought(progress: Progress, id: String) -> int:
	return bought_on(progress, id, -1)


static func bought_on(progress: Progress, id: String, day: int) -> int:
	if progress == null:
		return 0
	var n := 0
	for key in progress.list(Progress.SUPPLIES):
		var at := key.find(SUPPLY_DAY)
		var hash := key.find(SUPPLY_COUNT)
		if at < 0 or hash < 0 or key.substr(0, at) != id:
			continue
		if day < 0 or key.substr(at + 1, hash - at - 1).to_int() == day:
			n += 1
	return n


static func record_supply(progress: Progress, id: String, day: int) -> void:
	progress.mark(Progress.SUPPLIES, "%s%s%d%s%d" % [id, SUPPLY_DAY, day, SUPPLY_COUNT, bought(progress, id) + 1])
