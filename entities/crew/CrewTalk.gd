extends RefCounted
class_name CrewTalk

const PER_DAY := 2

const ARRIVE_FIRST: Array = [
	["", "The clamps bite. The airlock cycles, and it smells like it always does: machine oil, old coffee, whatever Ollo has on the stove."],
	["", "The corridor runs the length of the ship. Bridge at one end, galley in the middle, a ladder going up to the tower."],
]
const ARRIVE_AGAIN: Array = [["", "The airlock cycles."]]
const ARRIVE_EMPTY: Array = [
	["", "The airlock cycles. The corridor lights come up one section at a time. Nobody is standing in any of them."],
]
const ARRIVE_NOBODY: Array = [["", "The airlock cycles. Nobody answers."]]

const DAYS: Array[Dictionary] = [
	{"chats": 1, "arrive": "The airlock cycles. Somebody has left the corridor lights on again."},
	{"chats": 2, "arrive": "The airlock cycles. You can hear an argument about soup, and who is losing it."},
	{"chats": 1, "arrive": "The airlock cycles. The corridor smells of burnt coffee and nobody is owning up."},
	{"chats": 0, "arrive": "The airlock cycles. It's quiet. Everyone has their head down."},
	{"chats": 1, "arrive": "The airlock cycles. There's music coming from somewhere. It stops when the door shuts."},
	{"chats": 2, "arrive": "The airlock cycles. Every hatch on the corridor is open, to let the heat out."},
]

const STORY := {
	"story_job": {"who": "FOREMAN", "place": "BRIDGE", "text": "Ask the Foreman about the job", "lines": [
		["", "The bridge. Rook fills half the long front window, and the tally board takes up most of the back wall."],
		["", "The Foreman is chalking up numbers and doesn't turn round."],
		["FOREMAN", "It's something I want looked at. Far enough out that you won't get home on the *cell* you've got."],
		["FOREMAN", "Moss sells a *bigger one*. Get that, then we'll talk."],
	]},
	"story_cell": {"who": "FOREMAN", "place": "BRIDGE", "text": "Tell the Foreman you got the cell", "lines": [
		["", "The bridge. Every screen is turned down low except the one with the crew's dots on it."],
		["FOREMAN", "I saw. Get some sleep. You'll have the *heading* in the morning."],
	]},
	"story_signal": {"who": "FOREMAN", "place": "BRIDGE", "text": "Ask the Foreman about the signal", "lines": [
		["", "The bridge. There's a paper chart taped over the good screen, with a pencil ring drawn on it, out toward Veld."],
		["FOREMAN", "If I knew what it was, I wouldn't be sending you."],
		["FOREMAN", "Out toward *Veld*, past the *Horseshoe*. Take Dalla. Don't be a hero."],
	]},
	"story_stone": {"who": "BEX", "place": "TOWER", "text": "Ask Bex what that thing is", "lines": [
		["", "The tower. Glass on every side, and the cargo arm folded up outside with its claw tucked in."],
		["", "Bex has a pencil drawing of the Horseshoe taped over the console, and she's already pointing at it."],
		["BEX", "Same lines. It's a *piece of it*. It has to be."],
		["BEX", "*Put it back in.* I want to see what happens. Don't tell the Foreman I said that."],
	]},
	"story_fitted": {"who": "BEX", "place": "TOWER", "text": "Tell Bex it went right in", "lines": [
		["", "The tower. The heater's off, and the long-range screen is turned up as bright as it goes."],
		["BEX", "I know! I was watching! Well, I was watching your dot."],
		["BEX", "It's still got *holes* in it. You saw that, right?"],
	]},
}

