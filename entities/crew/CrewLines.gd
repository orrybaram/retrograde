extends RefCounted
class_name CrewLines

## What SRV-7's crew say through the prologue, as data: each day's morning, their reactions to
## the pilot's deliveries, and roll call at rest. Each line is [callsign, text]; CrewChatter
## and RollCall put them on the crew channel (RobotRadio.crew). A day's talk is keyed by
## the prologue's Progress.Stage, as a pool: a list of takes, one a day in turn (`turn`), so a
## shift that comes round again doesn't say the same thing. A stage with no entry of its own
## talks like another (LIKE). Read a table with `pool`. Author a shift's talk here.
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
## The heading (Progress.Stage.HEADING) sends the pilot (SIGNAL) to Sweep's unknown signal (the big derelict short of Veld,
## OddReturn): Dalla teaches them to put a waypoint on it, flies out at their side, and keeps
## watch outside while they are aboard (DALLA_ABOARD). With the storm set to come (the dev
## panel's), the shower builds over the channel on the way out (SHOWER_BUILDUP), turns deadly
## while the pilot is inside (STORM), and the channel dies when the robot wakes.

## The pilot's callsign on the crew channel: what the crew call them.
## The pilot never speaks: this is only how the others name them.
const PILOT := "NEW HAND"

## The crew who check in at roll call, in the order they answer.
const CHECK_IN_ORDER: Array[String] = ["DALLA", "BEX", "OLLO"]

## Stages that talk like another where they have nothing of their own to say.
const LIKE := {
	Progress.Stage.JOB: Progress.Stage.ORDINARY,
	Progress.Stage.OPEN: Progress.Stage.ORDINARY,
	Progress.Stage.REMIND: Progress.Stage.HEADING,
	Progress.Stage.STONE_OUT: Progress.Stage.HEADING,
}


## What `table` has for `stage`: its own pool, or the one it talks like (LIKE). Empty when
## the crew aren't there to say it.
static func pool(table: Dictionary, stage: int) -> Array:
	return table.get(stage, table.get(LIKE.get(stage, -1), []))


## The take of `takes` for calendar day `day`: one a day, in turn. Null with none.
static func turn(takes: Array, day: int) -> Variant:
	return takes[posmod(day - 2, takes.size())] if not takes.is_empty() else null


## Show-once key (RobotRadio.has_seen) for `entry` in chatter pool `kind`: by what is said, not
## its slot, so adding or sharing lines across shifts never replays one already heard.
static func seen_key(kind: String, entry: Variant) -> StringName:
	var raw: String = entry if entry is String else JSON.stringify(entry)
	return StringName("crew_%s_%s" % [kind, raw.md5_text().left(12)])


## Whether `entries` still has anything not yet marked seen under `kind`.
static func has_unseen(kind: String, entries: Array) -> bool:
	for entry in entries:
		if not RobotRadio.has_seen(seen_key(kind, entry)):
			return true
	return false


## Indices of `entries` not yet marked seen under `kind`, in pool order.
static func unseen_indices(kind: String, entries: Array) -> Array[int]:
	var out: Array[int] = []
	for i in entries.size():
		if not RobotRadio.has_seen(seen_key(kind, entries[i])):
			out.append(i)
	return out


## Marks and returns the first unseen entry of `entries` under `kind`, or null once spent.
static func take_unseen(kind: String, entries: Array) -> Variant:
	for entry in entries:
		var key := seen_key(kind, entry)
		if not RobotRadio.has_seen(key):
			RobotRadio.mark_seen(key)
			return entry
	return null


