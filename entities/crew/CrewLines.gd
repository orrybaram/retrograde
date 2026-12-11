extends RefCounted
class_name CrewLines

## What SRV-7's crew say through the prologue, as data: each day's morning, their reactions to
## the pilot's deliveries, and roll call at rest. Each line is [callsign, text]; CrewChatter
## and RollCall put them on the crew channel (RobotRadio.crew). Lines are keyed by prologue
## Stage (Progress.Stage). Author a day's talk here.
##
## The voice: blue-collar, terse, warm, a little ribbing - long-haul cab talk. Nobody calls
## the pilot by a name; each regular has their own handles for the new one. The Foreman:
## rookie, kid. Dalla: greenhorn, sprout. Bex: fresh paint, greenhorn. Ollo: tenderfoot.
## (Never "noob" and the like.) Use them sparingly: most lines just talk, without addressing
## the pilot at all. A handle is for a first call, a tease, or a shout. "New hand" is the pilot's label (PILOT): the callsign, the
## tally, and their own line at roll call.
##
## Day 1's morning sends the pilot after Dalla; her escort lines (CrewDays: "On me. Stay
## close.") take it from there once the pilot undocks, so the morning only gets them ready.
## Day 3 sends the pilot (SIGNAL) to Sweep's unknown signal (the big derelict past Rook,
## OddReturn): Dalla teaches them to put a waypoint on it, flies out at their side, and keeps
## watch outside while they are aboard (DALLA_ABOARD). With the storm set to come (the dev
## panel's), the shower builds over the channel on the way out (SHOWER_BUILDUP), turns deadly
## while the pilot is inside (STORM), and the channel dies when the robot wakes.

## The pilot's callsign on the crew channel: what the crew call them.
## The pilot never speaks: this is only how the others name them.
const PILOT := "NEW HAND"

## The crew who check in at roll call, in the order they answer.
const CHECK_IN_ORDER: Array[String] = ["DALLA", "BEX", "OLLO"]

## What Dalla says at each step of her lessons (CrewLesson.Step), and when the pilot loses
## their block (LOST) or is through (CUT_DONE, SCRAP_DONE).
const LESSON := {
	"BREAK": "Dead plate. Two slabs of it, easy to start on. Watch me first. Hit it, hit it again, till it folds.",
	"BREAK_WAIT": "Your turn. Get close, hold {key:action}, let go in the band. Three hits, it folds.",
	"CLAMP": "There's your block. Now watch. Nose to the lug, and clamp.",
	"CLAMP_WAIT": "Now you. Nose to the lug, hold {key:action} till she bites.",
	"TOW": "That's a tow. Follow me home. Easy on the turns.",
	"DROP": "Cargo bay. Bring it in over the hatch and let go. The beam does the rest.",
	"DROP_WAIT": "Mine's in. Now yours. Over the hatch, hold {key:action} to let go.",
	"PING_WAIT": "There's good scrap round here, hiding dark with the debris. Come in close and tap {key:action} to ping.",
	"SCRAP_WAIT": "See it light up? That's good scrap. Same three hits, pays a lot better. All yours.",
	"LOST": "Lost your block? Happens. I marked you another. Break it, clamp it.",
	"CUT_DONE": "And that's the whole job. Break it, clamp it, bring it home. I'm going back out for more.",
	"SCRAP_DONE": "That's how you spot them. Now bring it home like I showed you. See you at the bay.",
}

