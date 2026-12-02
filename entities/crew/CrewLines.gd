extends RefCounted
class_name CrewLines

## What SR-7's crew say through the prologue, as data: each day's morning, their reactions to
## the pilot's deliveries, and roll call at rest. Each line is [callsign, text]; CrewChatter
## and RollCall put them on the crew channel (RobotRadio.crew). Lines are keyed by prologue
## Stage (Progress.Stage). Author a day's talk here.
##
## The voice: blue-collar, terse, warm, a little ribbing - long-haul cab talk. Nobody calls
## the pilot by a name; each regular has their own handles for the new one. The Foreman:
## rookie, kid. Dalla: greenhorn, sprout. Bex: fresh paint, greenhorn. Ollo: tenderfoot.
## (Never "noob" and the like.) "New hand" is the pilot's label (PILOT): the callsign, the
## tally, and their own line at roll call.
##
## Day 1's morning sends the pilot after Dalla; her escort lines (CrewDays: "On me,
## greenhorn.") take it from there once the pilot undocks, so the morning only gets them ready.
## Day 3's morning sends the pilot to Sweep's odd return (the big derelict past Rook,
## OddReturn): the shower builds over the channel on the way out (SHOWER_BUILDUP), turns
## deadly while the pilot is inside (STORM), and the channel dies when the robot wakes.

## The pilot's callsign on the crew channel: what the crew call them.
const PILOT := "NEW HAND"

## The crew who check in at roll call, in the order they answer.
const CHECK_IN_ORDER: Array[String] = ["DALLA", "BEX", "OLLO"]

## What Dalla says at each step of her lessons (CrewLesson.Step), and when the pilot loses
## their block (LOST) or is through (CUT_DONE, TROPHY_DONE).
const LESSON := {
	"BREAK": "Two good pieces here. Watch me first. Hit it, hit it again, till it folds.",
	"BREAK_WAIT": "Your turn. Get close, hold {key:action}, let go in the band. Three hits, it folds.",
	"CLAMP": "There's your block. Now watch. Nose to the lug, and clamp.",
	"CLAMP_WAIT": "Now you. Nose to the lug, hold {key:action} till she bites.",
	"TOW": "That's a tow. Follow me home, sprout. Easy on the turns.",
	"DROP": "Cargo bay. Over the hatch, then let it go.",
	"DROP_WAIT": "Mine's in. Now yours. Get it over the hatch, hold {key:action} to let go.",
	"PING_WAIT": "There's a trophy round here, hiding dark. Come in close and tap {key:action} to ping.",
	"TROPHY_WAIT": "See it pulse? That's a trophy. Five hits, big block. All yours, greenhorn.",
	"LOST": "Lost your block? Happens. I marked you another. Break it, clamp it.",
	"CUT_DONE": "And that's the whole job, greenhorn. Break it, clamp it, bring it home.",
	"TROPHY_DONE": "That's how you spot them. Now bring it home like I showed you.",
}

## When each prologue day starts (CrewChatter), once the pilot is up.
const MORNING := {
	Progress.Stage.DAY_1: [
		["FOREMAN", "Morning, crew. Shift's open."],
		["FOREMAN", "Rookie, you're flying with Dalla today. Go where she goes, cut what she tells you."],
		["DALLA", "I'm in berth three. Undock when you're ready. I'll wait."],
		["BEX", "Be nice to them, Dalla."],
	],
	Progress.Stage.DAY_2: [
		["FOREMAN", "Morning. Tally's back to zero."],
		["FOREMAN", "Whoever leads it tonight gets something for their berth. My treat."],
		["OLLO", "Last time it was a sock."],
		["DALLA", "It was a good sock."],
		["FOREMAN", "Rookie, out with Dalla again. She'll show you how to find a trophy."],
		["BEX", "Bring one in and you might even beat her, fresh paint."],
	],
	Progress.Stage.DAY_3: [
		["FOREMAN", "Morning. Shower's coming through late. We'll all be in long before it."],
		["FOREMAN", "Kid, Sweep's got an odd return past Rook. Go have a look, back before the shower."],
		["DALLA", "Top of the board gets the curiosity run. Course they do."],
		["BEX", "Probably nothing. Famous last words."],
		["OLLO", "Cut close to home today, the rest of you."],
	],
}