## What Dalla says at each step of day 1's lesson (CrewLesson.Step), and when the pilot loses
## their block (LOST) or is through (CUT_DONE, then
## where to read it all again: CUT_MANUAL, the ship's manual and the key for it).
const LESSON := {
	"BREAK": "Dead plate. Two slabs of it, easy to start on. Watch me first. A few small cuts and we wrap it up.",
	"BREAK_WAIT": "Your turn. Get close, hold {key:action}, let go in the band. Few small cuts, same as mine.",
	"CLAMP": "There's your block. Now watch. Nose to the lug, and clamp.",
	"CLAMP_WAIT": "Now you. Nose to the lug, hold {key:action} till she bites.",
	"TOW": "That's a tow. Follow me home. Easy on the turns.",
	"DROP": "Cargo bay. Bring it in over the hatch and let go. The beam does the rest.",
	"DROP_WAIT": "Mine's in. Now yours. Over the hatch, hold {key:action} to let go.",
	"LOST": "Lost your block? Happens. I marked you another. Break it, clamp it.",
	"CUT_DONE": "And that's the whole job. Break it, clamp it, bring it home. I'm going back out for more.",
	"CUT_MANUAL": "Easy job. If you missed something, check out your manual, {key:open_map|menu_tab_next}.",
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

## When each day starts (CrewChatter), once the pilot is up.
const MORNING := {
	Progress.Stage.DAY_1: [[
		["FOREMAN", "Morning, crew. Shift's open."],
		["FOREMAN", "Rookie, you're flying with Dalla today. Go where she goes, cut what she tells you."],
		["FOREMAN", "And there's the board. Friendly contest, most scrap in the bay by end of shift."],
		["OLLO", "It's just for fun. I've been at it a while, that's all."],
		["DALLA", "I'm on the galley pad, right next to you. I'll talk you off the berth."],
		["BEX", "Be nice to them, Dalla."],
	]],
	Progress.Stage.ORDINARY: [
		[
			["FOREMAN", "Morning. Tally's back to zero."],
			["OLLO", "Winner cooks tonight."],
			["DALLA", "Ollo cooks every night."],
		],
		[
			["FOREMAN", "Morning, crew. Shift's open. Usual fields."],
		],
		[
			["FOREMAN", "Morning. Board's wide open."],
			["BEX", "Keep the blocks coming and you might even beat Dalla, fresh paint."],
		],
	],
	# The one morning the Foreman brings up the job (Progress.JOB_TOLD): nobody repeats it
	Progress.Stage.JOB: [[
		["FOREMAN", "Got a job for you, kid. You'll need a bigger cell first, though. Moss carries them."],
		["OLLO", "What job?"],
		["FOREMAN", "Not yours."],
	]],
	# SIGNAL, with where it is, comes straight after
	Progress.Stage.HEADING: [[
		["FOREMAN", "Morning, crew. Kid, that job."],
	]],
	Progress.Stage.REMIND: [[
		["FOREMAN", "That unknown signal's still sitting out toward Veld, kid. Pin it on your map and go have a look."],
	]],
	# Both say where it goes, for a pilot who left it out there and never got Bex's refusal
	Progress.Stage.STONE_OUT: [
		[
			["OLLO", "That thing you pulled off the hauler. Any idea what it is?"],
			["DALLA", "Old. That's all I've got."],
			["BEX", "It's got the same lines as the Horseshoe. That's what I've got."],
		],
		[
			["BEX", "That thing you pulled off the hauler. You didn't just leave it out there?"],
			["BEX", "It came out of the Horseshoe. I'd put money on it."],
		],
	],
}

## The first morning after the pilot brought the TALLOW's stone out before the Foreman ever gave
## them the heading, told about the job or not (CrewChatter.play_morning), once a save. Fits a
## stone still loose and one already in the ring.
const JOB_SCOOPED := [
	["FOREMAN", "That job I was saving for you, kid. Unknown signal, out toward Veld."],
	["DALLA", "It's a dead hauler. They've been. Had her open and came out with a piece of her."],
	["FOREMAN", "Course they have. Well. Saves me the charge."],
]

## The first morning after the TALLOW's stone is fitted (Progress.Stage.OPEN), once a save, while
## the CALLOW's seed drawer has never been on the pilot's nose (CrewChatter.play_morning): Dalla
## on the beacon blinking across Veld from the ring (CallowPod). A rumour, not a job: no
## waypoint, and nothing about who might want what is in it.
const POD_RUMOUR := [
	["DALLA", "Since you like the far side so much, sprout. There's a beacon blinking out past Veld, round the back from the Horseshoe."],
	["OLLO", "Stores pod off some hauler. Been up there forever."],
	["DALLA", "Forever, and nobody's ever been to look."],
	["BEX", "Nothing in a stores pod worth the charge, fresh paint."],
]

## The crew on the Horseshoe, what they call the broken ring out toward Veld, after the pilot's
## first delivery, once a save (CrewChatter). "The ring" is Rook's debris, never this.
const HORSESHOE := [
	["BEX", "Clear out today. I can see the Horseshoe from up here."],
	["DALLA", "Big broken ring, out toward Veld. Older than anybody."],
	["FOREMAN", "Surveyed, written up, forgotten. Nothing on it you can cut."],
]

## The first sight of the broken ring out toward Veld, whatever the day, once a save
## (CrewChatter._on_gate_identified): RING_ALONE on the pilot's own, RING_WITH_DALLA with her on
## their wing. With her there and the ring already found, RING_KNEW instead, once.
const RING_ALONE := [
	["BEX", "You're at the Horseshoe. What's it like up close? Nobody ever goes."],
	["FOREMAN", "Survey went. Forty pages to say they didn't know. Eyes on the job, kid."],
]
const RING_WITH_DALLA := [
	["DALLA", "There's the Horseshoe. Been there longer than any of us."],
]
const RING_KNEW := [
	["DALLA", "You've already been poking at it, haven't you."],
]

## HEADING's morning for a pilot who bought the big cell before the Foreman ever brought up the job.
const HEADING_UNTOLD := [
	["FOREMAN", "Got a job for you, kid. Good thing you picked up that cell."],
]

## The pilot buys the big cell with the job told and still to do (CrewChatter).
const CELL_BOUGHT := [
	["FOREMAN", "That'll do it. Get some sleep. I'll give you the heading in the morning."],
]

## A new day still on DAY_1 (the pilot rested, died or was towed before a block went in).
const MORNING_AGAIN := [
	["FOREMAN", "Fresh start, rookie. Still owe the bay your first block. Dalla'll take you out."],
]

## The heading, straight after its morning's lines: the unknown signal comes up (OddReturn).
## The pilot is told to set the waypoint themselves (the tracker is not set for them).
const SIGNAL := [
	["FOREMAN", "Sweep's got an unknown signal out toward Veld, past the Horseshoe. Go have a look. Dalla, go with them."],
	["DALLA", "New hand gets the curiosity run. Course they do."],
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
## The pilot coming up on the derelict for the first time (OddReturn.arrive_tick): the signal
## is a ship. Dalla says it first, whatever else the crew were on about; idle talk keeps off
## the channel out there (OddReturn.holds_channel), so nothing gets in ahead of her.
const DALLA_ARRIVED := [
	["DALLA", "Sprout. Ease off. You seeing this?"],
	["DALLA", "That's no rock. That's a ship. A big one. MV TALLOW, says the paint on her."],
	["DALLA", "Long-hauler, and dead as they come. No lights, no beacon. Nobody's flown her in years."],
	["FOREMAN", "A whole hauler, this side of Veld, and nobody's filed it. Careful, kid."],
	["DALLA", "Her hold doors are hanging open underneath. That's your way in. I'll keep watch out here."],
]
## The same, to a pilot who had found it on their own before the signal came up, once a save.
const DALLA_KNEW := [
	["DALLA", "So that's where you've been going."],
	["DALLA", "A dead hauler, and you never said a word. Alright. In you go. I'll keep watch out here."],
]
## A pilot at the TALLOW who has never once pinged, alone or with her, over the radio, once a
## save (OddReturn.nudge_tick): her doors need it. It doesn't say they never have: a save from
## before that was kept track of can't tell.
const PING_NUDGE := [
	["DALLA", "Dark in a hull like that. Hold {key:action} a second, let go, and it pings. It finds what your lamps won't."],
]

## Dalla holding outside the derelict's breach while the pilot is aboard, one now and then by
## time aboard (OddReturn.aboard_tick), each once a save.
const DALLA_ABOARD := [
	["DALLA", "I'm parked by the doors. Nothing out here but me and the dark."],
	["DALLA", "Still reading you clear. Take it slow in there, mind the walls."],
	["DALLA", "Old long-hauler, this. My uncle crewed one like her. Smelled of coolant and socks, he said."],
	["DALLA", "Anything in there worth the trip? Holler if you get stuck."],
	["DALLA", "Hull's thick on these old girls. Keep an eye on your signal."],
	["DALLA", "Counted six patches on her port flank alone. Whoever ran her kept her flying on stubborn."],
	["DALLA", "Quiet out here. Can't even hear Ollo from this far."],
	["DALLA", "No hurry, sprout. I've got plenty of cell and nowhere else to sit."],
	["DALLA", "Still right where you left me. Mind your corners on the way back."],
]
## The left hold's door opening, heard through the hull (OddReturn.left_door_opened), once a save.
const DALLA_LEFT_DOOR := [
	["DALLA", "Heard a door go from out here. Whole hull rang with it. Easy in there."],
]
## The pilot's ping reaching the TALLOW's gate stone in its hold, once a save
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
	["DALLA", "Whatever the Horseshoe is, it's awake. Don't you fly into it. Not today."],
]
## Coming back out through the breach with the gate stone on the nose, once a save.
const DALLA_QUIET := [
	["DALLA", "There you are. You went quiet in there. Had me talking to myself."],
	["DALLA", "And what's that on your nose? ...Alright. You lead. I'm on your wing."],
]
## Coming back out through the breach without it: one line per empty exit, until spent.
const DALLA_BACK_OUT := [
	["DALLA", "There you are. Came out empty? Go on back in when you're ready. I'll keep watch."],
	["DALLA", "Taking a breather? Hull's not going anywhere. Back in when you're set."],
	["DALLA", "Still reading empty on your nose. Give her holds another sweep."],
	["DALLA", "Out again? I'm not going anywhere, sprout. Take your time."],
]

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
	["BEX", "Look at the edges. Same lines as the Horseshoe. Putting it on your board."],
	["FOREMAN", "You heard her, kid. Take it out there."],
]
const CHUNK_REFUSED_AGAIN := [["BEX", "Not in my bay, greenhorn. The Horseshoe. It's on your board."]]