## Dalla talking the pilot through the flight controls once they are off the berth
## (FlightCheck.STEPS), and when they are through.
const FLIGHT_CHECK := {
	"THRUST": "We'll check your controls on the way out. Give her some thrust and ease off the pad, {key:thrust}.",
	"REVERSE": "Good. Now back her up, {key:reverse_thrust}. That's your brakes, too.",
	"TURN": "Now swing the nose both ways. {key:turn_left}, then {key:turn_right}.",
	"STRAFE": "Last one. Slide sideways, {key:strafe_left} and {key:strafe_right}. Both sides.",
	"PASS": "She flies. Dash is coming up now.",
}
## Dalla's nudges when a flight check step drags on (FlightCheck.REMIND_AFTER): by the step
## with nothing done yet, or by the one control of a two-sided step still to do.
const FLIGHT_CHECK_NUDGE := {
	"THRUST": "Still on the pad. {key:thrust} takes you off.",
	"REVERSE": "Haven't seen you back her up yet. {key:reverse_thrust}.",
	"TURN": "Nose hasn't moved yet. {key:turn_left} and {key:turn_right}.",
	"STRAFE": "No sideways yet. {key:strafe_left} and {key:strafe_right}.",
	"turn_left": "That's one way. Now the other, {key:turn_left}.",
	"turn_right": "That's one way. Now the other, {key:turn_right}.",
	"strafe_left": "Other side too, {key:strafe_left}.",
	"strafe_right": "Other side too, {key:strafe_right}.",
}
## Dalla when the pilot works a control she hasn't asked for yet (FlightCheck.reach): it is
## locked, so she says what to do instead.
const FLIGHT_CHECK_EAGER := {
	"THRUST": "Easy. One thing at a time. Just thrust for now, off the pad. {key:thrust}.",
	"REVERSE": "Not yet. Back her up first, {key:reverse_thrust}.",
	"TURN": "Hold that. Just the nose for now, {key:turn_left} and {key:turn_right}.",
	"STRAFE": "Sideways now. {key:strafe_left} and {key:strafe_right}.",
}

## When each prologue day starts (CrewChatter), once the pilot is up. DAY_4 is a routine
## shift with nothing scripted yet.
const MORNING := {
	Progress.Stage.DAY_1: [
		["FOREMAN", "Morning, crew. Shift's open."],
		["FOREMAN", "Rookie, you're flying with Dalla today. Go where she goes, cut what she tells you."],
		["DALLA", "I'm on the galley pad, right next to you. I'll talk you off the berth."],
		["BEX", "Be nice to them, Dalla."],
	],
	Progress.Stage.DAY_2: [
		["FOREMAN", "Morning. Tally's back to zero."],
		["OLLO", "Loser cooks tonight."],
		["DALLA", "Ollo cooks every night."],
		["FOREMAN", "Rookie, out with Dalla again. She'll show you how to find the good scrap."],
		["BEX", "Bring a piece in and you might even beat her, fresh paint."],
	],
	Progress.Stage.DAY_3: [
		["FOREMAN", "Morning. Quiet sky for once. Let's keep it that way."],
		["FOREMAN", "Kid, you know the job now. Head out to Rook and get cutting."],
		["OLLO", "Cut close to home today, the rest of you."],
	],
	Progress.Stage.DAY_4: [
		["FOREMAN", "Morning, crew. Shift's open. Usual fields."],
	],
}

## A new day with the story still on the same stage (the pilot rested, died or was towed
## before its job was done): what is still to do.
const MORNING_AGAIN := {
	Progress.Stage.DAY_1: [["FOREMAN", "Fresh start, rookie. Still owe the bay your first block. Dalla'll take you out."]],
	Progress.Stage.DAY_2: [["FOREMAN", "Still no good scrap from you, rookie. Stick with Dalla till you land some."]],
	Progress.Stage.DAY_3: [["FOREMAN", "Morning, kid. Head out to Rook and get cutting."]],
}