const CHATS: Array[Dictionary] = [
	{"id": "pot", "who": "OLLO", "place": "GALLEY", "text": "See what Ollo's cooking", "lines": [
		["", "The galley. One long table bolted to the floor, and steam running down the walls."],
		["", "Ollo is stirring a pot that's too big for the stove."],
		["OLLO", "It's stew."],
		["", "You wait."],
		["OLLO", "It's mostly stew."],
	]},
	{"id": "arm", "who": "BEX", "place": "TOWER", "text": "Climb up to Bex in the tower", "lines": [
		["", "The tower. A ladder, a hatch, and a glass box at the top with room for one chair and a heater."],
		["", "Bex has her feet up on the arm's console and both hands around a mug."],
		["BEX", "Scrap goes down the beam. Doesn't need the arm, doesn't need me. I've had this mug going since breakfast."],
		["BEX", "It's not all scrap out there, though. Big pieces, off old ships. You find one, *bring it to me*."],
	]},
	{"id": "rook", "who": "DALLA", "place": "GALLEY", "text": "Sit down with Dalla in the galley", "lines": [
		["", "The galley, between meals. The fans are off, and you can hear the hull tick as it cools."],
		["", "Dalla is eating standing up, flight jacket still on."],
		["DALLA", "Eleven years. Came out for the money. Still looking for it."],
	]},
	{"id": "run", "who": "FOREMAN", "place": "BRIDGE", "text": "Stop by the bridge", "lines": [
		["", "The bridge. It's the tidiest room on the ship, and the coldest."],
		["", "The Foreman has a pencil behind each ear and is looking for a pencil."],
		["FOREMAN", "Nineteen years I've run this place. Came out for two."],
	]},
	{"id": "wrench", "who": "BEX", "place": "TOWER", "text": "Help Bex look for her wrench", "lines": [
		["", "The tower. Every drawer is open, and most of what was in them is on the floor."],
		["BEX", "Tape on the handle, my name on the tape. Dalla says she's never seen it."],
		["BEX", "She was holding it when she said that."],
	]},
	{"id": "boot", "who": "OLLO", "place": "GALLEY", "text": "Ask Ollo about the boot", "lines": [
		["", "The galley. The shelves are strapped in tight: tins, rice, spare fuses, one boot."],
		["", "Ollo sees you looking at it."],
		["OLLO", "I'm hanging on to it. In case the other one turns up."],
	]},
	{"id": "slow", "who": "DALLA", "place": "GALLEY", "text": "Grab a bite with Dalla", "lines": [
		["", "The galley. Somebody has wiped the table down, but only at one end."],
		["", "Dalla is at the clean end. There's a wrench by her bowl, with tape on the handle. She moves her elbow over it."],
		["DALLA", "Slow down near home. Nobody wrecks out in the field. They wreck right here, thinking about dinner."],
	]},
	{"id": "moss", "who": "FOREMAN", "place": "BRIDGE", "text": "Ask the Foreman about Moss", "after_moss": true, "lines": [
		["", "The bridge. There's an empty beer can on the console, lined up square with the edge."],
		["FOREMAN", "Moss parks where he likes, he charges what he likes, and his beer's warm."],
		["", "He thinks about it."],
		["FOREMAN", "It's good beer."],
	]},
]

const GALLEY := {"id": "galley", "who": "", "place": "GALLEY", "text": "Look in the galley", "lines": [
	["", "The galley. The fans are still running."],
	["", "Four bowls in the rack. The pot is still on the stove."],
	["", "You wash it."],
]}

const NOT_TIRED: Array = [
	["", "You lie down, then get up again. The battery's full. There's a whole shift left in it."],
]

const SHIP := "See to the ship"
const OUT := "Head back out"
const REST := "Turn in for the night"

const ABOARD := "aboard"


static func crewed(progress: Progress) -> bool:
	return progress != null and progress.in_prologue() and not progress.flagged(Progress.STORM_HIT)