## The TALLOW's gate stone (GateChunks.STONE_1) has gone into its hole in the Veld Gate, and the
## Gate didn't power up on it (CrewChatter). If it was the last, only GATE_POWERED plays.
const STONE_1_FITTED := [
	["BEX", "It went right in. Like it was never gone."],
	["OLLO", "So what happens when it's full?"],
	["DALLA", "Could be nothing."],
	["FOREMAN", "Then we're out nothing. Keep an eye out for the rest, kid."],
]

## The same, once the crew know what the Horseshoe did (CrewChatter.knows_tow).
const STONE_1_FITTED_KNOWN := [
	["BEX", "It went right in. Like it was never gone."],
	["OLLO", "So when it's full, it lights up?"],
	["DALLA", "That's what their log said."],
	["FOREMAN", "Keep an eye out for the rest, kid."],
]

## The pilot has read the TALLOW's crew log with Dalla outside (OddReturn.crew_log_read), once a
## save.
const LOG_READ := [
	["DALLA", "Say that again. It lit up?"],
	["OLLO", "Roads. My gran said."],
]

## The first morning after the TALLOW's stone comes out (CrewChatter.play_morning), once a save:
## what the Horseshoe did, and what is on the other side. This is act 1's goal, said out loud, so
## it never waits on the log being read. TOW_PUT_BACK in place of the Foreman's last word while
## the stone isn't in yet.
const TOW := [
	["FOREMAN", "Dalla went through the hauler's logs. Tell them."],
	["DALLA", "The Horseshoe worked. They put their whole tow through it. Then somebody cut a piece off, and it quit."],
	["FOREMAN", "So there's a full tow on the other side, and nobody's claimed it in forty years. %s"],
	["BEX", "Forget the tow. Who built it?"],
	["DALLA", "It took one crew's tow and left them stranded. I'd leave it alone."],
]
const TOW_FIND_REST := "Find the rest of those pieces, kid."
const TOW_PUT_BACK := "Put that piece back in and find the rest, kid."


