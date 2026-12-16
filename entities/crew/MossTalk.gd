class_name MossTalk

## What is said aboard MOSS's carrier (TraderPage): the scene as the pilot comes aboard, what
## they can ask him, and his answers. A line is [who, text]: "" for the scene, a callsign for
## speech. His greeting for a visit is CrewLines.MOSS_TRADER_GREETING; his word on a thing he
## sells, and his refusals, are TraderStock's and CrewLines'.

## The first time aboard: the airlock, the capsule, the man.
const ARRIVE_FIRST: Array = [
	["", "The airlock cycles. The inner door sticks, then gives."],
	["", "Warm air. Wet soil and something frying. The crew capsule is a jumble of mismatched panels, and there are plants everywhere: in tins, in a boot, drifting loose in nets."],
	["", "A man in a patched flight jacket is bent over a kettle bolted to the wall. He looks up, and grins like he's won a bet."],
]
## Aboard on a later visit.
const ARRIVE: Array = [
	["", "The airlock cycles. Soil, steam, the kettle ticking."],
]
## Back aboard on the same visit.
const ARRIVE_AGAIN: Array = [
	["", "The airlock cycles. MOSS hasn't moved from the kettle."],
	[MossCarrier.CALLSIGN, "Forget something?"],
]
## The stone by his hatch, after the scene above on every time aboard from when it can be noticed
## (rock_noticed) until it is asked about, so the question never comes from nowhere.
const ARRIVE_ROCK: Array = [
	["", "The inner hatch is wedged open with a slab of grey stone. One face is cut with marks you can't read."],
]
## How many times aboard, this one counted, before the stone is noticed.
const ROCK_FROM_MEETING := 2

## The replies' ids that do something rather than ask: his stock, the seeds, and leaving.
const STOCK := "stock"
const SEEDS := "seeds"
const LEAVE := "leave"

## What the pilot can say, in order (topics). "after": only once that topic has been asked,
## on this visit or an earlier one.
## "noticed": only once the stone by the hatch has been (rock_noticed).
## "with" and "without": only while that single-key kind of the ledger is set, or isn't.
const TOPICS: Array[Dictionary] = [
	{"id": STOCK, "text": "What've you got?"},
	{"id": "who", "text": "Who are you, exactly?"},
	{"id": "plants", "text": "What's with all the plants?"},
	{"id": "rock", "text": "What's the rock by the hatch?", "noticed": true, "without": Progress.SEEDS_TRADED},
	{"id": "hatch", "text": "What's holding the hatch now?", "with": Progress.SEEDS_TRADED},
	{"id": "mint", "text": "Why does it smell like mint in here?", "after": "plants"},
	{"id": SEEDS, "text": "I've got something you might want.", "with": Progress.SEEDS_HELD, "without": Progress.SEEDS_TRADED},
	{"id": LEAVE, "text": "I should get back."},
]

## His answers, by topic.
const ANSWERS := {
	"who": [
		[MossCarrier.CALLSIGN, "MOSS. I run the Kettle. Sell a bit, buy a bit, carry what fits."],
		["", "He taps the sprout-and-crossbones stitched onto his jacket."],
		[MossCarrier.CALLSIGN, "Your Foreman doesn't love me. Your Foreman's never turned down my beer, either."],
	],
	"plants": [
		["", "He looks around as if he hadn't noticed them."],
		[MossCarrier.CALLSIGN, "Out here you need something that's alive and isn't you. Got a whole greenhouse pod. Can't stop myself."],
	],
	"rock": [
		[MossCarrier.CALLSIGN, "Had that one longer than the tug. Not for sale. Not for credits, anyway."],
		["", "He doesn't look at it while he says it."],
	],
	"hatch": [
		["", "A crate of mouthwash, wedged in where the stone was. It sloshes when he leans on it."],
		[MossCarrier.CALLSIGN, "Holds better, if you ask me."],
	],
	"mint": [
		[MossCarrier.CALLSIGN, "Don't ask."],
		["", "Behind him, a pod hatch is held shut with a strap. It's labelled MINT."],
	],
}
## A topic asked twice.
const ASKED_AGAIN: Array = [[MossCarrier.CALLSIGN, "Told you already. Go on, ask me something new."]]