## Day 3, once the pilot has set out toward Rook: the unknown signal comes up (OddReturn).
## The pilot is told to set the waypoint themselves (the tracker is not set for them).
const SIGNAL := [
	["FOREMAN", "Kid, hold on. Sweep's got an unknown signal past Rook. Go have a look. Dalla, go with them."],
	["DALLA", "Top of the board gets the curiosity run. Course they do."],
	["DALLA", "Your lead this time. Open your map, {key:open_map}, and find that signal."],
	["DALLA", "Park the mark on it and hit {key:chart_track}. That's a waypoint. Set it and I'm on your wing."],
	["BEX", "Probably nothing. Famous last words."],
]
## The signal is up and the pilot still has no waypoint on it: one now and then (OddReturn).
const SIGNAL_REMIND := [
	["DALLA", "Still sat on my pad. Map's {key:open_map}. Find the signal, {key:chart_track}."],
	["FOREMAN", "Kid, that signal's on your map. Put a waypoint on it. Dalla's waiting on you."],
	["DALLA", "No waypoint, no wingman. Map's {key:open_map}."],
]
## The pilot put a waypoint on the signal: Dalla comes out at their side.
const SIGNAL_PINNED := [
	["DALLA", "There's your heading. You lead. I'm coming up on your wing."],
]
## DAY_3's again, once the signal has come up.
const MORNING_SIGNAL := [["FOREMAN", "That unknown signal's still sitting out past Rook, kid. Pin it on your map and go have a look."]]

## The pilot coming up on the derelict for the first time (OddReturn.arrive_tick): the signal
## is a ship. Dalla says it first, whatever else the crew were on about; idle talk keeps off
## the channel out there (OddReturn.holds_channel), so nothing gets in ahead of her.
const DALLA_ARRIVED := [
	["DALLA", "Sprout. Ease off. You seeing this?"],
	["DALLA", "That's no rock. That's a ship. A big one. MV TALLOW, says the paint on her."],
	["DALLA", "Long-hauler, and dead as they come. No lights, no beacon. Nobody's flown her in years."],
	["FOREMAN", "A whole hauler, past Rook, and nobody's filed it. Careful, kid."],
	["DALLA", "Her hold doors are hanging open underneath. That's your way in. I'll keep watch out here."],
]

## Dalla holding outside the derelict's breach while the pilot is aboard, one now and then by
## time aboard (OddReturn.aboard_tick).
const DALLA_ABOARD := [
	["DALLA", "I'm parked by the doors. Nothing out here but me and the dark."],
	["DALLA", "Still reading you clear. Take it slow in there, mind the walls."],
	["DALLA", "Old long-hauler, this. My uncle crewed one like her. Smelled of coolant and socks, he said."],
	["DALLA", "Anything in there worth the trip? Holler if you get stuck."],
]
## The left hold's door opening, heard through the hull (OddReturn.left_door_opened).
const DALLA_LEFT_DOOR := [
	["DALLA", "Heard a door go from out here. Whole hull rang with it. Easy in there."],
]
## The pilot's ping reaching the TALLOW's gate stone in its hold, once a day
## (OddReturn.stone_tick): what it is is nobody's guess, so bring all of it out.
const DALLA_STONE := [
	["DALLA", "Your sweep just threw something odd back at my board. That's no crate in there."],
	["DALLA", "Don't go picking at it. Clamp it and bring the whole thing out to me. Might be worth something."],
]
## The last chunk of the Veld Gate's ring is home and the ring powers up (Gate._check_stones),
## once a save.
## PLACEHOLDER: the user is rewriting these
const GATE_POWERED := [
	["DALLA", "Your board just went purple. What did you do out there?"],
	["DALLA", "Whatever that ring is, it's awake. Don't you fly into it. Not today."],
]
## Coming back out through the breach with the gate stone on the nose.
const DALLA_QUIET := [
	["DALLA", "There you are. You went quiet in there. Had me talking to myself."],
	["DALLA", "And what's that on your nose? ...Alright. Bring it home. I'm on your wing."],
]
## Coming back out through the breach without it.
const DALLA_BACK_OUT := [
	["DALLA", "There you are. Came out empty? Go on back in when you're ready. I'll keep watch."],
]

## DAY_2's again with the good scrap already in (the pilot died or was towed before resting):
## the day's job is done, and the rest of the shift is theirs.
const MORNING_SCRAP_IN := [["FOREMAN", "Morning. Good scrap's in, rookie. Rest of the shift's yours."]]

