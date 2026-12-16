class_name Records

## The Records in the Log, as data: People, Ships and Celestial Bodies, each a short paragraph
## in the pilot's own words. Author one here; RecordsTab only lists and draws them.
##
## A Record is listed only once it is earned (is_earned), with no row and no count for the
## rest. One with a `storm` line gains it after the storm, as the pilot finds home.
##
## `key` is what earns it: a crew callsign, a ship's key below, or a Body's
## Planet.save_key(). A Body with `moon_of` sits indented under that Body once both are listed.

const PEOPLE := "PEOPLE"
const SHIPS := "SHIPS"
const BODIES := "CELESTIAL BODIES"
const SECTIONS: Array[String] = [PEOPLE, SHIPS, BODIES]

const HOME_SHIP := "srv7"
const OWN_SHIP := "scrapper"
const CARRIER := "tallow"
const HAULER := "callow"
const HAULER_STORES := "callow_stores"
const LINER := "mallow"

const ALL: Array[Dictionary] = [
	{"section": PEOPLE, "key": "FOREMAN", "title": "THE FOREMAN", "sub": "Runs the shift from the bridge",
		"text": "Never flies, never sleeps, and knows where every one of us is to the metre. Calls me rookie on a good day and kid on a bad one. Says he hates the ribbing on the channel. Has never once switched it off.",
		"storm": "His was the last voice. All hands, brace."},
	{"section": PEOPLE, "key": "DALLA", "title": "DALLA", "sub": "Cutter, galley pad",
		"text": "Eleven years on the haul and still slows down to look at Rook. Cuts clean, tows straight, keeps other people's wrenches. She taught me the work by doing it once and waiting. Second to Ollo on the tally most nights and says nothing about it, loudly.",
		"storm": "She told me to stay out there. I did."},
	{"section": PEOPLE, "key": "BEX", "title": "BEX", "sub": "Arm operator, the tower",
		"text": "Works the dorsal arm like it grew there. Can set a forty-tonne block in its can without waking the galley. Always hungry, always listening, usually first with the joke. Doesn't trust anything that hums.",
		"storm": "The tower went first."},
	{"section": PEOPLE, "key": "OLLO", "title": "OLLO", "sub": "Cutter, med bay pad",
		"text": "Tops the tally every night, knows all the tricks, and still does the cooking. The stew is famous in a small area. Files the same ticket about the same hot cutter every day, and would miss it if they fixed it. Once found a single boot in the ring and still brings it up.",
		"storm": "There is a pot still clamped to the galley stove."},
	{"section": PEOPLE, "key": "MOSS", "title": "MOSS", "sub": "Trader, calls in over the pads",
		"text": "Hauls freight in a little tug with three pods on a cable, and the last pod is all glass and green. Older than the Foreman and calls him son. Trades what he hauls, waters what he grows, and keeps the kettle on for whoever docks."},
	{"section": PEOPLE, "key": Names.GUIDE, "title": Names.GUIDE_SHOWN, "sub": "Found aboard a dead ship",
		"text": "No name, no plate, no number I can read. Talks in tones and draws its words in a script nobody taught me. I know when it is glad and when it is scared. That has been enough so far."},

	{"section": SHIPS, "key": HOME_SHIP, "title": Names.STATION_FULL, "sub": "Salvage and recovery vessel",
		"text": "Home. A long, ugly, patched-up ship parked where the junk is. The galley is warm, the bunks are not, and the V in the name is how the painter did it. Everything aboard has been fixed at least twice by somebody who swore at it.",
		"storm": "Nobody left to swear at it but me. Still home."},
	{"section": SHIPS, "key": OWN_SHIP, "title": "DEBA MK 5", "sub": "My ship, bunks pad",
		"text": "One seat, one cutter, one clamp on the nose. Named for a kitchen knife, the heavy kind, for taking things apart at the joint. Older than me. The crew call it fresh paint too, though it has had none in years. It pulls a little to the left when it is tired, and so do I."},
	{"section": SHIPS, "key": CARRIER, "title": "MV TALLOW", "sub": "Bulk carrier, adrift short of Veld",
		"text": "The Horseshoe lit up and they sent their tow through it. Then somebody cut a piece off to take home, and it went dark with the tow on the other side. They handed their containers to a hauler, shut off the lights to save the logs, and waited. That was forty years ago."},
	{"section": SHIPS, "key": HAULER, "title": "CALLOW", "sub": "Hauler, down on Veld",
		"text": "She stopped for the Tallow when she could have kept going. Took on the cargo, turned for Veld, and was never heard from again. She lies in two halves on the ice. The running lights never got switched off. They just ran out."},
	{"section": SHIPS, "key": HAULER_STORES, "title": Names.HAULER_STORES, "sub": "Seed drawer, adrift over Veld",
		"text": "One drawer out of the Callow's number three stores. Seed stock, for the first gardens of a colony that never got it. Every cell has a label, done by hand: barley, beans, thyme, something called sweet william. Whoever wrote them pressed hard, so they would last the trip. They have lasted a good deal longer."},

	{"section": SHIPS, "key": LINER, "title": "MALLOW", "sub": "Passenger ship, lost",
		"text": "She carried people out to the colonies, and somebody thought they should have a window. No wreck, no log, nobody listed missing. Just the one room, in three pieces."},

	{"section": BODIES, "key": "Sun", "title": "SUN", "sub": "Star",
		"text": "Cutters call it the boss. It is always there, always watching, and will take the paint off you for getting familiar. The best view of it is a closed shutter."},
	{"section": BODIES, "key": "Sun/TERRA-0", "title": "TERRA-0", "sub": "Temperate world",
		"text": "Green, soft and a long way off. Everybody on the crew claims to have family there. Ask for the address and the subject changes."},
	{"section": BODIES, "key": "Sun/Roke", "title": "ROKE", "sub": "Barren world",
		"text": "Flat and brown as a swept floor. Old charts list three mines here, and none of them agree on where. Crews use it to teach new pilots what nothing looks like."},
	{"section": BODIES, "key": "Roke/Cairn", "title": "CAIRN", "sub": "Moon of Roke", "moon_of": "Sun/Roke",
		"text": "Somebody stacked rocks on the high ground, one pile for each of a crew that did not come back. Pilots still add a stone. Nobody remembers which crew it was for."},
	{"section": BODIES, "key": "Sun/Sonder", "title": "SONDER", "sub": "Gas giant",
		"text": "Big enough to have its own weather and its own superstitions. Haulers go quiet when they pass it. They say if you listen on a dead channel you can hear traffic from ships that are not there."},
	{"section": BODIES, "key": "Sonder/Char", "title": "CHAR", "sub": "Moon of Sonder", "moon_of": "Sun/Sonder",
		"text": "Dark from end to end, like the inside of a kettle. It is not burnt. Nobody can say what it is, and samples keep turning your gloves grey."},
	{"section": BODIES, "key": "Sun/Crom", "title": "CROM", "sub": "Rocky world",
		"text": "Old, heavy and bad tempered. It has bent more landing gear than any other world out here. Scrappers swear by it, mostly on the way down."},
	{"section": BODIES, "key": "Crom/Dross", "title": "DROSS", "sub": "Moon of Crom", "moon_of": "Sun/Crom",
		"text": "Where Crom throws what it does not want. Good for a spare hull plate, if you do not ask whose it was."},
	{"section": BODIES, "key": "Crom/Barrow", "title": "BARROW", "sub": "Moon of Crom", "moon_of": "Sun/Crom",
		"text": "Round, quiet and the shape of a grave. Crews used to bury their logs here rather than carry them home. Some of them are still warm on the sonar."},
	{"section": BODIES, "key": "Sun/Veld", "title": "VELD", "sub": "Ice world",
		"text": "Rust-coloured and frozen through, with a wind that never once stops to breathe. It keeps what lands on it. Come down on Veld and you stay exactly how you were, for anyone who cares to look."},
	{"section": BODIES, "key": "Veld/Rook", "title": "ROOK", "sub": "Moon of Veld", "moon_of": "Sun/Veld",
		"text": "Desolate, barren, cold enough to crack a hull. It is also the best view on the haul, with all that junk in the ring hanging there catching light. Dalla says mind the ground."},
]


