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

## The replies' ids that do something rather than ask: his stock, and leaving.
const STOCK := "stock"
const LEAVE := "leave"

## What the pilot can say, in order. "after": only once that topic has been asked.
const TOPICS: Array[Dictionary] = [
	{"id": STOCK, "text": "What've you got?"},
	{"id": "who", "text": "Who are you, exactly?"},
	{"id": "plants", "text": "What's with all the plants?"},
	{"id": "rock", "text": "What's the rock by the hatch?"},
	{"id": "mint", "text": "Why does it smell like mint in here?", "after": "plants"},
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
		["", "Wedged by the hatch, holding it open, is a slab of grey stone. One face is cut with marks you can't read."],
		[MossCarrier.CALLSIGN, "Had that one longer than the tug. Not for sale. Not for credits, anyway."],
		["", "He doesn't look at it while he says it."],
	],
	"mint": [
		[MossCarrier.CALLSIGN, "Don't ask."],
		["", "Behind him, a pod hatch is held shut with a strap. It's labelled MINT."],
	],
}
## A topic asked twice.
const ASKED_AGAIN: Array = [[MossCarrier.CALLSIGN, "Told you already. Go on, ask me something new."]]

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
const ANYTHING_ELSE := "Anything else?"

## Leaving: his farewell (BYE_LOADED when something was bought this time), then the airlock.
const BYE := "Mind the stays on your way out."
const BYE_LOADED := "Mind how you carry that lot."
const LEAVING := "You leave him to his kettle. The airlock cycles behind you."

## The stock program's heading.
const STOCK_HEADING := "KETTLE STOCK 1.4"
## The place, at the top of his page.
const PLACE := "LUCKY KETTLE"