static func tow_lines(fitted: bool) -> Array:
	return TOW.map(func(l: Array) -> Array:
		return [l[0], l[1].replace("%s", TOW_FIND_REST if fitted else TOW_PUT_BACK)])

## The floater (GateChunks.FLOATER), the first piece to go back in: nobody knew the ring took
## them. Nothing is said for it after another piece has gone in.
const FLOATER_FITTED_FIRST := [
	["BEX", "It took it? What do you mean, it took it?"],
]

## Stone 2 (GateChunks.STONE_2), torn out of its boulder (GateRock), has gone into its hole in
## the Veld Gate, and the Gate didn't power up on it (CrewChatter). If it was the last, only
## GATE_POWERED plays. Fits come in any order: nothing here counts them.
const STONE_2_FITTED := [
	["BEX", "That one's been out there a while. There's still rock in the cracks."],
]

## The CALLOW's seed drawer has gone down into the bay, unpaid (CrewChatter._on_seeds_stored).
## Bex only puts it by: the line points at nobody who might want it.
const SEEDS_STORED := [
	["BEX", "Seeds? Huh. Not scrap, then. I'll keep them somewhere cold."],
]

## A part of the MALLOW's observation deck has gone down into the bay: Bex's line for the first
## of the three in, whichever it is, then the second, then the last (CrewChatter._tick_globe_part).
const GLOBE_PART_STORED := [
	["BEX", "That's off an observation deck. We've got a frame that size."],
	["BEX", "Same ship as the last one. The bolts match."],
	["BEX", "That's all of it. Come and look in the morning."],
]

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

## Towed home on Dalla's nose: the crew let the pilot hear about it, by how far out the ship died
## (TowReach.Reach: NEAR, MID, FAR, in that order). Each exchange once a save, quiet once spent.
const TOWED := [
	# NEAR: dead in sight of the bay
	[
		[["FOREMAN", "You died in the DRIVEWAY, rookie. I could see you from the window."],
			["OLLO", "Dalla was out and back before I had my boots on."],
			["BEX", "Little more juice and you'd have coasted in. So close. So embarrassing."]],
		[["DALLA", "Sprout. You were RIGHT THERE. You could've waved."],
			["FOREMAN", "Cut it that fine again and I'm docking it from your credits twice."]],
		[["BEX", "Parked it out front again, huh? Want us to put out a mat?"],
			["FOREMAN", "Home's no good to you if you can't reach it. Leave yourself a margin."]],
		[["OLLO", "Could've thrown you a line from the pad, tenderfoot."],
			["DALLA", "Shortest tow on the books. Still goes on the books."]],
		[["BEX", "I watched you coast right up to the lights and quit. Heartbreaking."],
			["FOREMAN", "The pad is fifty metres past where you stopped, kid. Fifty."]],
	],
	# MID: out in the ring, an ordinary haul
	[
		[["FOREMAN", "Look who's up. Ran your battery flat, and we had to drag your ass home."],
			["DALLA", "Two hours with you on my nose. Two hours. My dinner's cold."],
			["BEX", "You snored the whole way. On an open channel."],
			["FOREMAN", "Tow's coming out of your credits. Next time, watch the battery."]],
		[["FOREMAN", "Again? We rescued your ass AGAIN?"],
			["OLLO", "I'm painting TOW ME on your hull, tenderfoot. Big letters."],
			["DALLA", "You owe me a dinner. Two, now."]],
		[["BEX", "New shift rule: Dalla keeps her engine warm for fresh paint."],
			["FOREMAN", "Not funny. Kid, every time we haul your ass in, nobody's cutting. Come home before you're spent."]],
		[["DALLA", "Found you drifting behind a slab with your lamps dark. Look at your dial once in a while."],
			["OLLO", "Saved you a bowl, anyway. Cold, though."]],
		[["FOREMAN", "Sixteen credits on the ledger, and an hour off Dalla's shift."],
			["BEX", "At least tuck your nose in next time. Easier to clamp."]],
	],
	# FAR: past the ring, out by the TALLOW or further
	[
		[["FOREMAN", "Do you know how far out you were? Do you? We had to go past the ring to get you."],
			["DALLA", "Half a shift's charge. Just getting to you."],
			["BEX", "I watched your dot the whole way out. Kept waiting for it to turn around."],
			["FOREMAN", "Next time we might not come."]],
		[["OLLO", "Took us so long to find you, I thought we'd be towing back a museum piece."],
			["FOREMAN", "You go out that far again, you go with a full cell and a reason. Got it?"]],
		[["DALLA", "I lost you off my scope twice out there. TWICE."],
			["BEX", "Foreman wouldn't let anyone talk for the whole run back. It was awful."],
			["FOREMAN", "Because I was writing your incident report in my head. Stay in the ring."]],
		[["DALLA", "My own reserve light was blinking by the time we cleared the pads. Don't do that to me."],
			["FOREMAN", "Half the black between here and nowhere, kid. Watch your gauge."]],
		[["BEX", "Your beacon was barely a tick on the long glass. Thought the screen had dust on it."],
			["OLLO", "Kettle's hot. Sit down before the Foreman starts up again."]],
	],
]