## The Records the player holds, in ALL's order.
static func earned(gs: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if gs == null:
		return out
	for record in ALL:
		if is_earned(record, gs):
			out.append(record)
	return out


static func is_earned(record: Dictionary, gs: GameState) -> bool:
	var p := gs.progress
	match record["key"]:
		HOME_SHIP, OWN_SHIP:
			return true
		CARRIER:  # what the Record tells is in her computer
			return p.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)
		HAULER:  # seen, and her name known: that is in the carrier's NAV LOG
			return p.count(Progress.IDENTIFIED_WRECKS) > 0 \
				and p.holds(Progress.READ_COMPUTERS, BigDerelict.FIRST)
		HAULER_STORES:  # had on the nose
			return p.flagged(Progress.SEEDS_FOUND)
		LINER:  # her whole observation deck up on SRV-7
			return p.count(Progress.GLOBE_PARTS_UP) >= GlobeParts.ALL.size()
		Names.GUIDE:
			return p.holds(Progress.MET_AUTOMATONS, Names.GUIDE)
		MossCarrier.CALLSIGN:  # only heard on his visits: the storm doesn't stand in for him
			return p.holds(Progress.MET_CREW, MossCarrier.CALLSIGN) or gs.ship_log.has_comm_from(MossCarrier.CALLSIGN)
	if record["section"] == BODIES:
		return p.holds(Progress.VISITED_BODIES, record["key"])
	# A save from before MET_CREW was kept: the storm came after the whole crew was met, and
	# until then the log holds what they said.
	return p.holds(Progress.MET_CREW, record["key"]) or p.flagged(Progress.STORM_HIT) \
		or gs.ship_log.has_comm_from(record["key"])


## What the Record reads now: its paragraph, its storm line once the pilot is home to the
## wreck, and the robot's later Notes as Modules come online (NPCData.notes_at). The first
## Note is the paragraph's job.
static func paragraphs(record: Dictionary, gs: GameState) -> Array[String]:
	var out: Array[String] = [record["text"]]
	if has_storm_line(record, gs):
		out.append(record["storm"])
	if gs and record["key"] == Names.GUIDE:
		for note in Automatons.GUIDE.notes_at(gs.titan_influence()).slice(1):
			out.append(note.replace("\n", " "))
	return out


static func has_storm_line(record: Dictionary, gs: GameState) -> bool:
	return gs != null and record.has("storm") and gs.progress.flagged(Progress.STORM_HIT) \
		and not gs.progress.in_prologue()
