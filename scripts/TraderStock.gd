class_name TraderStock

## What MOSS sells off his carrier (MossCarrier), on the TRADER page (TraderPage, which
## SpacePortDialogue runs while the ship is docked at the carrier's berth), and how a thing is
## bought with credits (GameState.stores). There are four sorts:
##   - ship gear (Gear): the BOOST rig. Owned in Progress.OWNED_GEAR (Gear.grant).
##   - station goods (StationGoods): the observatory globe, three plants for it (not before the
##     globe is bought: StationGoods.needs) and the string lights. Owned in
##     Progress.STATION_GOODS with the day bought (StationGoods.record).
##   - supplies (SUPPLY): bought any number of times, never owned. A case of BEER (one a visit:
##     MOSS has the one case each run) that the crew answer on the channel, and MOUTHWASH, of
##     which MOSS has no end, and never says why. Each purchase is a key in Progress.SUPPLIES.
##   - the gate stone (STONE): priced past anything a hauler earns, and never sold at any
##     count of credits. MOSS never says what it is.
##
## Gear and goods are owned once. MOSS has a word on each item while the cursor is on it
## (`remark`) and a line when it is bought (`says`, or for supplies the next of `says_each`:
## TraderStock.says); the gear's line also goes out on the crew channel. His refusals are in
## CrewLines (MOSS_SHORT and the rest). `text` may hold `{key:<action>}`, filled with the key's
## name where it is shown (TraderPage.with_keys).
##
## Prices, against what a prologue day earns. A day is Cell.LENGTH / GameState.PROLOGUE_CELL_DRAIN
## = 400 s of cell. A new hand brings in 2-3 blocks a day at ~55 CR (GOOD cuts): ~150 CR a day;
## a sharp pilot 4-5 blocks at ~110 (PERFECT cuts) and the odd trophy: ~450-500 (GemData). The
## BOOST is one sharp day or two slow ones, so it can be had at the first visit (day 2). The
## owned-once stock (1620) is meant to take a sharp pilot to the second visit (day 5) and a new
## hand to the third or later; the globe is the one to save for, and the plants come after it.
## Supplies are pocket change.

## The gate stone's id. It is a chunk of a Gate, but MOSS never says so, and the stock list
## never names it (Names.GATE_SHOWN): it is only an unknown stone.
const STONE := "gate_stone"
const UNKNOWN_STONE := "UNKNOWN STONE"

## What sort of thing an item is (its "sort").
const GEAR := "gear"
const GOODS := "goods"
const NOT_FOR_SALE := "stone"
const SUPPLY := "supply"

## The supplies' ids.
const BEER := "beer"
const MOUTHWASH := "mouthwash"
## What separates a supply's id, its day and its count in a Progress.SUPPLIES key.
const SUPPLY_DAY := "@"
const SUPPLY_COUNT := "#"

