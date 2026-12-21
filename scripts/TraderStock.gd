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

# Cheapest first: the stock screen lists them in this order.
const ITEMS: Array[Dictionary] = [
	{"id": MOUTHWASH, "label": &"STOCK_MOUTHWASH", "cost": 5, "sort": SUPPLY,
		"text": &"STOCK_TEXT_MINT_ONE_BOTTLE",
		"says_each": [&"STOCK_SAYS_THERES_MORE", &"STOCK_SAYS_PLENTY_MORE", &"STOCK_SAYS_TAKE_ANOTHER_THERES_PODS_OF_IT", &"STOCK_SAYS_DONT_ASK",
			&"STOCK_SAYS_IVE_GOT_MORE_THAN_ILL_EVER", &"STOCK_SAYS_MINT"]},
	{"id": BEER, "label": &"STOCK_CASE_OF_BEER", "cost": 40, "sort": SUPPLY,
		"text": &"STOCK_TEXT_TWENTY_FOUR_CANS_WARM_FOR_THE",
		"says_each": [&"STOCK_SAYS_DONT_TELL_THEM_WHERE_YOU_GOT", &"STOCK_SAYS_LAST_ONE_TILL_NEXT_RUN", &"STOCK_SAYS_SHARE_IT_ROUND"]},
	{"id": MARKED_PAGES, "label": &"STOCK_DATA_DISK", "cost": 100, "sort": PAGES,
		"text": &"STOCK_TEXT_NO_LABEL_IT_FITS_A_DEBAS",
		"says": &"STOCK_SAYS_OUT_OF_A_DEBA_LIKE_YOURS"},
	{"id": StationGoods.FERN, "label": &"STOCK_FERN", "cost": 120, "sort": GOODS,
		"text": &"STOCK_TEXT_HARDY_GROWS_IN_OVER_THREE_DAYS",
		"says": &"STOCK_SAYS_WATER_IT_WHEN_YOU_REMEMBER_ITLL"},
	{"id": StationGoods.VINE, "label": &"STOCK_CLIMBING_VINE", "cost": 220, "sort": GOODS,
		"text": &"STOCK_TEXT_CLIMBS_WHATEVER_IT_CAN_REACH",
		"says": &"STOCK_SAYS_GIVE_IT_SOMETHING_TO_CLIMB_AND"},
	{"id": Gear.CELL, "label": &"STOCK_BIG_CELL", "cost": 300, "sort": GEAR,
		"text": &"STOCK_TEXT_FIFTY_PERCENT_MORE_BATTERY_MEANT_FOR",
		"says": &"STOCK_SAYS_WARRANTY_WAS_PROBABLY_ALREADY_VOIDED_YEARS"},
	{"id": StationGoods.MARIGOLD, "label": &"STOCK_MARIGOLD", "cost": 300, "sort": GOODS,
		"text": &"STOCK_TEXT_ORANGE_FLOWERS",
		"says": &"STOCK_SAYS_KEEP_IT_WHERE_THE_LIGHT_IS"},
]


static func item(id: String) -> Dictionary:
	for i in ITEMS:
		if i["id"] == id:
			return i
	return {}


static func label(id: String) -> String:
	return Loc.t(item(id)["label"])


static func shown(gs: GameState) -> Array[Dictionary]:
	var globe := gs != null and StationGoods.owns(gs.progress, StationGoods.OBSERVATORY)
	var out: Array[Dictionary] = []
	for it in ITEMS:
		if globe or not it["id"] in StationGoods.PLANTS:
			out.append(it)
	return out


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
		return Loc.t(CrewLines.MOSS_NO_SUCH)
	if not is_open(gs, aboard):
		return Loc.t(CrewLines.MOSS_CLOSED)
	if not it in shown(gs):
		return Loc.t(CrewLines.MOSS_NO_SUCH)
	if owns(gs, id):
		return Loc.t(CrewLines.MOSS_OWNED)
	if sold_out(gs, id):
		return Loc.t(CrewLines.MOSS_BEER_GONE)
	if gs.stores < int(it["cost"]):
		return Loc.t(CrewLines.MOSS_SHORT) % (int(it["cost"]) - gs.stores)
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
		return Loc.t(it.get("says", ""))
	var each: Array = it["says_each"]
	var n := bought(gs.progress, id)
	return Loc.t(each[clampi(n - 1, 0, each.size() - 1)])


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