## The pilot coming up on the arm with the artifact, once a save (CrewChatter).
const ARTIFACT_NEAR := [
	["BEX", "Whoa. Hold on. Greenhorn, what IS that? Bring it into the light."],
	["BEX", "Look at those lines. Somebody made that, before there was anybody. And it's been asleep under Rook this whole time."],
	["BEX", "Nobody buries just one of something. There's more out there. There has to be. Don't you want to see?"],
]

## A gate chunk (ScrapBlock.is_chunk) on the pilot's nose near SRV-7's bay (CrewChatter.refuse):
## the bay won't take it, and Bex puts the ring it came out of on the pilot's board. The whole
## of it the first time in a save; CHUNK_REFUSED_AGAIN on a later day, at most once a day.
const CHUNK_REFUSED := [
	["BEX", "Whoa, no. I'm not touching that."],
	["BEX", "Look at the edges. Same lines as that busted ring out past Veld. Putting it on your board."],
	["FOREMAN", "You heard her, kid. Take it out there."],
]
const CHUNK_REFUSED_AGAIN := [["BEX", "Not in my bay, greenhorn. The ring. It's on your board."]]

## The artifact has gone into its own container.
const ARTIFACT_STORED := [
	["BEX", "That's not going in with the scrap. I've put it in a can of its own. Locked it, too."],
	["FOREMAN", "Good. No pay on that one, kid. Can't price it when nobody knows what it is."],
	["BEX", "It hummed when I set it down. Tell me somebody else heard that."],
	["DALLA", "Nobody heard anything, Bex. Leave it shut."],
]

## The TALLOW's gate stone has gone into the artifact's container beside the first: the
## second one, which pays off Bex's "Nobody buries just one of something" (ARTIFACT_NEAR).
const SECOND_ARTIFACT := [
	["BEX", "Same lines as the first. Stowed in a hold, out on a dead hauler. Told you. Nobody buries just one."],
	["FOREMAN", "Two's a pattern, kid. I don't like patterns I didn't draw."],
	["DALLA", "Sprout towed it all the way home without a word. Least we can do is not drop it."],
	["BEX", "They're humming. Both of them. Together this time."],
	["FOREMAN", "Lock it up next to the other one, Bex. That's the shift. Everybody in."],
]

## Watching the battery (the cell): what the pilot is told once, after their first delivery,
## and as it runs LOW and onto RESERVE. Dalla says those two while a lesson is hers.
const BATTERY_TIP := [
	["FOREMAN", "Rookie, keep an eye on your battery. The arc by the bolt, left of your dial."],
	["FOREMAN", "It drains the whole time you're out. Once you're spent, head in, dock and rest."],
]
const BATTERY_LOW := "Battery's getting low, rookie. Start heading in. Dock and rest."
const BATTERY_SPENT := "You're spent, kid. You're on reserve now. Get in and rest, before we have to tow you."

## The pilot straying far from home: said once, the first time out (CrewChatter.STRAY_AT).
const STRAY := [
	["FOREMAN", "Rookie, where are you going? Work's back here. Turn around."],
]
## The same, while a lesson is Dalla's: nobody else is on the channel.
const STRAY_LESSON := "SPROUT! Wrong way! Get back here, NOW!"