## MOSS's stock, in the order the list shows it.
const ITEMS: Array[Dictionary] = [
	{"id": Gear.BOOST, "label": "BOOST RIG", "cost": 300, "sort": GEAR,
		"text": "Fits the Burn: hold {key:boost} with thrust for a hard shove. Tears loose what thrust can't.",
		"remark": "Hauler's trick. She'll shove like a mule when you need her to.",
		"says": "Bolted on. Don't go burning a hole in the bay."},
	{"id": StationGoods.OBSERVATORY, "label": "OBSERVATORY", "cost": 500, "sort": GOODS,
		"text": "A glass globe for SRV-7's spine, forward of the med bay. Lift, gallery and a trellis. Plants need it.",
		"remark": "Can't grow a thing in the dark. Put some glass up and I'll sell you something to put in it.",
		"says": "Glass is the easy part. Keep it clean and the light does the rest."},
	{"id": StationGoods.FERN, "label": "FERN", "cost": 120, "sort": GOODS,
		"remark": "Ferns forgive you. Start with a fern.",
		"says": "Water it when you remember. It'll manage the rest."},
	{"id": StationGoods.VINE, "label": "CLIMBING VINE", "cost": 220, "sort": GOODS,
		"remark": "That vine? Give it a week and it'll find the light on its own.",
		"says": "Give it something to climb and stand back."},
	{"id": StationGoods.MARIGOLD, "label": "MARIGOLD", "cost": 300, "sort": GOODS,
		"remark": "Loud little things. They'll warm a cold deck right up.",
		"says": "Keep it where the light is. It pays you back in colour."},
	{"id": StationGoods.LIGHTS, "label": "STRING LIGHTS", "cost": 180, "sort": GOODS,
		"remark": "Strung these down my own pods years back. Never took them down.",
		"says": "Hang them where the crew can see. Makes a long night shorter."},
	{"id": BEER, "label": "CASE OF BEER", "cost": 40, "sort": SUPPLY,
		"text": "Twenty-four cans, warm. For the crew.",
		"remark": "Last case on the tug. There's always a last case.",
		"says_each": ["Don't tell them where you got it.", "Last one till next run.", "Share it round."]},
	{"id": MOUTHWASH, "label": "MOUTHWASH", "cost": 5, "sort": SUPPLY,
		"text": "Mint. One bottle.",
		"remark": "Plenty of that. Take as much as you like.",
		"says_each": ["There's more.", "Plenty more.", "Take another. There's pods of it.", "Don't ask.",
			"I've got more than I'll ever need.", "Mint."]},
	{"id": STONE, "label": UNKNOWN_STONE, "cost": 99999, "sort": NOT_FOR_SALE,
		"text": "A slab of grey rock, broken off something curved. Jagged at both ends. One face is cut with marks nobody reads.",
		"remark": "Had that one longer than the tug. Some nights I'd swear it's warm.",
		"says": ""},
]


## The item `id` in the stock, or {} when MOSS doesn't carry it.
static func item(id: String) -> Dictionary:
	for i in ITEMS:
		if i["id"] == id:
			return i
	return {}


## Whether the pilot already owns `id`: gear by Gear.owns, goods by StationGoods.owns. Nobody
## owns the stone or a supply.
static func owns(gs: GameState, id: String) -> bool:
	match item(id).get("sort", ""):
		GEAR:
			return Gear.owns(gs.progress, id)
		GOODS:
			return StationGoods.owns(gs.progress, id)
	return false


## Whether MOSS is trading: the prologue, before the storm, with the ship at his berth
## (`aboard`, which the caller knows: SpacePortDialogue while it is open at the carrier).
static func is_open(gs: GameState, aboard: bool) -> bool:
	return aboard and gs != null and gs.progress.in_prologue() \
		and not gs.progress.flagged(Progress.STORM_HIT)


## Why `id` can't be bought now, as MOSS puts it; "" when it can. `aboard`: the ship is docked
## at his carrier. The stone is never for sale, whatever the credits.
static func refusal(gs: GameState, id: String, aboard: bool) -> String:
	var it := item(id)
	if it.is_empty():
		return CrewLines.MOSS_NO_SUCH
	if not is_open(gs, aboard):
		return CrewLines.MOSS_CLOSED
	if it["sort"] == NOT_FOR_SALE:
		return CrewLines.MOSS_NOT_FOR_SALE
	if owns(gs, id):
		return CrewLines.MOSS_OWNED
	var needs := StationGoods.needs(id) if it["sort"] == GOODS else ""
	if needs != "" and not StationGoods.owns(gs.progress, needs):
		return CrewLines.MOSS_NEEDS_GLASS
	if id == BEER and bought_on(gs.progress, BEER, Calendar.day) > 0:
		return CrewLines.MOSS_BEER_GONE
	if gs.stores < int(it["cost"]):
		return CrewLines.MOSS_SHORT % (int(it["cost"]) - gs.stores)
	return ""


## Buys `id` on calendar `day`: the credits spent and the item owned. Gear is granted
## (Gear.grant) and MOSS says its line on the crew channel (RobotRadio.crew); a station good is
## recorded with `day` (StationGoods.record). Returns what refusal would: "" when it was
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
			RobotRadio.crew(MossCarrier.CALLSIGN, it["says"])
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
