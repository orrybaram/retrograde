extends RefCounted
class_name CrewLines

## What SR-7's crew say through the prologue, as data: each day's morning, their reactions to
## the pilot's deliveries, and roll call at rest. Each line is [callsign, text]; CrewChatter
## and RollCall put them on the crew channel (RobotRadio.crew). Lines are keyed by prologue
## Stage (Progress.Stage). Author a day's talk here.
##
## The voice: blue-collar, terse, warm, a little ribbing. The crew call the pilot "new hand";
## the pilot's own line at roll call goes under PILOT.
##
## Day 1's morning sends the pilot after Dalla; her escort lines (CrewDays: "On me, new
## hand.") take it from there once the pilot undocks, so the morning only gets them ready.
## Day 3's morning only hints at Sweep's odd return: a later ticket sends the pilot there.

## The pilot's callsign on the crew channel: what the crew call them.
const PILOT := "NEW HAND"

## The crew who check in at roll call, in the order they answer.
const CHECK_IN_ORDER: Array[String] = ["DALLA", "BEX", "OLLO"]

## When each prologue day starts (CrewChatter), once the pilot is up.
const MORNING := {
	Progress.Stage.DAY_1: [
		["FOREMAN", "Morning, crew. Shift's open."],
		["FOREMAN", "New hand, you're flying with Dalla today. Go where she goes, cut what she tells you."],
		["DALLA", "I'm in berth three. Undock when you're ready. I'll wait."],
		["BEX", "Be nice to them, Dalla."],
	],
	Progress.Stage.DAY_2: [
		["FOREMAN", "Morning. Tally's back to zero."],
		["FOREMAN", "Whoever leads it tonight gets something for their berth. My treat."],
		["OLLO", "Last time it was a sock."],
		["DALLA", "It was a good sock."],
		["BEX", "No hand-holding today, new hand. Show us what Dalla taught you."],
	],
	Progress.Stage.DAY_3: [
		["FOREMAN", "Morning. Shower's coming through late. We'll all be in long before it."],
		["FOREMAN", "Sweep picked up an odd return out past the ring overnight. Probably nothing."],
		["BEX", "Probably nothing. Famous last words."],
		["OLLO", "Cut close to home today, all of you."],
	],
}

## The first block the pilot delivers on each day.
const FIRST_DELIVERY := {
	Progress.Stage.DAY_1: ["FOREMAN", "Port's got your first block, new hand. Good. Now do it again."],
	Progress.Stage.DAY_2: ["BEX", "New hand's on the board. Watch your back, Dalla."],
	Progress.Stage.DAY_3: ["FOREMAN", "Block in. Keep them coming, but keep them close."],
}

## Any later delivery, taken in turn (CrewChatter rate-limits them).
const DELIVERY := {
	Progress.Stage.DAY_1: [
		["BEX", "Heard the intake clunk. That you, new hand?"],
		["DALLA", "Clean tow. Keep the nose steady and you'll live."],
		["OLLO", "Another one? Dalla, you're training a menace."],
	],
	Progress.Stage.DAY_2: [
		["DALLA", "Don't get cocky. Shift's long."],
		["OLLO", "Rate you're going, I'll be cutting your lunch."],
		["FOREMAN", "Steady, new hand. A dropped block counts for nothing."],
		["BEX", "Ollo, they're beating you. Just so you know."],
	],
	Progress.Stage.DAY_3: [
		["OLLO", "Sky's gone a funny colour out past the ring. Pretty, though."],
		["DALLA", "Nice one. Don't wander."],
		["BEX", "Another block. Somebody wants that sock."],
	],
}

## Roll call, opened by the Foreman as the crew come in.
const ROLL_CALL_OPEN := {
	Progress.Stage.DAY_1: ["FOREMAN", "That's the shift. Bring it in. Roll call."],
	Progress.Stage.DAY_2: ["FOREMAN", "Shift's done. Everyone home. Roll call."],
}

## Each check-in, per callsign: name, berth, home. Berths are numbered one (the Foreman)
## to five; the pilot's, four, is at the dock arm's head.
const CHECK_IN := {
	Progress.Stage.DAY_1: {
		"DALLA": "Dalla. Berth three. Home.",
		"BEX": "Bex. Berth five. Home, and starving.",
		"OLLO": "Ollo. Berth two. Home.",
		"NEW HAND": "New hand. Berth four. Home.",
	},
	Progress.Stage.DAY_2: {
		"DALLA": "Dalla. Berth three. Home.",
		"BEX": "Bex. Berth five. Home. Somebody owes me dinner.",
		"OLLO": "Ollo. Berth two. Home, and sore.",
		"NEW HAND": "New hand. Berth four. Home.",
	},
}

## The Foreman's own check-in, which leads into the tally.
const TALLY_INTRO := "Foreman, berth one. That's all of us. Tally:"
## How the Foreman names each one in the tally ("Dalla 48").
const TALLY_NAMES := {"FOREMAN": "Me", "DALLA": "Dalla", "BEX": "Bex", "OLLO": "Ollo", "NEW HAND": "New hand"}

## After the tally, by how the pilot did (RollCall.verdict).
const VERDICT := {
	"day1_none": [["FOREMAN", "Nothing in from you yet, new hand. First day. Tomorrow you tow."]],
	"day1_last": [
		["FOREMAN", "Bottom of the board, but you brought it home. That's a first day done."],
		["DALLA", "They kept up. Mostly."],
	],
	"day2_top": [
		["FOREMAN", "New hand tops the board. Dalla, you hearing this?"],
		["DALLA", "I heard. Enjoy it while it lasts."],
	],
	"day2_none": [
		["FOREMAN", "Nothing from you today, new hand. Dalla takes it again."],
		["DALLA", "Again."],
	],
	"day2_short": [
		["FOREMAN", "Close, new hand. Not close enough. Dalla takes it."],
	],
}

## The forecast that ends roll call, by days until the shower (Almanac.days_until_shower).
const FORECAST := {
	2: ["FOREMAN", "Sweep's got a meteor shower due in two days. Nothing to fret. Sleep."],
	1: ["FOREMAN", "Shower's due tomorrow, late shift. Keep close to home. Sleep."],
}
## Any other number of days ({days}).
const FORECAST_FAR := ["FOREMAN", "Sweep's got a meteor shower due in {days} days. Sleep."]

## The Foreman's day-2 berth gift (BerthGift), when the pilot tops the tally: his offer, and
## then the choice row in the chatter log under it.
const GIFT_OFFER := ["FOREMAN", "Fair's fair, new hand. Something for your berth. Pick."]
## What the crew say once the pilot takes an item, by BerthDecoration kind.
const GIFT_REACTION := {
	"lights": [["DALLA", "The lights? Gaudy. Good. We'll see you from the field."]],
	"pennant": [["FOREMAN", "The pennant. Tally's tally. Fly it, new hand."]],
	"fern": [["BEX", "The fern! Something green out here. Don't kill it."]],
}