## With the storm set to come, the flight out to the unknown signal: the shower comes early, and the crew go from
## enjoying it to uneasy. Each is [how far out (0 at SRV-7, 1 at the derelict), callsign,
## text], said once the pilot is that far along (OddReturn).
const SHOWER_BUILDUP := [
	[0.8, "OLLO", "Hey. Saw one go by, way out past the ring. And another."],
	[0.88, "BEX", "That the shower? Bit early. Foreman, wasn't that meant to be tonight?"],
	[0.95, "FOREMAN", "It's early. Everyone keep it close. Rookie, quick look and straight home."],
]

## And inside the derelict: the shower turns deadly over a channel that weakens the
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

## The first block the pilot delivers on a day: each line once a save, quiet once spent.
const FIRST_DELIVERY := {
	Progress.Stage.DAY_1: [
		["FOREMAN", "Bay's got your first block, rookie. Good. Now do it again."],
		["DALLA", "First one down the chute. Beats my first day."],
	],
	Progress.Stage.ORDINARY: [
		["BEX", "Fresh paint's on the board. Watch your back, Dalla."],
		["FOREMAN", "Block in. Good start, kid."],
		["DALLA", "First blood to the new pad. Don't let it go to your head."],
		["OLLO", "On the board already? Coffee isn't even cold yet."],
		["BEX", "Beam's awake. First block's down."],
		["FOREMAN", "Chalk's out. That's one on your line."],
		["DALLA", "Clean drop. You're awake early."],
		["OLLO", "Alright, alright, I see you. Give an old man a minute."],
	],
	Progress.Stage.HEADING: [
		["FOREMAN", "Block in. Keep them coming, but keep them close."],
		["BEX", "Down the chute. Stay where I can see your dot today."],
		["DALLA", "One in the bay. Keep an ear on the channel."],
		["FOREMAN", "Logged. Don't stray too far for the next one."],
	],
}

## Any later delivery, each once a save (CrewChatter rate-limits them), quiet once spent.
const DELIVERY := {
	Progress.Stage.DAY_1: [
		["BEX", "Got it. That one yours, fresh paint?"],
		["DALLA", "Clean tow. Keep the nose steady and you'll live."],
		["OLLO", "Another one? Dalla, you're training a menace."],
		["FOREMAN", "Logged. Good pace for a first shift."],
		["BEX", "Straight down the beam. Didn't even rattle the hatch."],
		["DALLA", "Easy on the brake over the bay. Let the beam take the weight."],
		["OLLO", "Leave a few slabs for the rest of us, tenderfoot."],
		["FOREMAN", "Chalk's moving. Keep your cuts clean."],
	],
	Progress.Stage.ORDINARY: [
		["DALLA", "Don't get cocky. Shift's long."],
		["OLLO", "Rate you're going, tenderfoot, I'll be cutting your lunch."],
		["FOREMAN", "Steady, greenhorn. A dropped block counts for nothing."],
		["BEX", "Got it. Keep them coming."],
		["DALLA", "Clean tow. You're getting the hang of it."],
		["BEX", "Right down the throat. Barely touched the guides."],
		["FOREMAN", "Another tick on the chalk. Good haul."],
		["OLLO", "Easy, easy. I'm mid-cut out here."],
		["DALLA", "Nice square edges on that cut. Pays better when you don't chew them."],
		["BEX", "Container lamp just stepped up. Looking fuller down there."],
		["FOREMAN", "Solid block. Keep your margin on the way back out."],
		["OLLO", "You stacking them yet, or still one at a time? Either way, counts."],
		["DALLA", "Saw that approach from the field. Much smoother."],
		["BEX", "Bay's eating well today."],
		["FOREMAN", "In and counted. Next."],
	],
	Progress.Stage.HEADING: [
		["OLLO", "Sky's gone a funny colour out past the ring. Pretty, though."],
		["DALLA", "Nice one. Don't wander."],
		["BEX", "Another block. Somebody wants Ollo's spot."],
		["FOREMAN", "Counted. Keep your eyes open out there."],
		["BEX", "Down it goes. Glass up here's catching a weird glare today."],
		["DALLA", "Good drop. Don't push your cell past the margin."],
		["OLLO", "Bay's humming along. Almost makes you forget the quiet."],
		["FOREMAN", "On the board. Keep it tight."],
	],
}