## Towed home: the crew let the pilot hear about it, by how far out the ship died
## (TowReach.Reach: NEAR, MID, FAR, in that order). One exchange each tow, in turn.
const TOWED := [
	# NEAR: dead in sight of the bay
	[
		[["FOREMAN", "You died in the DRIVEWAY, rookie. I could see you from the window."],
			["OLLO", "I didn't even need the tow line. Gave you a shove with the arm."],
			["BEX", "Little more juice and you'd have coasted in. So close. So embarrassing."]],
		[["DALLA", "Sprout. You were RIGHT THERE. You could've waved."],
			["FOREMAN", "Cut it that fine again and I'm docking it from your credits twice."]],
		[["BEX", "Parked it out front again, huh? Want us to put out a mat?"],
			["FOREMAN", "Home's no good to you if you can't reach it. Leave yourself a margin."]],
	],
	# MID: out in the ring, an ordinary haul
	[
		[["FOREMAN", "Look who's up. Ran your battery flat, and we had to drag your ass home."],
			["DALLA", "Two hours on a tow line. Two hours. My dinner's cold."],
			["BEX", "You snored the whole way. On an open channel."],
			["FOREMAN", "Tow's coming out of your credits. Next time, watch the battery."]],
		[["FOREMAN", "Again? We rescued your ass AGAIN?"],
			["OLLO", "I'm painting TOW ME on your hull, tenderfoot. Big letters."],
			["DALLA", "You owe me a dinner. Two, now."]],
		[["BEX", "New shift rule: somebody always keeps a tow line warm for fresh paint."],
			["FOREMAN", "Not funny. Kid, every time we haul your ass in, nobody's cutting. Come home before you're spent."]],
	],
	# FAR: past the ring, where they'd been told to turn around
	[
		[["FOREMAN", "Do you know how far out you were? Do you? We had to go past the ring to get you."],
			["DALLA", "Half a shift's charge on the hauler. Just getting there."],
			["BEX", "I watched your dot the whole way out. Kept waiting for it to turn around."],
			["FOREMAN", "We told you to turn around. Next time we might not come."]],
		[["OLLO", "Took us so long to find you, I thought we'd be towing back a museum piece."],
			["FOREMAN", "You go out that far again, you go with a full cell and a reason. Got it?"]],
		[["DALLA", "I lost the tow line on my scope twice out there. TWICE."],
			["BEX", "Foreman wouldn't let anyone talk for the whole run back. It was awful."],
			["FOREMAN", "Because I was writing your incident report in my head. Stay in the ring."]],
	],
]

## Day 3, the flight out to the unknown signal: the shower comes early, and the crew go from
## enjoying it to uneasy. Each is [how far out (0 at SRV-7, 1 at the derelict), callsign,
## text], said once the pilot is that far along (OddReturn).
const SHOWER_BUILDUP := [
	[0.8, "OLLO", "Hey. Saw one go by, way out past the ring. And another."],
	[0.88, "BEX", "That the shower? Bit early. Foreman, wasn't that meant to be tonight?"],
	[0.95, "FOREMAN", "It's early. Everyone keep it close. Rookie, quick look and straight home."],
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
	[0.5, "FOREMAN", "Tower's holed! Bex, get out of there!"],
	[0.64, "DALLA", "Kid? Kid, where are you. Answer me."],
	[0.78, "DALLA", "Stay out there. You hear me? Whatever you do, stay out there."],
	[0.88, "FOREMAN", "All hands, brace, brace, brace."],
]

## The first block the pilot delivers on each day.
const FIRST_DELIVERY := {
	Progress.Stage.DAY_1: ["FOREMAN", "Bay's got your first block, rookie. Good. Now do it again."],
	Progress.Stage.DAY_2: ["BEX", "Fresh paint's on the board. Watch your back, Dalla."],
	Progress.Stage.DAY_3: ["FOREMAN", "Block in. Keep them coming, but keep them close."],
	Progress.Stage.DAY_4: ["FOREMAN", "Block in. Good start, kid."],
}

