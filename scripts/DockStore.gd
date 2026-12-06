class_name DockStore

## SRV-7's store (SpacePortDialogue's STORE page): what it sells and how a thing is bought with
## credits (GameState.stores). The crew run it, so it is open only in the prologue, before the
## storm, and only once the pilot has brought in day 1's first block (`is_open`). It sells
## ship gear (Gear), owned once each and kept in the ledger (Progress.OWNED_GEAR); the crew
## member who fits a piece has a line for it (`who`, `says`). `text` may hold `{key:<action>}`,
## filled with the key's name where it is shown (StorePage).
##
## Prices, against what a prologue day earns. A day is Cell.LENGTH / GameState.PROLOGUE_CELL_DRAIN
## = 400 s of cell. Rook's ring holds ~14 scrap among its debris (OrbitalRingSpawner, 200 slots
## at 0.93 debris); time, not scrap, is the limit: a run out, a Sweep, three cuts and the tow home
## to the cargo bay is a couple of minutes, so a new hand brings in 2-3 blocks a day. A block is
## its cuts' gems (GemData, ScrapNode.cut_value): ~10 gems, ~72 CR on GOOD timing, ~230 on
## PERFECT, ~20 botched; a mixed hand averages 70-90. A day's haul is then about 180 CR (a found
## trophy on day 2, ~190 CR on its own, makes that day richer). The BOOST is about four days of it,
## the CELL nearly three.

const ITEMS: Array[Dictionary] = [
	{"id": Gear.BOOST, "label": "BOOST RIG", "cost": 750,
		"text": "Fits the Burn: hold {key:boost} with thrust for a hard shove. Tears loose what thrust can't.",
		"who": "OLLO", "says": "Bolted on. Don't go burning a hole in the bay."},
	{"id": Gear.CELL, "label": "BIG CELL", "cost": 500,
		"text": "A fifth more Aux cell. A little longer every shift.",
		"who": "BEX", "says": "Fresh cell, a fifth bigger. Plenty of whisper in that."},
]


## Whether there is anyone to sell anything: the prologue, until the storm, once day 1's first
## block is in (any day after DAY_1 too).
static func is_open(gs: GameState) -> bool:
	if gs == null or not gs.progress.in_prologue() or gs.progress.flagged(Progress.STORM_HIT):
		return false
	return gs.progress.stage() != Progress.Stage.DAY_1 or gs.progress.blocks_delivered(Progress.Stage.DAY_1) > 0


static func item(id: String) -> Dictionary:
	for i in ITEMS:
		if i["id"] == id:
			return i
	return {}


static func owns(gs: GameState, id: String) -> bool:
	return Gear.owns(gs.progress, id)


## Why `id` can't be bought now, for the player; "" when it can.
static func refusal(gs: GameState, id: String) -> String:
	var it := item(id)
	if it.is_empty() or not is_open(gs):
		return "The store is closed."
	if owns(gs, id):
		return "You already own that one."
	if gs.stores < int(it["cost"]):
		return "You need %d more CR." % (int(it["cost"]) - gs.stores)
	return ""


## Buys `id`: the credits spent, the gear marked owned (Gear.grant, which announces it), and
## the crew member who fits it says so on the crew channel (RobotRadio.crew; the store is
## only open while there is a crew). Returns what refusal would: "" when it was bought.
static func buy(gs: GameState, id: String) -> String:
	var why := refusal(gs, id)
	if why != "":
		return why
	var it := item(id)
	gs.stores -= int(it["cost"])
	Gear.grant(gs.progress, id)
	RobotRadio.crew(it["who"], it["says"])
	return ""
