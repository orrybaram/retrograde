class_name TraderStock

## What MOSS sells off his carrier (MossCarrier), on the stock screen of his page (TraderPage,
## which SpacePortDialogue runs while the ship is docked at the carrier's berth), and how a
## thing is bought with credits (GameState.stores). There are four sorts:
##   - ship gear (Gear): the big CELL. Owned in Progress.OWNED_GEAR
##     (Gear.grant).
##   - station goods (StationGoods): the observatory globe and three plants. Owned in
##     Progress.STATION_GOODS with the day bought (StationGoods.record). A plant can be had
##     before the globe: it lives loose in the crew cabin until then, and only shows in the
##     globe once there is one (Garden).
##   - the manual's salvage pages with a pilot's marks on them (PAGES): they take the place of the
##     clean ones (Manual.is_marked). Owned as Progress.MANUAL_MARKED.
##   - supplies (SUPPLY): bought any number of times, never owned. A case of BEER (one a visit:
##     MOSS has the one case each run) that the crew answer on the channel, and MOUTHWASH, of
##     which MOSS has no end, and never says why. Each purchase is a key in Progress.SUPPLIES.
##
## Gear and goods are owned once. `text` is what a thing is, on the stock screen; it may hold
## `{key:<action>}`, filled with the key's name where it is shown (TraderPage.with_keys).
## MOSS has a line when a thing is bought (`says`, or for supplies the next of `says_each`:
## TraderStock.says), which he says back in the talk. His refusals are in CrewLines
## (MOSS_SHORT and the rest).
##
## Prices, against what a prologue day earns. A day is Cell.LENGTH / GameState.PROLOGUE_CELL_DRAIN
## = 400 s of cell. A new hand brings in 2-3 blocks a day at ~55 CR (GOOD cuts): ~150 CR a day;
## a sharp pilot 4-5 blocks at ~110 (PERFECT cuts) and the odd trophy: ~450-500 (GemData). The
## cell is a new hand's couple of days (the Foreman's job waits on it); the
## observatory is the long thing to save for, far past the prologue's days. The plants and
## supplies are small change beside it. Untuned.

## What sort of thing an item is (its "sort").
const GEAR := "gear"
const GOODS := "goods"
const SUPPLY := "supply"
const PAGES := "pages"

## The marked pages' id.
const MARKED_PAGES := "marked_pages"

## The supplies' ids.
const BEER := "beer"
const MOUTHWASH := "mouthwash"
## What separates a supply's id, its day and its count in a Progress.SUPPLIES key.
const SUPPLY_DAY := "@"
const SUPPLY_COUNT := "#"

## MOSS's stock, in the order the list shows it.
const ITEMS: Array[Dictionary] = [
	{"id": Gear.CELL, "label": "BIG CELL", "cost": 300, "sort": GEAR,
		"text": "Half again the Aux cell. Longer shifts, and further out.",
		"says": "Half again the juice in her. Your shifts'll run long now."},
	{"id": MARKED_PAGES, "label": "SECTION 9, USED", "cost": 200, "sort": PAGES,
		"text": "The manual pages you've got already. Somebody has written on these.",
		"says": "Out of a DEBA like yours. Last pilot had opinions."},
	{"id": StationGoods.OBSERVATORY, "label": "OBSERVATORY", "cost": 10000, "sort": GOODS,
		"text": "A glass globe for SRV-7's spine, forward of the med bay. Lift, gallery and a trellis.",
		"says": "Glass is the easy part. Keep it clean and the light does the rest."},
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


## The item `id` in the stock, or {} when MOSS doesn't carry it.
static func item(id: String) -> Dictionary:
	for i in ITEMS:
		if i["id"] == id:
			return i
	return {}


## Whether the pilot already owns `id`: gear by Gear.owns, goods by StationGoods.owns. Nobody
## owns a supply.
static func owns(gs: GameState, id: String) -> bool:
	match item(id).get("sort", ""):
		GEAR:
			return Gear.owns(gs.progress, id)
		GOODS:
			return StationGoods.owns(gs.progress, id)
		PAGES:
			return gs.progress.flagged(Progress.MANUAL_MARKED)
	return false


## Whether MOSS is trading: the prologue, before the storm, with the ship at his berth
## (`aboard`, which the caller knows: SpacePortDialogue while it is open at the carrier).
static func is_open(gs: GameState, aboard: bool) -> bool:
	return aboard and gs != null and gs.progress.in_prologue() \
		and not gs.progress.flagged(Progress.STORM_HIT)


## Why `id` can't be bought now, as MOSS puts it; "" when it can. `aboard`: the ship is docked
## at his carrier.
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


## Whether `id` is gone for this visit: the one case of beer, once bought today.
static func sold_out(gs: GameState, id: String) -> bool:
	return id == BEER and gs != null and bought_on(gs.progress, BEER, Calendar.day) > 0


## Buys `id` on calendar `day`: the credits spent and the item owned. Gear is granted
## (Gear.grant), a station good recorded with `day` (StationGoods.record), a supply counted
## and answered by the crew on the channel (crew_answer). Returns what refusal would: "" when it was
## bought. Saving is the caller's (SpacePortDialogue.purchased).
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


## What MOSS says as `id` is bought: its `says`, or for a supply the next of its `says_each`
## by how many have been bought (the last from then on). Ask after the buy.
static func says(gs: GameState, id: String) -> String:
	var it := item(id)
	if not it.has("says_each"):
		return it.get("says", "")
	var each: Array = it["says_each"]
	var n := bought(gs.progress, id)
	return each[clampi(n - 1, 0, each.size() - 1)]


## The crew's answer on the channel to supply `id` just bought: [callsign, text], or [] for
## none. Each case of beer gets the next of CrewLines.BEER_CREW (round again after the last);
## the first mouthwash gets CrewLines.MOUTHWASH_CREW and later ones nothing.
static func crew_answer(progress: Progress, id: String) -> Array:
	var n := bought(progress, id)
	match id:
		BEER:
			return CrewLines.BEER_CREW[(n - 1) % CrewLines.BEER_CREW.size()] if n > 0 else []
		MOUTHWASH:
			return CrewLines.MOUTHWASH_CREW if n == 1 else []
	return []


## How many of supply `id` have been bought, ever.
static func bought(progress: Progress, id: String) -> int:
	return bought_on(progress, id, -1)


## How many of supply `id` were bought on calendar `day` (-1: on any day).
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


## Marks one of supply `id` bought on calendar `day`, written through.
static func record_supply(progress: Progress, id: String, day: int) -> void:
	progress.mark(Progress.SUPPLIES, "%s%s%d%s%d" % [id, SUPPLY_DAY, day, SUPPLY_COUNT, bought(progress, id) + 1])