## Any later delivery, taken in turn (CrewChatter rate-limits them).
const DELIVERY := {
	Progress.Stage.DAY_1: [
		["BEX", "Got it. That one yours, fresh paint?"],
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
		["BEX", "Another block. Somebody wants off cooking."],
	],
	Progress.Stage.DAY_4: [
		["DALLA", "Clean tow. You're getting the hang of it."],
		["BEX", "Got it. Keep them coming."],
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
		[["DALLA", "Watch your drift on the tow. Block wants to keep going when you stop."]],
		[["BEX", "Ring's thick this week. Somebody's been dumping again."]],
		[["OLLO", "Found a boot. Just the one. Don't want to think about it."]],
		[["FOREMAN", "Dead plate pays, but not much. Lit scrap's where the shift is."]],
		[["DALLA", "Ollo, you're drifting into my patch."],
			["OLLO", "Your patch? Since when do you own a patch?"]],
		[["OLLO", "Rook looks bigger today. Or I'm closer. One of those."]],
	],
	Progress.Stage.DAY_2: [
		[["BEX", "Tally check. Who's winning? Don't answer that, Dalla."],
			["DALLA", "I'm not saying anything. I'm cutting."]],
		[["OLLO", "If I win, nobody gets to complain about my stew for a week."]],
		[["FOREMAN", "Less talk, more tow. Board's wide open."]],
		[["BEX", "Greenhorn, you sweep like you're angry at it. I like it."]],
		[["OLLO", "Cutter's running hot again. Foreman, I'm putting in a ticket."],
			["FOREMAN", "Ollo, you've put in that ticket every day since I've known you."]],
		[["DALLA", "Clean cuts. Don't rush the last hit."]],
		[["BEX", "Anyone seen my good wrench? The one with the tape."],
			["OLLO", "Dalla's got it. Dalla's always got it."]],
	],
	Progress.Stage.DAY_3: [
		[["OLLO", "Quiet out here today. Nice."]],
		[["OLLO", "That thing in the locked can. Is it meant to glow?"],
			["BEX", "Stop looking at it, Ollo."]],
		[["BEX", "Sky's doing something funny out past Rook. Anyone else seeing that?"],
			["FOREMAN", "Keep your eyes on the arm, Bex."]],
		[["DALLA", "Don't love the light today. Can't say why."]],
	],
}

## What each crew member says back when the pilot's Sweep washes over their ship (CrewShip),
## taken in turn. Dalla answers through her own lessons too, so hers fit any point of the shift.
const PINGED := {
	"DALLA": [
		"I see you. Point that at the scrap.",
		"Ping me again and I start charging rent.",
		"Yes, I'm still here.",
		"That tickles. Quit it.",
		"Loud and clear, sprout. My grandmother heard that one.",
		"First week, I pinged everything too. Pinged a moon for an hour. It never wrote back.",
		"You found me. Good eye. I'm the one with the engine.",
		"Hear how it comes back soft? That's my hull. Old paint eats the edges.",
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
	Progress.Stage.DAY_3: ["FOREMAN", "That's the shift. Everyone in. Roll call."],
}

## Each check-in, per callsign: name, pad (or post, for Bex, who works
## the arm), home.
const CHECK_IN := {
	Progress.Stage.DAY_1: {
		"DALLA": "Dalla. Galley pad. Home.",
		"BEX": "Bex. Tower. Arm's stowed, and I'm starving.",
		"OLLO": "Ollo. Med bay pad. Home.",
	},
	Progress.Stage.DAY_2: {
		"DALLA": "Dalla. Galley pad. Home.",
		"BEX": "Bex. Tower. Arm's stowed. Somebody owes me dinner.",
		"OLLO": "Ollo. Med bay pad. Home, and sore.",
	},
	Progress.Stage.DAY_3: {
		"DALLA": "Dalla. Galley pad. Home.",
		"BEX": "Bex. Tower. Arm's stowed.",
		"OLLO": "Ollo. Med bay pad. Home.",
	},
}

## The Foreman's own check-in, which leads into the tally.
const TALLY_INTRO := "Foreman. All home. Tally:"
## How the Foreman names each one in the tally ("Dalla 48").
const TALLY_NAMES := {"DALLA": "Dalla", "OLLO": "Ollo", "NEW HAND": "New hand"}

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
		["FOREMAN", "Blocks, but no good scrap. Dalla takes it. Get some tomorrow, rookie."],
	],
	"day3_done": [
		["FOREMAN", "And the kid went and had a look at that signal. Good work. Get some sleep."],
	],
	"day3_none": [
		["FOREMAN", "That signal's still sitting out past Rook, kid. Go have a look tomorrow."],
	],
	"day3_quiet": [
		["FOREMAN", "Steady shift, kid. Same again tomorrow."],
	],
}

