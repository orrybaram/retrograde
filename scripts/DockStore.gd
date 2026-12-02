class_name DockStore

## SR-7's store (SpacePortDialogue's STORE page): what it sells and how a thing is bought with
## credits (GameState.stores). The crew run it, so it is open only in the prologue, before the
## storm. Decorations are owned once each, all can be up together (BerthDecoration), and the
## ledger keeps them (Progress.BERTH_GIFT). Fuel and battery can be bought again and again.

const FUEL := "fuel"
const CELL := "cell"
const FUEL_POINTS := 25.0
const CELL_SECONDS := 60.0

const ITEMS: Array[Dictionary] = [
	{"id": BerthDecoration.LIGHTS, "label": "STRING LIGHTS", "cost": 45,
		"text": "Four colors. The crew can see you from the field.",
		"who": "DALLA", "says": "Gaudy. Good. We'll see you coming."},
	{"id": BerthDecoration.PENNANT, "label": "CREW PENNANT", "cost": 35,
		"text": "Red and mustard. Flies off your dock arm.",
		"who": "FOREMAN", "says": "Wear it out, rookie."},
	{"id": BerthDecoration.FERN, "label": "FERN DOME", "cost": 70,
		"text": "A live plant under glass.",
		"who": "BEX", "says": "Something green out here. Don't kill it."},
	{"id": BerthDecoration.SIGN, "label": "NEON SIGN", "cost": 90,
		"text": "Says OPEN. Nothing is open.",
		"who": "OLLO", "says": "Finally. Some culture."},
	{"id": FUEL, "label": "FUEL CAN", "cost": 30,
		"text": "25 fuel for your boost.",
		"who": "DALLA", "says": "Burn it when you need it. Not before."},
	{"id": CELL, "label": "SPARE BATTERY", "cost": 50,
		"text": "One extra minute of battery today.",
		"who": "FOREMAN", "says": "Still not towing you."},
]


## Whether there is anyone to sell anything: the prologue, until the storm.
static func is_open(gs: GameState) -> bool:
	return gs != null and gs.progress.in_prologue() and not gs.progress.flagged(Progress.STORM_HIT)


static func item(id: String) -> Dictionary:
	for i in ITEMS:
		if i["id"] == id:
			return i
	return {}


static func owns(gs: GameState, id: String) -> bool:
	return gs.progress.holds(Progress.BERTH_GIFT, id)


## Why `id` can't be bought now, for the player; "" when it can.
static func refusal(gs: GameState, drive: Drive, id: String) -> String:
	var it := item(id)
	if it.is_empty() or not is_open(gs):
		return "The store is closed."
	if owns(gs, id):
		return "You already own that one."
	if id == FUEL:
		if drive == null or drive.max_fuel - drive.fuel < FUEL_POINTS:
			return "No room in the tank for a whole can."
		if drive.fuel < drive.free_floor(gs):
			return "Wait. SR-7 is still filling you up for free."
	# It must leave the battery short of full, or REST would lock
	if id == CELL and gs.cell.left >= Cell.LENGTH - CELL_SECONDS:
		return "Your battery is too full to need it."
	if gs.stores < int(it["cost"]):
		return "You need %d more CR." % (int(it["cost"]) - gs.stores)
	return ""


## Buys `id`. Returns what refusal would: "" when it was bought.
static func buy(gs: GameState, drive: Drive, id: String) -> String:
	var why := refusal(gs, drive, id)
	if why != "":
		return why
	gs.stores -= int(item(id)["cost"])
	match id:
		FUEL:
			drive.refuel(FUEL_POINTS)
		CELL:
			gs.cell.set_left(gs.cell.left + CELL_SECONDS)
		_:
			gs.progress.mark(Progress.BERTH_GIFT, id)
	return ""
