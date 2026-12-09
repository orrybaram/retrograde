class_name TraderStock

## What MOSS sells off his carrier (MossCarrier), on the TRADER page (TraderPage, which
## SpacePortDialogue runs while the ship is docked at the carrier's berth), and how a thing is
## bought with credits (GameState.stores). Each item is owned once. There are three sorts:
##   - ship gear (Gear): the BOOST rig. Owned in Progress.OWNED_GEAR (Gear.grant).
##   - station goods (StationGoods): three plants for SRV-7's globe, the bar module and the
##     string lights. Owned in Progress.STATION_GOODS with the day bought (StationGoods.record).
##   - the gate stone (STONE): priced past anything a hauler earns, and never sold at any
##     count of credits. MOSS never says what it is.
##
## MOSS has a word on each item while the cursor is on it (`remark`) and a line when it is
## bought (`says`); the gear's line also goes out on the crew channel. His refusals are in
## CrewLines (MOSS_SHORT and the rest). `text` may hold `{key:<action>}`, filled with the key's
## name where it is shown (TraderPage.with_keys).
##
## Prices, against what a prologue day earns. A day is Cell.LENGTH / GameState.PROLOGUE_CELL_DRAIN
## = 400 s of cell. A new hand brings in 2-3 blocks a day at ~55 CR (GOOD cuts): ~150 CR a day;
## a sharp pilot 4-5 blocks at ~110 (PERFECT cuts) and the odd trophy: ~450-500 (GemData). The
## BOOST is one sharp day or two slow ones, so it can be had at the first visit (day 2). The
## whole stock (1720) is meant to take a sharp pilot to the second visit (day 5) and a new hand
## to the third or later; the bar is the one to save for.

## The gate stone's id.
const STONE := "gate_stone"

## What sort of thing an item is (its "sort").
const GEAR := "gear"
const GOODS := "goods"
const NOT_FOR_SALE := "stone"

## MOSS's stock, in the order the list shows it.
const ITEMS: Array[Dictionary] = [
	{"id": Gear.BOOST, "label": "BOOST RIG", "cost": 300, "sort": GEAR,
		"text": "Fits the Burn: hold {key:boost} with thrust for a hard shove. Tears loose what thrust can't.",
		"remark": "Hauler's trick. She'll shove like a mule when you need her to.",
		"says": "Bolted on. Don't go burning a hole in the bay."},
	{"id": StationGoods.FERN, "label": "FERN", "cost": 120, "sort": GOODS,
		"remark": "Ferns forgive you. Start with a fern.",
		"says": "Water it when you remember. It'll manage the rest."},
	{"id": StationGoods.VINE, "label": "CLIMBING VINE", "cost": 220, "sort": GOODS,
		"remark": "That vine? Give it a week and it'll find the light on its own.",
		"says": "Give it something to climb and stand back."},
	{"id": StationGoods.MARIGOLD, "label": "MARIGOLD", "cost": 300, "sort": GOODS,
		"remark": "Loud little things. They'll warm a cold deck right up.",
		"says": "Keep it where the light is. It pays you back in colour."},
	{"id": StationGoods.BAR, "label": "BAR MODULE", "cost": 600, "sort": GOODS,
		"remark": "A crew needs somewhere to sit that isn't work.",
		"says": "I'll send it across. Pour one for me."},
	{"id": StationGoods.LIGHTS, "label": "STRING LIGHTS", "cost": 180, "sort": GOODS,
		"remark": "Strung these down my own pods years back. Never took them down.",
		"says": "Hang them where the crew can see. Makes a long night shorter."},
	{"id": STONE, "label": "GATE STONE", "cost": 99999, "sort": NOT_FOR_SALE,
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
## owns the stone.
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
	if it["sort"] == GEAR:
		Gear.grant(gs.progress, id)
		RobotRadio.crew(MossCarrier.CALLSIGN, it["says"])
	else:
		StationGoods.record(gs.progress, id, day)
	return ""