## The seeds, handed over: the scene, his word on the state of them by how many hard knocks they
## took (seeds_word), then what he gives for them. Nobody says why, here or anywhere.
const SEEDS_OPEN: Array = [
	["", "You set the drawer on his bench. He wipes his hands before he touches it."],
	["", "He reads the labels, all of them, moving his lips."],
]
const SEEDS_WHOLE := "Not one cell cracked. You flew that like it was asleep."
const SEEDS_SHAKEN := "Bit shaken up. So am I. They'll take."
const SEEDS_BATTERED := "What did you do, play a tune on it? ...No. No, they're fine. Seeds are tougher than us."
## The fewest knocks that get SEEDS_BATTERED; any fewer, short of none, is SEEDS_SHAKEN.
const BATTERED_FROM := 4
const SEEDS_TRADE: Array = [
	[MossCarrier.CALLSIGN, "Beans. Who sends beans to space and then loses them."],
	["", "He works the grey stone loose with his boot and out through the lock. The hatch swings shut for the first time in years."],
	[MossCarrier.CALLSIGN, "Not for credits, I said."],
]
## The same for a pilot who never noticed the stone (rock_noticed), and his last word to one who
## never asked about it.
const SEEDS_STONE_UNSEEN := "The hatch is wedged open with a slab of grey stone, one face cut with marks you can't read. He works it loose with his boot and out through the lock. The hatch swings shut for the first time in years."
const SEEDS_UNASKED := "Yours. I'd never have sold it for credits."

## Asking what he has: he brings the stock up.
const STOCK_OPEN: Array = [
	["", "He swings an old monitor round on its arm and slaps the side of it until it wakes."],
	[MossCarrier.CALLSIGN, "Have a look. Shout if something catches."],
]
## The stock closed with nothing bought.
const STOCK_NOTHING: Array = [
	["", "The monitor goes back on its arm."],
	[MossCarrier.CALLSIGN, "Just looking. That's allowed."],
]
## The stock closed with something bought: the scene, then his word on what was bought, then this.
const STOCK_BOUGHT := "He counts the credits twice, then loads what you bought onto the pad himself."
## The same with only the data disk bought: it has been in the ship by now.
const STOCK_BOUGHT_DISK := "He counts the credits twice. He doesn't ask what was on it."
const ANYTHING_ELSE := "Anything else?"

## Leaving: his farewell (BYE_LOADED when something was bought this time), then the airlock.
const BYE := "Mind the stays on your way out."
const BYE_LOADED := "Mind how you carry that lot."
const LEAVING := "You leave him to his kettle. The airlock cycles behind you."

## The stock program's heading.
const STOCK_HEADING := "KETTLE STOCK 1.4"
## The place, at the top of his page.
const PLACE := "LUCKY KETTLE"


## What the pilot can say now, in order (TOPICS): `asked` this time aboard, with the story at
## `progress`.
static func topics(progress: Progress, asked: Array[String]) -> Array[Dictionary]:
	return TOPICS.filter(func(t: Dictionary) -> bool:
		if t.has("after") and not was_asked(progress, asked, t["after"]):
			return false
		if t.has("noticed") and not rock_noticed(progress):
			return false
		if t.has("with") and not (progress and progress.flagged(t["with"])):
			return false
		return not (t.has("without") and progress and progress.flagged(t["without"])))


## Whether the pilot would look twice at the stone by the hatch: they have come by the ring, and
## this is at least their second time meeting MOSS.
static func rock_noticed(progress: Progress) -> bool:
	return progress != null and progress.count(Progress.IDENTIFIED_GATES) > 0 \
		and progress.count(Progress.MOSS_MET) >= ROCK_FROM_MEETING


## The stone, as the pilot comes aboard: nothing until it is noticed, or once it has been asked
## about or traded away.
static func arrive_rock(progress: Progress) -> Array:
	if not rock_noticed(progress) or was_asked(progress, [], "rock") or progress.flagged(Progress.SEEDS_TRADED):
		return []
	return ARRIVE_ROCK


## Whether topic `id` has been asked, this time aboard (`asked`) or before (Progress.MOSS_ASKED).
static func was_asked(progress: Progress, asked: Array[String], id: String) -> bool:
	return id in asked or (progress != null and progress.holds(Progress.MOSS_ASKED, id))


## The pilot's words for topic `id`.
static func said(id: String) -> String:
	return TOPICS.filter(func(t: Dictionary) -> bool: return t["id"] == id)[0]["text"]


## What he says of seeds that took `bumps` hard knocks.
static func seeds_word(bumps: int) -> String:
	if bumps <= 0:
		return SEEDS_WHOLE
	return SEEDS_BATTERED if bumps >= BATTERED_FROM else SEEDS_SHAKEN


## The whole of the trade, for seeds that took `bumps` hard knocks, by whether the stone was
## `noticed` before and `asked` about.
static func seeds_lines(bumps: int, noticed := true, asked := true) -> Array:
	var trade := SEEDS_TRADE.duplicate()
	if not noticed:
		trade[1] = ["", SEEDS_STONE_UNSEEN]
	if not asked:
		trade[2] = [MossCarrier.CALLSIGN, SEEDS_UNASKED]
	return SEEDS_OPEN + [[MossCarrier.CALLSIGN, seeds_word(bumps)]] + trade