## A new day with the story still on the same stage (the pilot rested, died or was towed
## before its job was done): what is still to do.
const MORNING_AGAIN := {
	Progress.Stage.DAY_1: [["FOREMAN", "Fresh start, rookie. Still owe the bay your first block. Dalla'll take you out."]],
	Progress.Stage.DAY_2: [["FOREMAN", "Still no trophy from you, rookie. Stick with Dalla till you land one."]],
	Progress.Stage.DAY_3: [["FOREMAN", "That odd return's still sitting out past Rook, kid. Go have a look."]],
}

## Day 3, the flight out to the odd return: the shower comes early, and the crew go from
## enjoying it to uneasy. Each is [how far out (0 at SR-7, 1 at the derelict), callsign,
## text], said once the pilot is that far along (OddReturn).
const SHOWER_BUILDUP := [
	[0.2, "OLLO", "Hey. Shower's started already. Look at it go, out past the ring."],
	[0.45, "BEX", "Pretty. Bit early, though. Foreman, wasn't that meant to be tonight?"],
	[0.7, "FOREMAN", "It's early. Everyone keep it close. Rookie, quick look and straight home."],
]

## Day 3, inside the derelict: the shower turns deadly over a channel that weakens the
## deeper the pilot goes (RobotRadio.crew_signal). Each is [how deep (Interior.depth: 0 at
## the breach, 1 at the console), callsign, text], said in turn once the pilot is that
## deep, one at a time (OddReturn). The robot's wake cuts whatever is left.
const STORM := [
	[0.0, "OLLO", "Ha! Did you see that one? Lit up the whole ring."],
	[0.1, "BEX", "They're not burning up. Why aren't they burning up?"],
	[0.22, "FOREMAN", "Everyone in. Now. Dock and seal, don't finish the cut."],
	[0.36, "OLLO", "Something hit the ring. Something big just hit the ring."],
	[0.5, "FOREMAN", "Port's holed! Bex, get in, get in!"],
	[0.64, "DALLA", "Kid? Kid, where are you. Answer me."],
	[0.78, "DALLA", "Stay out there. You hear me? Whatever you do, stay out there."],
	[0.88, "FOREMAN", "All hands, brace, brace, brace."],
]

## The first block the pilot delivers on each day.
const FIRST_DELIVERY := {
	Progress.Stage.DAY_1: ["FOREMAN", "Bay's got your first block, rookie. Good. Now do it again."],
	Progress.Stage.DAY_2: ["BEX", "Fresh paint's on the board. Watch your back, Dalla."],
	Progress.Stage.DAY_3: ["FOREMAN", "Block in. Keep them coming, but keep them close."],
}

## Any later delivery, taken in turn (CrewChatter rate-limits them).
const DELIVERY := {
	Progress.Stage.DAY_1: [
		["BEX", "Heard the bay clunk. That you, fresh paint?"],
		["DALLA", "Clean tow. Keep the nose steady and you'll live."],
		["OLLO", "Another one? Dalla, you're training a menace."],
	],
	Progress.Stage.DAY_2: [
		["DALLA", "Don't get cocky. Shift's long."],
		["OLLO", "Rate you're going, tenderfoot, I'll be cutting your lunch."],
		["FOREMAN", "Steady, greenhorn. A dropped block counts for nothing."],
		["BEX", "Ollo, they're beating you. Just so you know."],
	],
	Progress.Stage.DAY_3: [
		["OLLO", "Sky's gone a funny colour out past the ring. Pretty, though."],
		["DALLA", "Nice one. Don't wander."],
		["BEX", "Another block. Somebody wants that sock."],
	],
}

