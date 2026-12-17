class_name MossTalk

const ARRIVE_FIRST: Array = [
	["", &"MOSS_ARRIVE_FIRST_1"],
	["", &"MOSS_ARRIVE_FIRST_2"],
	["", &"MOSS_ARRIVE_FIRST_3"],
]
const ARRIVE: Array = [
	["", &"MOSS_ARRIVE"],
]
const ARRIVE_AGAIN: Array = [
	["", &"MOSS_ARRIVE_AGAIN_1"],
	[MossCarrier.CALLSIGN, &"MOSS_ARRIVE_AGAIN_2"],
]
const ARRIVE_ROCK: Array = [
	["", &"MOSS_ARRIVE_ROCK"],
]
const ROCK_FROM_MEETING := 2

const STOCK := "stock"
const SEEDS := "seeds"
const LEAVE := "leave"

const TOPICS: Array[Dictionary] = [
	{"id": STOCK, "text": &"MOSS_TOPICS_1_TEXT"},
	{"id": "who", "text": &"MOSS_TOPICS_WHO_TEXT"},
	{"id": "plants", "text": &"MOSS_TOPICS_PLANTS_TEXT"},
	{"id": "rock", "text": &"MOSS_TOPICS_ROCK_TEXT", "noticed": true, "without": Progress.SEEDS_TRADED},
	{"id": "hatch", "text": &"MOSS_TOPICS_HATCH_TEXT", "with": Progress.SEEDS_TRADED},
	{"id": "mint", "text": &"MOSS_TOPICS_MINT_TEXT", "after": "plants"},
	{"id": SEEDS, "text": &"MOSS_TOPICS_7_TEXT", "with": Progress.SEEDS_HELD, "without": Progress.SEEDS_TRADED},
	{"id": LEAVE, "text": &"MOSS_TOPICS_8_TEXT"},
]

const ANSWERS := {
	"who": [
		[MossCarrier.CALLSIGN, &"MOSS_ANSWERS_WHO_1"],
		["", &"MOSS_ANSWERS_WHO_2"],
		[MossCarrier.CALLSIGN, &"MOSS_ANSWERS_WHO_3"],
	],
	"plants": [
		["", &"MOSS_ANSWERS_PLANTS_1"],
		[MossCarrier.CALLSIGN, &"MOSS_ANSWERS_PLANTS_2"],
	],
	"rock": [
		[MossCarrier.CALLSIGN, &"MOSS_ANSWERS_ROCK_1"],
		["", &"MOSS_ANSWERS_ROCK_2"],
	],
	"hatch": [
		["", &"MOSS_ANSWERS_HATCH_1"],
		[MossCarrier.CALLSIGN, &"MOSS_ANSWERS_HATCH_2"],
	],
	"mint": [
		[MossCarrier.CALLSIGN, &"MOSS_ANSWERS_MINT_1"],
		["", &"MOSS_ANSWERS_MINT_2"],
	],
}
const ASKED_AGAIN: Array = [[MossCarrier.CALLSIGN, &"MOSS_ASKED_AGAIN"]]

const SEEDS_OPEN: Array = [
	["", &"MOSS_SEEDS_OPEN_1"],
	["", &"MOSS_SEEDS_OPEN_2"],
]
const SEEDS_WHOLE := &"MOSS_SEEDS_WHOLE"
const SEEDS_SHAKEN := &"MOSS_SEEDS_SHAKEN"
const SEEDS_BATTERED := &"MOSS_SEEDS_BATTERED"
const BATTERED_FROM := 4
const SEEDS_TRADE: Array = [
	[MossCarrier.CALLSIGN, &"MOSS_SEEDS_TRADE_1"],
	["", &"MOSS_SEEDS_TRADE_2"],
	[MossCarrier.CALLSIGN, &"MOSS_SEEDS_TRADE_3"],
]
const SEEDS_STONE_UNSEEN := &"MOSS_SEEDS_STONE_UNSEEN"
const SEEDS_UNASKED := &"MOSS_SEEDS_UNASKED"

const STOCK_OPEN: Array = [
	["", &"MOSS_STOCK_OPEN_1"],
	[MossCarrier.CALLSIGN, &"MOSS_STOCK_OPEN_2"],
]
const STOCK_NOTHING: Array = [
	["", &"MOSS_STOCK_NOTHING_1"],
	[MossCarrier.CALLSIGN, &"MOSS_STOCK_NOTHING_2"],
]
const STOCK_BOUGHT := &"MOSS_STOCK_BOUGHT"
const STOCK_BOUGHT_DISK := &"MOSS_STOCK_BOUGHT_DISK"
const ANYTHING_ELSE := &"MOSS_ANYTHING_ELSE"

const BYE := &"MOSS_BYE"
const BYE_LOADED := &"MOSS_BYE_LOADED"
const LEAVING := &"MOSS_LEAVING"

const STOCK_HEADING := &"MOSS_STOCK_HEADING"
const PLACE := "LUCKY KETTLE"


static func topics(progress: Progress, asked: Array[String]) -> Array[Dictionary]:
	return TOPICS.filter(func(t: Dictionary) -> bool:
		if t.has("after") and not was_asked(progress, asked, t["after"]):
			return false
		if t.has("noticed") and not rock_noticed(progress):
			return false
		if t.has("with") and not (progress and progress.flagged(t["with"])):
			return false
		return not (t.has("without") and progress and progress.flagged(t["without"])))


static func rock_noticed(progress: Progress) -> bool:
	return progress != null and progress.count(Progress.IDENTIFIED_GATES) > 0 \
		and progress.count(Progress.MOSS_MET) >= ROCK_FROM_MEETING


static func arrive_rock(progress: Progress) -> Array:
	if not rock_noticed(progress) or was_asked(progress, [], "rock") or progress.flagged(Progress.SEEDS_TRADED):
		return []
	return ARRIVE_ROCK


static func was_asked(progress: Progress, asked: Array[String], id: String) -> bool:
	return id in asked or (progress != null and progress.holds(Progress.MOSS_ASKED, id))


static func said(id: String) -> String:
	return TOPICS.filter(func(t: Dictionary) -> bool: return t["id"] == id)[0]["text"]


static func seeds_word(bumps: int) -> String:
	if bumps <= 0:
		return SEEDS_WHOLE
	return SEEDS_BATTERED if bumps >= BATTERED_FROM else SEEDS_SHAKEN


static func seeds_lines(bumps: int, noticed := true, asked := true) -> Array:
	var trade := SEEDS_TRADE.duplicate()
	if not noticed:
		trade[1] = ["", SEEDS_STONE_UNSEEN]
	if not asked:
		trade[2] = [MossCarrier.CALLSIGN, SEEDS_UNASKED]
	return SEEDS_OPEN + [[MossCarrier.CALLSIGN, seeds_word(bumps)]] + trade