## Idle talk while everyone is out on shift (CrewChatter): one exchange now and then while
## the channel is quiet, taken in a shuffled order without repeats, and quiet once spent.
## Each exchange is one or more [callsign, text] lines said in a row.
const IDLE := {
	Progress.Stage.DAY_1: [
		[["OLLO", "Anyone else's coffee taste like coolant today?"],
			["BEX", "Ollo, that's because you keep the flask by the coolant."]],
		[["FOREMAN", "Mind your angles on the big slabs. They roll."]],
		[["DALLA", "Watch your drift on the tow. Block wants to keep going when you stop."]],
		[["BEX", "Ring's thick this week. Somebody's been dumping again."]],
		[["OLLO", "Found a boot. Just the one. Don't want to think about it."]],
		[["FOREMAN", "Dead plate pays, but not much. Real scrap's where the shift is."]],
		[["DALLA", "Ollo, you're drifting into my patch."],
			["OLLO", "Your patch? Since when do you own a patch?"]],
		[["OLLO", "Rook looks bigger today. Or I'm closer. One of those."]],
		[["BEX", "Heater in the tower's clicking again."],
			["FOREMAN", "Kick the left side, not the right. Right side trips the breaker."]],
		[["DALLA", "Short burns out here. Let the ship coast, save your tank."]],
		[["OLLO", "Three slabs in one cluster. Today's my day."],
			["DALLA", "Every day's your day, Ollo. Just cut."]],
		[["BEX", "Quiet shift before a new hand gets chatty. Savouring it."]],
		[["FOREMAN", "Check your fuel on the turn home, crew. Drift's free, braking isn't."]],
		[["OLLO", "Stew's on low back in the galley. Nobody touch the lid."],
			["BEX", "Last time I lifted the lid it looked back at me."]],
	],
	Progress.Stage.ORDINARY: [
		[["BEX", "Tally check. Who's winning? Don't answer that, Ollo."],
			["OLLO", "I'm not saying anything. I'm cutting."]],
		[["OLLO", "When I win, nobody gets to complain about my stew for a week."]],
		[["FOREMAN", "Less talk, more tow. Board's wide open."]],
		[["OLLO", "Cutter's running hot again. Foreman, I'm putting in a ticket."],
			["FOREMAN", "Ollo, you've put in that ticket every day since I've known you."]],
		[["DALLA", "Clean cuts. Don't rush the last hit."]],
		[["OLLO", "My gran said those rings were roads."],
			["FOREMAN", "Your gran said a lot of things."]],
		[["BEX", "Anyone seen my good wrench? The one with the tape."],
			["OLLO", "Dalla's got it. Dalla's always got it."]],
		[["DALLA", "Found half a bulkhead with the yard stamp still legible. Forty years old if it's a day."],
			["BEX", "Older than my chair up here, maybe. Barely."]],
		[["BEX", "I can see all three of your jets from the glass. Pretty, when nobody's bumping the paint."]],
		[["FOREMAN", "Solar's running ninety-four percent. Good clear light off Rook."]],
		[["OLLO", "Tried putting dried chillies in the pot this morning. Fair warning."],
			["DALLA", "If the med bay fills up tonight, we know who to bill."]],
		[["DALLA", "Funny how quiet a hull gets once you cut the thrusters. Just the frame ticking."]],
		[["BEX", "Arm hydraulics are cold. Nobody's brought me anything big all week."],
			["FOREMAN", "Scrap pays the bills, Bex. Big pieces don't pay rent."]],
		[["OLLO", "Thought I pinged a huge slab. Turned out to be Dalla."],
			["DALLA", "Flatterer."]],
		[["FOREMAN", "Found another pencil behind the board. That makes six."],
			["BEX", "And two behind your ears. I can almost see them from the tower."]],
		[["OLLO", "You ever count how many rivets go into one cargo rib?"],
			["DALLA", "No, because I have hobbies. Sleep, mostly."]],
		[["BEX", "Mug's empty, ladder's long. Might just live on steam till roll call."]],
		[["DALLA", "Watch the dark pieces near Rook's shadow. Lamps don't catch them till you're close."]],
		[["OLLO", "Port side thruster's got a whistle to it. Kind of musical."],
			["FOREMAN", "Musical means carbon in the nozzle. Blow it out on the pad."]],
		[["BEX", "Sun just cleared Rook's limb. Whole ring lit up like brass."],
			["OLLO", "Best five minutes of the shift."]],
	],
	Progress.Stage.HEADING: [
		[["OLLO", "Quiet out here today. Nice."]],
		[["BEX", "Sky's doing something funny out there. Anyone else seeing that?"],
			["FOREMAN", "Keep your eyes on the arm, Bex."]],
		[["DALLA", "Don't love the light today. Can't say why."]],
		[["OLLO", "Sweep's throwing ghosts off the deep band. Dust, maybe."],
			["FOREMAN", "Log it if it holds still. Ignore it if it drifts."]],
		[["BEX", "Long-range glass keeps fuzzing at the edge. Wiped it twice; it's not the glass."]],
		[["FOREMAN", "Keep your channels clear and your cells above the quarter mark today."]],
		[["DALLA", "Ring feels thin on this side. Everything's drifted wide."]],
		[["OLLO", "Even the stove took forever to catch this morning. Strange sort of day."],
			["BEX", "Blaming the sky for your porridge now, Ollo?"]],
		[["BEX", "Static on the high band. Like gravel on a tin roof."]],
		[["FOREMAN", "Nobody pushes reserve today. You hit the line, you bring it home."]],
	],
}

