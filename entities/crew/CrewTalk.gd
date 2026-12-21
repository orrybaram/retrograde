extends RefCounted
class_name CrewTalk

const PER_DAY := 2

const ARRIVE_FIRST: Array = [
	["", &"TALK_ARRIVE_FIRST_1"],
	["", &"TALK_ARRIVE_FIRST_2"],
]
const ARRIVE_AGAIN: Array = [["", &"TALK_ARRIVE_AGAIN"]]
const ARRIVE_EMPTY: Array = [
	["", &"TALK_ARRIVE_EMPTY"],
]
const ARRIVE_NOBODY: Array = [["", &"TALK_ARRIVE_NOBODY"]]

const DAYS: Array[Dictionary] = [
	{"chats": 1, "arrive": &"TALK_DAYS_1_ARRIVE"},
	{"chats": 2, "arrive": &"TALK_DAYS_2_ARRIVE"},
	{"chats": 1, "arrive": &"TALK_DAYS_3_ARRIVE"},
	{"chats": 0, "arrive": &"TALK_DAYS_4_ARRIVE"},
	{"chats": 1, "arrive": &"TALK_DAYS_5_ARRIVE"},
	{"chats": 2, "arrive": &"TALK_DAYS_6_ARRIVE"},
]

const STORY := {
	"story_job": {"who": "FOREMAN", "place": &"TALK_PLACE_BRIDGE", "text": &"TALK_STORY_JOB_TEXT", "lines": [
		["", &"TALK_STORY_JOB_1"],
		["", &"TALK_STORY_JOB_2"],
		["FOREMAN", &"TALK_STORY_JOB_3"],
		["FOREMAN", &"TALK_STORY_JOB_4"],
	]},
	"story_cell": {"who": "FOREMAN", "place": &"TALK_PLACE_BRIDGE", "text": &"TALK_STORY_CELL_TEXT", "lines": [
		["", &"TALK_STORY_CELL_1"],
		["FOREMAN", &"TALK_STORY_CELL_2"],
	]},
	"story_signal": {"who": "FOREMAN", "place": &"TALK_PLACE_BRIDGE", "text": &"TALK_STORY_SIGNAL_TEXT", "lines": [
		["", &"TALK_STORY_SIGNAL_1"],
		["FOREMAN", &"TALK_STORY_SIGNAL_2"],
		["FOREMAN", &"TALK_STORY_SIGNAL_3"],
	]},
	"story_stone": {"who": "KIT", "place": &"TALK_PLACE_TOWER", "text": &"TALK_STORY_STONE_TEXT", "lines": [
		["", &"TALK_STORY_STONE_1"],
		["", &"TALK_STORY_STONE_2"],
		["KIT", &"TALK_STORY_STONE_3"],
		["KIT", &"TALK_STORY_STONE_4"],
	]},
	"story_fitted": {"who": "KIT", "place": &"TALK_PLACE_TOWER", "text": &"TALK_STORY_FITTED_TEXT", "lines": [
		["", &"TALK_STORY_FITTED_1"],
		["", &"TALK_STORY_FITTED_2"],
		["KIT", &"TALK_STORY_FITTED_3"],
		["KIT", &"TALK_STORY_FITTED_4"],
	]},
}