## Idle talk while everyone is out on shift (CrewChatter): one exchange now and then while
## the channel is quiet, taken in a shuffled turn without repeats until the day's pool runs
## out. Each exchange is one or more [callsign, text] lines said in a row. Day 3's run only
## until the shower starts building (OddReturn).
const IDLE := {
	Progress.Stage.DAY_1: [
		[["OLLO", "Anyone else's coffee taste like coolant today?"],
			["BEX", "Ollo, that's because you keep the flask by the coolant."]],
		[["FOREMAN", "Mind your angles on the big slabs. They roll."]],
		[["DALLA", "Watch your drift on the tow, sprout. Block wants to keep going when you stop."]],
		[["BEX", "Ring's thick this week. Somebody's been dumping again."]],
		[["OLLO", "Found a boot. Just the one. Don't want to think about it."]],
		[["FOREMAN", "Dead plate pays, but not much. Lit scrap's where the shift is."]],
		[["DALLA", "Bex, you're drifting into my patch."],
			["BEX", "Your patch? Since when do you own a patch?"]],
		[["OLLO", "Rook looks bigger today. Or I'm closer. One of those."]],
	],
	Progress.Stage.DAY_2: [
		[["BEX", "Tally check. Who's winning? Don't answer that, Dalla."],
			["DALLA", "I'm not saying anything. I'm cutting."]],
		[["OLLO", "If I win the sock I'm wearing it on my head."]],
		[["FOREMAN", "Less talk, more tow. Board's wide open."]],
		[["BEX", "Greenhorn, you sweep like you're angry at it. I like it."]],
		[["OLLO", "Cutter's running hot again. Foreman, I'm putting in a ticket."],
			["FOREMAN", "Ollo, you've put in that ticket every day since I've known you."]],
		[["DALLA", "Clean cuts, sprout. Don't rush the last hit."]],
		[["BEX", "Anyone seen my good wrench? The one with the tape."],
			["OLLO", "Dalla's got it. Dalla's always got it."]],
	],
	Progress.Stage.DAY_3: [
		[["OLLO", "Quiet out here today. Nice."]],
		[["BEX", "Sky's doing something funny over Veld. Anyone else seeing that?"],
			["FOREMAN", "Keep your eyes on the cut, Bex."]],
		[["DALLA", "Don't love the light today. Can't say why."]],
	],
}

## What each crew member says back when the pilot's Sweep washes over their ship (CrewShip),
## taken in turn.
const PINGED := {
	"FOREMAN": [
		"That's my hull you just pinged, rookie. I know I'm here.",
		"Ping the ring, not the Foreman.",
		"Got your ping. Still here. Still the boss.",
	],
	"DALLA": [
		"I see you, greenhorn. Point that at the scrap.",
		"Ping me again and I start charging rent.",
		"Yes, I'm still here. Cut something.",
	],
	"BEX": [
		"Ooh. Hello to you too.",
		"Bex here. Did you lose me or just miss me?",
		"Ping received. Wave received. Get back to work.",
	],
	"OLLO": [
		"Whoa. Felt that one in my teeth.",
		"Ollo, present. You doing roll call now?",
		"Easy, tenderfoot. I might ping back.",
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
	"day1_none": [["FOREMAN", "Nothing in from you yet, rookie. First day. Tomorrow you tow."]],
	"day1_last": [
		["FOREMAN", "Bottom of the board, but you brought it home. That's a first day done."],
		["DALLA", "They kept up. Mostly."],
	],
	"day2_top": [
		["FOREMAN", "The rookie tops the board. Dalla, you hearing this?"],
		["DALLA", "I heard. Enjoy it while it lasts."],
	],
	"day2_none": [
		["FOREMAN", "Nothing from you today, kid. Dalla takes it again."],
		["DALLA", "Again."],
	],
	"day2_short": [
		["FOREMAN", "Blocks, but no trophy. Dalla takes it. Get one tomorrow, rookie."],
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
const GIFT_OFFER := ["FOREMAN", "Fair's fair, kid. Something for your berth. Pick."]
## What the crew say once the pilot takes an item, by BerthDecoration kind.
const GIFT_REACTION := {
	"lights": [["DALLA", "The lights? Gaudy. Good. We'll see you from the field."]],
	"pennant": [["FOREMAN", "The pennant. Tally's tally. Fly it, rookie."]],
	"fern": [["BEX", "The fern! Something green out here. Don't kill it."]],
}