## What each crew member says back when the pilot's Sweep washes over their ship (CrewShip),
## each once a save, quiet once spent. Dalla answers through her own lesson too, so hers fit
## any point of the shift.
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
		"Reading five-by-five. Save the juice for the rocks.",
		"Yep, still Dalla. Still not scrap.",
		"My scope's green from edge to edge now. Thanks for that.",
		"Good strong ring on that dish of yours.",
		"Careful, you'll rattle Bex's wrench out of my locker.",
		"I'm right where you left me. Try the dark patches.",
		"Alright, dish works. We're all very proud.",
	],
	"OLLO": [
		"Whoa. Felt that one in my teeth.",
		"Ollo, present. You doing roll call now?",
		"Easy, tenderfoot. I might ping back.",
		"Spilled two drops of coffee. Going on your tab.",
		"Big ring! Nearly rattled my stack loose.",
		"Here, cutting, minding my business.",
		"Careful, I don't pay out if you cut me.",
		"Dish sounds crisp today. Must've warmed up nice.",
		"Yep, that's me. Three blocks high and slow on the turns.",
		"Whole cockpit hummed on that one. Do C-sharp next.",
		"I'm on your scope, tenderfoot, promise.",
		"Save the sweep for the slabs. I shine plenty on my own.",
	],
}

## Roll call, opened by the Foreman as the crew come in.
const ROLL_CALL_OPEN := {
	Progress.Stage.DAY_1: [["FOREMAN", "That's the shift. Bring it in. Roll call."]],
	Progress.Stage.ORDINARY: [
		["FOREMAN", "Shift's done. Everyone home. Roll call."],
		["FOREMAN", "That's the shift. Everyone in. Roll call."],
	],
	Progress.Stage.HEADING: [["FOREMAN", "That's the shift. Everyone in. Roll call."]],
}

## Each check-in, per callsign: name, pad (or post, for Bex, who works
## the arm), home.
const CHECK_IN := {
	Progress.Stage.DAY_1: [{
		"DALLA": "Dalla. Galley pad. Home.",
		"BEX": "Bex. Tower. Arm's stowed, and I'm starving.",
		"OLLO": "Ollo. Med bay pad. Home.",
	}],
	Progress.Stage.HEADING: [{
		"DALLA": "Dalla. Galley pad. Home.",
		"BEX": "Bex. Tower. Arm's stowed.",
		"OLLO": "Ollo. Med bay pad. Home.",
	}],
	Progress.Stage.ORDINARY: [
		{
			"DALLA": "Dalla. Galley pad. Home.",
			"BEX": "Bex. Tower. Arm's stowed. Somebody owes me dinner.",
			"OLLO": "Ollo. Med bay pad. Home, and sore.",
		},
		{
			"DALLA": "Dalla. Galley pad. Home.",
			"BEX": "Bex. Tower. Arm's stowed.",
			"OLLO": "Ollo. Med bay pad. Home.",
		},
	],
}

## The Foreman's own check-in, which leads into the tally.
const TALLY_INTRO := "Foreman. All home. Blocks in the bay:"
## How the Foreman names each one in the tally ("Dalla 6").
const TALLY_NAMES := {"DALLA": "Dalla", "OLLO": "Ollo", "NEW HAND": "New hand"}