const CHATS: Array[Dictionary] = [
	{"id": "pot", "who": "OLLO", "place": &"TALK_PLACE_GALLEY", "text": &"TALK_CHATS_POT_TEXT", "lines": [
		["", &"TALK_CHATS_POT_1"],
		["", &"TALK_CHATS_POT_2"],
		["OLLO", &"TALK_CHATS_POT_3"],
		["", &"TALK_CHATS_POT_4"],
		["OLLO", &"TALK_CHATS_POT_5"],
	]},
	{"id": "arm", "who": "KIT", "place": &"TALK_PLACE_TOWER", "text": &"TALK_CHATS_ARM_TEXT", "lines": [
		["", &"TALK_CHATS_ARM_1"],
		["", &"TALK_CHATS_ARM_2"],
		["KIT", &"TALK_CHATS_ARM_3"],
		["KIT", &"TALK_CHATS_ARM_4"],
	]},
	{"id": "rook", "who": "DALLA", "place": &"TALK_PLACE_GALLEY", "text": &"TALK_CHATS_ROOK_TEXT", "lines": [
		["", &"TALK_CHATS_ROOK_1"],
		["", &"TALK_CHATS_ROOK_2"],
		["DALLA", &"TALK_CHATS_ROOK_3"],
	]},
	{"id": "run", "who": "FOREMAN", "place": &"TALK_PLACE_BRIDGE", "text": &"TALK_CHATS_RUN_TEXT", "lines": [
		["", &"TALK_CHATS_RUN_1"],
		["", &"TALK_CHATS_RUN_2"],
		["FOREMAN", &"TALK_CHATS_RUN_3"],
	]},
	{"id": "wrench", "who": "KIT", "place": &"TALK_PLACE_TOWER", "text": &"TALK_CHATS_WRENCH_TEXT", "lines": [
		["", &"TALK_CHATS_WRENCH_1"],
		["KIT", &"TALK_CHATS_WRENCH_2"],
		["KIT", &"TALK_CHATS_WRENCH_3"],
	]},
	{"id": "boot", "who": "OLLO", "place": &"TALK_PLACE_GALLEY", "text": &"TALK_CHATS_BOOT_TEXT", "lines": [
		["", &"TALK_CHATS_BOOT_1"],
		["", &"TALK_CHATS_BOOT_2"],
		["OLLO", &"TALK_CHATS_BOOT_3"],
	]},
	{"id": "slow", "who": "DALLA", "place": &"TALK_PLACE_GALLEY", "text": &"TALK_CHATS_SLOW_TEXT", "lines": [
		["", &"TALK_CHATS_SLOW_1"],
		["", &"TALK_CHATS_SLOW_2"],
		["DALLA", &"TALK_CHATS_SLOW_3"],
	]},
	{"id": "moss", "who": "FOREMAN", "place": &"TALK_PLACE_BRIDGE", "text": &"TALK_CHATS_MOSS_TEXT", "after_moss": true, "lines": [
		["", &"TALK_CHATS_MOSS_1"],
		["FOREMAN", &"TALK_CHATS_MOSS_2"],
		["", &"TALK_CHATS_MOSS_3"],
		["FOREMAN", &"TALK_CHATS_MOSS_4"],
	]},
]

const GALLEY := {"id": "galley", "who": "", "place": &"TALK_PLACE_GALLEY", "text": &"TALK_GALLEY_TEXT", "lines": [
	["", &"TALK_GALLEY_1"],
	["", &"TALK_GALLEY_2"],
	["", &"TALK_GALLEY_3"],
]}

const DISK := {"id": "disk", "who": "OLLO", "place": &"TALK_PLACE_GALLEY", "text": &"TALK_DISK_TEXT", "lines": [
	["", &"TALK_DISK_1"],
	["", &"TALK_DISK_2"],
	["OLLO", &"TALK_DISK_3"],
	["", &"TALK_DISK_4"],
	["OLLO", &"TALK_DISK_5"],
	["", &"TALK_DISK_6"],
	["OLLO", &"TALK_DISK_7"],
]}

const TAKE_DISK := {"id": "take_disk", "text": &"TALK_DISK_TAKE"}

const NOT_TIRED: Array = [
	["", &"TALK_NOT_TIRED"],
]

const SHIP := &"TALK_SHIP"
const REST := &"TALK_REST"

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
	if room > 0 and disk_due(progress) and not DISK["who"] in met and is_in.call(DISK["who"]):
		out.append(DISK)
		met.append(DISK["who"])
		room -= 1
	if room > 0 and MechBay.is_open(progress, day):
		out.append(MechBay.moment(progress))
		room -= 1
	var chats_today := today.filter(func(id: String) -> bool: return not STORY.has(id) and not id in [MechBay.ID, DISK["id"]]).size()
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


static func disk_due(progress: Progress) -> bool:
	return TraderStock.bought(progress, TraderStock.BEER) > 0 and not progress.flagged(Progress.MANUAL_MARKED)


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
		if not STORY.has(m["id"]) and not m["id"] in [GALLEY["id"], MechBay.ID, DISK["id"]]:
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
	if id == DISK["id"]:
		return DISK
	for c in CHATS:
		if c["id"] == id:
			return c
	return {}


static func _day(day: int) -> Dictionary:
	return DAYS[posmod(day - Calendar.FIRST_DAY, DAYS.size())]


static func _key(id: String, day: int) -> String:
	return "%s@%d" % [id, day]