## The forecast that ends roll call: the shower is coming (FORECAST), or it is the last night
## before it (FORECAST_NEAR). Neither says how many days: the pilot's jobs set the pace.
const FORECAST := ["FOREMAN", "Sweep's got a meteor shower heading our way. Nothing to fret. Sleep."]
const FORECAST_NEAR := ["FOREMAN", "That shower's getting close. Stay near home. Sleep."]

## MOSS's carrier is due in tomorrow (MossCarrier.in_on): said at the end of roll call before
## the forecast, or on its own before the dark on a night with no roll call (RollCall). The
## night before his first visit gets CARRIER_DUE_FIRST, every one after CARRIER_DUE.
const CARRIER_DUE_FIRST := [
	["FOREMAN", "Moss is due in tomorrow. Old hauler, trades out of that tug of his. Parks off the strip."],
	["BEX", "Bet he's still got the plants."],
]
const CARRIER_DUE := [
	["FOREMAN", "Moss's hauler is due in tomorrow. Have something worth his while in the bay."],
]
## MOSS hailing the pilot the first time they come near his carrier on a visit
## (MossCarrier.hello): one per visit in turn, the last from then on.
const MOSS_HELLO: Array[String] = [
	"There's the new hand. Come aboard, I've kept the kettle on.",
	"Back again. Kettle's on. Mind the vines by the hatch.",
	"Still flying, good. Come in out of the cold a while.",
]
## MOSS at the top of his TRADER page (TraderPage): a greeting of two lines per visit
## (MossCarrier.visit), the last pair from then on.
const MOSS_TRADER_GREETING: Array[Array] = [
	["Thought I'd see you.", "Dalla says you cut clean."],
	["Mind the drip, I've just watered.", "Have a look. No hurry."],
	["Good to see you in one piece.", "Pods are full. Take your time."],
]
## MOSS turning down a buy on his TRADER page (TraderStock.refusal). SHORT takes how many
## credits the pilot is short.
const MOSS_SHORT := "You're %d short."
const MOSS_OWNED := "You've got that one already."
const MOSS_CLOSED := "Trade's done from the berth. Come aboard."
const MOSS_NO_SUCH := "Don't carry that, sorry."
## The gate stone, asked for (TraderStock.STONE). Never says what it is.
const MOSS_NOT_FOR_SALE := "That one's not for sale. Not for credits, anyway."
## A plant asked for before SRV-7 has its observatory (StationGoods.needs).
const MOSS_NEEDS_GLASS := "Nowhere to put it yet. Plants want glass over them."
## A second case of beer on one visit: he only ever has the one.
const MOSS_BEER_GONE := "That was the last case. Next run."
## The crew on the channel as a case of beer comes back off MOSS's carrier (TraderStock.
## crew_answer): one per case, in turn, round again after the last. [callsign, text].
const BEER_CREW := [
	["BEX", "Is that a case? Tell me that's a case."],
	["OLLO", "Warm, isn't it. Moss's always is. Still counts."],
	["DALLA", "Galley fridge, not the med bay fridge. I'm not saying it twice."],
	["FOREMAN", "Not before the tally. After the tally, I didn't see a thing."],
	["BEX", "Moss beer. Tastes like his tug smells. Love it."],
]
## The first bottle of mouthwash off MOSS's carrier, on the channel (TraderStock.crew_answer).
const MOUTHWASH_CREW := ["BEX", "Why does a plant man have a pod full of mouthwash? No, don't ask him."]