## After the tally, by how the pilot did (RollCall.verdict): a pool each, one a night in turn.
const VERDICT := {
	"day1_none": [[["FOREMAN", "Nothing in from you yet, rookie. First day. Tomorrow you tow."]]],
	"day1_last": [[
		["FOREMAN", "Bottom of the board, but you brought it home. That's a first day done."],
		["DALLA", "They kept up. Mostly."],
	]],
	"second": [
		[
			["FOREMAN", "Rookie takes second. Dalla, you hearing this?"],
			["DALLA", "I heard. Enjoy it while it lasts."],
		],
		[
			["FOREMAN", "New hand beats Dalla tonight. Somebody write that down."],
			["BEX", "Already did. In ink."],
		],
	],
	"short": [
		[["FOREMAN", "Ollo takes it. He knows all the tricks. Watch him, rookie."]],
		[["FOREMAN", "Steady shift, kid. Same again tomorrow."]],
	],
	"none": [
		[
			["FOREMAN", "Nothing from you today, kid. Ollo takes it again."],
			["OLLO", "Again."],
		],
		[["FOREMAN", "Quiet one from you, kid. The board'll still be there tomorrow."]],
	],
	"signal_waiting": [[
		["FOREMAN", "That signal's still sitting out toward Veld, kid. Go have a look tomorrow."],
	]],
	"stone_out": [[
		["FOREMAN", "So that signal was a dead hauler, and you pulled something out of her. It'll keep. Get some sleep, kid."],
	]],
	"tallow_done": [[
		["FOREMAN", "And the kid went and had a look at that signal. Good work. Get some sleep."],
	]],
}

## The forecast that ends roll call: the shower is coming (FORECAST), or it is the last night
## before it (FORECAST_NEAR). Neither says how many days: the pilot's jobs set the pace.
const FORECAST := ["FOREMAN", "Sweep's got a meteor shower heading our way. Nothing to fret. Sleep."]
const FORECAST_NEAR := ["FOREMAN", "That shower's getting close. Stay near home. Sleep."]

## MOSS's carrier is due in tomorrow (MossCarrier.in_on): said at the end of roll call before
## the forecast, or on its own before the dark on a night with no roll call (RollCall). The
## night before his first visit gets CARRIER_DUE_FIRST, every one after CARRIER_DUE.
const CARRIER_DUE_FIRST := [
	["FOREMAN", "Moss is due in tomorrow. Old hauler, trades out of that tug of his. Parks up over the pads."],
	["BEX", "Bet he's still got the plants."],
]
const CARRIER_DUE := [
	["FOREMAN", "Moss's hauler is due in tomorrow. Have something worth his while in the bay."],
]
## MOSS hailing the pilot the first time they come near his carrier on a visit
## (MossCarrier.hello): one per time they meet, the last from then on.
const MOSS_HELLO: Array[String] = [
	"There's the new hand. Come aboard, I've kept the kettle on.",
	"Back again. Kettle's on. Mind the vines by the hatch.",
	"Still flying, good. Come in out of the cold a while.",
]
## MOSS greeting the pilot aboard (TraderPage), after the scene: two lines per time
## they meet (Progress.MOSS_MET), the last pair from then on.
const MOSS_TRADER_GREETING: Array[Array] = [
	["Thought I'd see you.", "Grab hold of anything that isn't growing."],
	["Mind the drip, I've just watered.", "Have a look. No hurry."],
	["Good to see you in one piece.", "Pods are full. Take your time."],
]
## MOSS turning down a buy on his stock screen (TraderStock.refusal). SHORT takes how many
## credits the pilot is short.
const MOSS_SHORT := "You're %d short."
const MOSS_OWNED := "You've got that one already."
const MOSS_CLOSED := "Trade's done from the berth. Come aboard."
const MOSS_NO_SUCH := "Don't carry that, sorry."
## A second case of beer on one visit: he only ever has the one.
const MOSS_BEER_GONE := "That was the last case. Next run."
## The crew on the channel as a case of beer comes back off MOSS's carrier (TraderStock.
## crew_answer): one per case, in turn, quiet once spent. [callsign, text].
const BEER_CREW := [
	["BEX", "Is that a case? Tell me that's a case."],
	["OLLO", "Warm, isn't it. Moss's always is. Still counts."],
	["DALLA", "Galley fridge, not the med bay fridge. I'm not saying it twice."],
	["FOREMAN", "Not before the tally. After the tally, I didn't see a thing."],
	["BEX", "Moss beer. Tastes like his tug smells. Love it."],
	["OLLO", "Put two behind the soup tins so Bex doesn't drink the lot."],
	["DALLA", "New hand knows how to make friends on a freighter."],
	["BEX", "Tin's dented on half of these. Means they're vintage."],
	["FOREMAN", "Leave one on the bridge console and we'll call your docking fee square."],
	["OLLO", "Cold by roll call if we strap the case against the hull."],
]
## The first bottle of mouthwash off MOSS's carrier, on the channel (TraderStock.crew_answer).
const MOUTHWASH_CREW := ["BEX", "Why does a plant man have a pod full of mouthwash? No, don't ask him."]