static func moments(progress: Progress, day: int, is_in: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if progress == null:
		return out
	if not crewed(progress):
		if not was_heard(progress, GALLEY["id"]):
			out.append(GALLEY)
		return out
	var today := _on_day(progress, Progress.CREW_HEARD, day).filter(func(id: String) -> bool: return id != ABOARD)
	var met := today.map(func(id: String) -> String: return _moment(id).get("who", ""))
	var room := PER_DAY - today.size()
	var story := story_id(progress)
	if room > 0 and story != "" and not was_heard(progress, story) and not STORY[story]["who"] in met:
		out.append(_moment(story))
		met.append(STORY[story]["who"])
		room -= 1
	if room > 0 and MechBay.is_open(progress, day):
		out.append(MechBay.moment(progress))
		room -= 1
	var chats_today := today.filter(func(id: String) -> bool: return not STORY.has(id) and id != MechBay.ID).size()
	room = mini(room, int(_day(day)["chats"]) - chats_today)
	for c in _line_up(progress, day):
		if room <= 0:
			break
		if c["who"] in met or was_heard(progress, c["id"]) or not is_in.call(c["who"]):
			continue
		if c.get("after_moss", false) and day < MossCarrier.FIRST_DAY:
			continue
		out.append(c)
		met.append(c["who"])
		room -= 1
	return out


static func story_id(progress: Progress) -> String:
	var fitted := progress.list(Progress.FITTED_STONES)
	if str(GateChunks.STONE_1) in fitted:
		return "story_fitted" if fitted.size() < GateChunks.COUNT else ""
	if Mornings.is_stone_fitted(progress):
		return ""
	if progress.count(Progress.ARTIFACT_OUT) > 0:
		return "story_stone"
	if progress.flagged(Progress.SIGNAL_FOUND):
		return "story_signal"
	if not progress.flagged(Progress.JOB_TOLD):
		return ""
	if not Gear.owns(progress, Gear.CELL):
		return "story_job"
	return "story_cell" if progress.stage() != Progress.Stage.HEADING else ""


static func arrive(progress: Progress, day: int) -> Array:
	if progress == null:
		return ARRIVE_NOBODY
	var first := not was_heard(progress, ABOARD)
	if not progress.mark(Progress.CREW_HEARD, _key(ABOARD, day)):
		return ARRIVE_AGAIN
	if not crewed(progress):
		return ARRIVE_EMPTY
	return ARRIVE_FIRST if first else [["", _day(day)["arrive"]]]


static func hear(progress: Progress, day: int, id: String) -> void:
	progress.mark(Progress.CREW_HEARD, _key(id, day))


static func note_offered(progress: Progress, day: int, shown: Array[Dictionary]) -> void:
	for m in shown:
		if not STORY.has(m["id"]) and not m["id"] in [GALLEY["id"], MechBay.ID]:
			progress.mark(Progress.CREW_OFFERED, _key(m["id"], day))


static func was_heard(progress: Progress, id: String) -> bool:
	for key in progress.list(Progress.CREW_HEARD):
		if key.get_slice("@", 0) == id:
			return true
	return false


static func _line_up(progress: Progress, day: int) -> Array[Dictionary]:
	var last := {}
	for key in progress.list(Progress.CREW_OFFERED):
		var id := key.get_slice("@", 0)
		last[id] = maxi(last.get(id, 0), key.get_slice("@", 1).to_int())
	var out: Array[Dictionary] = []
	for c in CHATS:
		out.append(c.merged({"at": out.size(), "rank": -1 if last.get(c["id"], 0) == day else last.get(c["id"], 0)}))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["rank"] < b["rank"] if a["rank"] != b["rank"] else a["at"] < b["at"])
	return out


static func _on_day(progress: Progress, kind: String, day: int) -> Array:
	var out := []
	for key in progress.list(kind):
		if key.get_slice("@", 1).to_int() == day:
			out.append(key.get_slice("@", 0))
	return out


static func _moment(id: String) -> Dictionary:
	if STORY.has(id):
		return STORY[id].merged({"id": id})
	for c in CHATS:
		if c["id"] == id:
			return c
	return {}


static func _day(day: int) -> Dictionary:
	return DAYS[posmod(day - Calendar.FIRST_DAY, DAYS.size())]


static func _key(id: String, day: int) -> String:
	return "%s@%d" % [id, day]
