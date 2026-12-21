extends RefCounted
class_name CrewLines

const ENGLISH: Translation = preload("res://assets/localization/crew.en.translation")

const PILOT := "NEW HAND"

const CHECK_IN_ORDER: Array[String] = ["DALLA", "KIT", "OLLO"]

const LIKE := {
	Progress.Stage.JOB: Progress.Stage.ORDINARY,
	Progress.Stage.OPEN: Progress.Stage.ORDINARY,
	Progress.Stage.REMIND: Progress.Stage.HEADING,
	Progress.Stage.STONE_OUT: Progress.Stage.HEADING,
}


static func pool(table: Dictionary, stage: int) -> Array:
	return table.get(stage, table.get(LIKE.get(stage, -1), []))


static func turn(takes: Array, day: int) -> Variant:
	return takes[posmod(day - 2, takes.size())] if not takes.is_empty() else null


static func seen_key(kind: String, entry: Variant) -> StringName:
	var said: Variant = _in_english(entry)
	var raw: String = said if said is String else JSON.stringify(said)
	# Kit was Bex when old saves hashed these lines.
	raw = RegEx.create_from_string("\\bKIT\\b").sub(RegEx.create_from_string("\\bKit\\b").sub(raw, "Bex", true), "BEX", true)
	return StringName("crew_%s_%s" % [kind, raw.md5_text().left(12)])


# Saves remember a line by the hash of its English text, whatever the language.
static func _in_english(v: Variant) -> Variant:
	if v is Array:
		return v.map(_in_english)
	return String(ENGLISH.get_message(v)) if v is StringName else v


static func has_unseen(kind: String, entries: Array) -> bool:
	for entry in entries:
		if not RobotRadio.has_seen(seen_key(kind, entry)):
			return true
	return false


static func unseen_indices(kind: String, entries: Array) -> Array[int]:
	var out: Array[int] = []
	for i in entries.size():
		if not RobotRadio.has_seen(seen_key(kind, entries[i])):
			out.append(i)
	return out


static func take_unseen(kind: String, entries: Array) -> Variant:
	for entry in entries:
		var key := seen_key(kind, entry)
		if not RobotRadio.has_seen(key):
			RobotRadio.mark_seen(key)
			return entry
	return null

const LESSON := {
	"BREAK": &"CREW_LESSON_BREAK",
	"BREAK_WAIT": &"CREW_LESSON_BREAK_WAIT",
	"CLAMP": &"CREW_LESSON_CLAMP",
	"CLAMP_WAIT": &"CREW_LESSON_CLAMP_WAIT",
	"TOW": &"CREW_LESSON_TOW",
	"DROP": &"CREW_LESSON_DROP",
	"DROP_WAIT": &"CREW_LESSON_DROP_WAIT",
	"LOST": &"CREW_LESSON_LOST",
	"CUT_DONE": &"CREW_LESSON_CUT_DONE",
	"CUT_MANUAL": &"CREW_LESSON_CUT_MANUAL",
}

const FLIGHT_CHECK := {
	"THRUST": &"CREW_FLIGHT_CHECK_THRUST",
	"REVERSE": &"CREW_FLIGHT_CHECK_REVERSE",
	"TURN": &"CREW_FLIGHT_CHECK_TURN",
	"STRAFE": &"CREW_FLIGHT_CHECK_STRAFE",
	"PASS": &"CREW_FLIGHT_CHECK_PASS",
}
const FLIGHT_CHECK_NUDGE := {
	"THRUST": &"CREW_FLIGHT_CHECK_NUDGE_THRUST",
	"REVERSE": &"CREW_FLIGHT_CHECK_NUDGE_REVERSE",
	"TURN": &"CREW_FLIGHT_CHECK_NUDGE_TURN",
	"STRAFE": &"CREW_FLIGHT_CHECK_NUDGE_STRAFE",
	"turn_left": &"CREW_FLIGHT_CHECK_NUDGE_TURN_LEFT",
	"turn_right": &"CREW_FLIGHT_CHECK_NUDGE_TURN_RIGHT",
	"strafe_left": &"CREW_FLIGHT_CHECK_NUDGE_STRAFE_LEFT",
	"strafe_right": &"CREW_FLIGHT_CHECK_NUDGE_STRAFE_RIGHT",
}
const FLIGHT_CHECK_EAGER := {
	"THRUST": &"CREW_FLIGHT_CHECK_EAGER_THRUST",
	"REVERSE": &"CREW_FLIGHT_CHECK_EAGER_REVERSE",
	"TURN": &"CREW_FLIGHT_CHECK_EAGER_TURN",
	"STRAFE": &"CREW_FLIGHT_CHECK_EAGER_STRAFE",
}

const MORNING := {
	Progress.Stage.DAY_1: [[
		["FOREMAN", &"CREW_MORNING_DAY_1_1"],
		["FOREMAN", &"CREW_MORNING_DAY_1_2"],
		["FOREMAN", &"CREW_MORNING_DAY_1_3"],
		["OLLO", &"CREW_MORNING_DAY_1_4"],
		["DALLA", &"CREW_MORNING_DAY_1_5"],
		["KIT", &"CREW_MORNING_DAY_1_6"],
	]],
	Progress.Stage.ORDINARY: [
		[
			["FOREMAN", &"CREW_MORNING_ORDINARY_1_1"],
			["OLLO", &"CREW_MORNING_ORDINARY_1_2"],
			["DALLA", &"CREW_MORNING_ORDINARY_1_3"],
		],
		[
			["FOREMAN", &"CREW_MORNING_ORDINARY_2"],
		],
		[
			["FOREMAN", &"CREW_MORNING_ORDINARY_3_1"],
			["KIT", &"CREW_MORNING_ORDINARY_3_2"],
		],
	],
	Progress.Stage.JOB: [[
		["FOREMAN", &"CREW_MORNING_JOB_1"],
		["OLLO", &"CREW_MORNING_JOB_2"],
		["FOREMAN", &"CREW_MORNING_JOB_3"],
	]],
	Progress.Stage.HEADING: [[
		["FOREMAN", &"CREW_MORNING_HEADING"],
	]],
	Progress.Stage.REMIND: [[
		["FOREMAN", &"CREW_MORNING_REMIND"],
	]],
	Progress.Stage.STONE_OUT: [
		[
			["OLLO", &"CREW_MORNING_STONE_OUT_1_1"],
			["DALLA", &"CREW_MORNING_STONE_OUT_1_2"],
			["KIT", &"CREW_MORNING_STONE_OUT_1_3"],
		],
		[
			["KIT", &"CREW_MORNING_STONE_OUT_2_1"],
			["KIT", &"CREW_MORNING_STONE_OUT_2_2"],
		],
	],
}

const JOB_SCOOPED := [
	["FOREMAN", &"CREW_JOB_SCOOPED_1"],
	["DALLA", &"CREW_JOB_SCOOPED_2"],
	["FOREMAN", &"CREW_JOB_SCOOPED_3"],
]

const POD_RUMOUR := [
	["DALLA", &"CREW_POD_RUMOUR_1"],
	["OLLO", &"CREW_POD_RUMOUR_2"],
	["DALLA", &"CREW_POD_RUMOUR_3"],
	["KIT", &"CREW_POD_RUMOUR_4"],
]

const HORSESHOE := [
	["KIT", &"CREW_HORSESHOE_1"],
	["DALLA", &"CREW_HORSESHOE_2"],
	["FOREMAN", &"CREW_HORSESHOE_3"],
]

const RING_ALONE := [
	["KIT", &"CREW_RING_ALONE_1"],
	["FOREMAN", &"CREW_RING_ALONE_2"],
]
const RING_WITH_DALLA := [
	["DALLA", &"CREW_RING_WITH_DALLA"],
]
const RING_KNEW := [
	["DALLA", &"CREW_RING_KNEW"],
]

const HEADING_UNTOLD := [
	["FOREMAN", &"CREW_HEADING_UNTOLD"],
]

const CELL_BOUGHT := [
	["FOREMAN", &"CREW_CELL_BOUGHT"],
]

const MORNING_AGAIN := [
	["FOREMAN", &"CREW_MORNING_AGAIN"],
]

const SIGNAL := [
	["FOREMAN", &"CREW_SIGNAL_1"],
	["DALLA", &"CREW_SIGNAL_2"],
	["DALLA", &"CREW_SIGNAL_3"],
	["DALLA", &"CREW_SIGNAL_4"],
	["KIT", &"CREW_SIGNAL_5"],
]
const SIGNAL_REMIND := [
	["DALLA", &"CREW_SIGNAL_REMIND_1"],
	["FOREMAN", &"CREW_SIGNAL_REMIND_2"],
	["DALLA", &"CREW_SIGNAL_REMIND_3"],
]
const SIGNAL_PINNED := [
	["DALLA", &"CREW_SIGNAL_PINNED"],
]
const DALLA_ARRIVED := [
	["DALLA", &"CREW_DALLA_ARRIVED_1"],
	["DALLA", &"CREW_DALLA_ARRIVED_2"],
	["DALLA", &"CREW_DALLA_ARRIVED_3"],
	["FOREMAN", &"CREW_DALLA_ARRIVED_4"],
	["DALLA", &"CREW_DALLA_ARRIVED_5"],
]
const DALLA_KNEW := [
	["DALLA", &"CREW_DALLA_KNEW_1"],
	["DALLA", &"CREW_DALLA_KNEW_2"],
]

const DALLA_ABOARD := [
	["DALLA", &"CREW_DALLA_ABOARD_1"],
	["DALLA", &"CREW_DALLA_ABOARD_2"],
	["DALLA", &"CREW_DALLA_ABOARD_3"],
	["DALLA", &"CREW_DALLA_ABOARD_4"],
	["DALLA", &"CREW_DALLA_ABOARD_5"],
	["DALLA", &"CREW_DALLA_ABOARD_6"],
	["DALLA", &"CREW_DALLA_ABOARD_7"],
	["DALLA", &"CREW_DALLA_ABOARD_8"],
	["DALLA", &"CREW_DALLA_ABOARD_9"],
]
const DALLA_LEFT_DOOR := [
	["DALLA", &"CREW_DALLA_LEFT_DOOR"],
]
const DALLA_STONE := [
	["DALLA", &"CREW_DALLA_STONE_1"],
	["DALLA", &"CREW_DALLA_STONE_2"],
]
const GATE_POWERED := [
	["DALLA", &"CREW_GATE_POWERED_1"],
	["DALLA", &"CREW_GATE_POWERED_2"],
]
const DALLA_QUIET := [
	["DALLA", &"CREW_DALLA_QUIET_1"],
	["DALLA", &"CREW_DALLA_QUIET_2"],
]
const DALLA_BACK_OUT := [
	["DALLA", &"CREW_DALLA_BACK_OUT_1"],
	["DALLA", &"CREW_DALLA_BACK_OUT_2"],
	["DALLA", &"CREW_DALLA_BACK_OUT_3"],
	["DALLA", &"CREW_DALLA_BACK_OUT_4"],
]

const ARTIFACT_NEAR := [
	["KIT", &"CREW_ARTIFACT_NEAR_1"],
	["KIT", &"CREW_ARTIFACT_NEAR_2"],
	["KIT", &"CREW_ARTIFACT_NEAR_3"],
]

const CHUNK_REFUSED := [
	["KIT", &"CREW_CHUNK_REFUSED_1"],
	["KIT", &"CREW_CHUNK_REFUSED_2"],
	["FOREMAN", &"CREW_CHUNK_REFUSED_3"],
]
const CHUNK_REFUSED_AGAIN := [["KIT", &"CREW_CHUNK_REFUSED_AGAIN"]]

const STONE_1_FITTED := [
	["KIT", &"CREW_STONE_1_FITTED_1"],
	["OLLO", &"CREW_STONE_1_FITTED_2"],
	["DALLA", &"CREW_STONE_1_FITTED_3"],
	["FOREMAN", &"CREW_STONE_1_FITTED_4"],
]

const STONE_1_FITTED_KNOWN := [
	["KIT", &"CREW_STONE_1_FITTED_KNOWN_1"],
	["OLLO", &"CREW_STONE_1_FITTED_KNOWN_2"],
	["DALLA", &"CREW_STONE_1_FITTED_KNOWN_3"],
	["FOREMAN", &"CREW_STONE_1_FITTED_KNOWN_4"],
]

const LOG_READ := [
	["DALLA", &"CREW_LOG_READ_1"],
	["OLLO", &"CREW_LOG_READ_2"],
]

const TOW := [
	["FOREMAN", &"CREW_TOW_1"],
	["DALLA", &"CREW_TOW_2"],
	["FOREMAN", &"CREW_TOW_3"],
	["KIT", &"CREW_TOW_4"],
	["DALLA", &"CREW_TOW_5"],
]
const TOW_PUT_BACK := &"CREW_TOW_PUT_BACK"


static func tow_lines(fitted: bool) -> Array:
	var out := TOW.duplicate()
	if not fitted:
		out[2] = [out[2][0], TOW_PUT_BACK]
	return out

const FLOATER_FITTED_FIRST := [
	["KIT", &"CREW_FLOATER_FITTED_FIRST"],
]

const STONE_2_FITTED := [
	["KIT", &"CREW_STONE_2_FITTED"],
]

const SEEDS_STORED := [
	["KIT", &"CREW_SEEDS_STORED"],
]

const GLOBE_PART_NEAR := [
	["KIT", &"CREW_GLOBE_PART_NEAR_1"],
	["KIT", &"CREW_GLOBE_PART_NEAR_2"],
	["KIT", &"CREW_GLOBE_PART_NEAR_3"],
]

const GLOBE_PART_STORED := [
	["KIT", &"CREW_GLOBE_PART_STORED_1"],
	["KIT", &"CREW_GLOBE_PART_STORED_2"],
	["KIT", &"CREW_GLOBE_PART_STORED_3"],
]

const ARTIFACT_STORED := [
	["KIT", &"CREW_ARTIFACT_STORED_1"],
	["FOREMAN", &"CREW_ARTIFACT_STORED_2"],
	["KIT", &"CREW_ARTIFACT_STORED_3"],
	["DALLA", &"CREW_ARTIFACT_STORED_4"],
]

const SECOND_ARTIFACT := [
	["KIT", &"CREW_SECOND_ARTIFACT_1"],
	["FOREMAN", &"CREW_SECOND_ARTIFACT_2"],
	["DALLA", &"CREW_SECOND_ARTIFACT_3"],
	["KIT", &"CREW_SECOND_ARTIFACT_4"],
	["FOREMAN", &"CREW_SECOND_ARTIFACT_5"],
]

const BATTERY_TIP := [
	["FOREMAN", &"CREW_BATTERY_TIP_1"],
	["FOREMAN", &"CREW_BATTERY_TIP_2"],
]
const BATTERY_LOW := &"CREW_BATTERY_LOW"
const BATTERY_SPENT := &"CREW_BATTERY_SPENT"

const STRAY := [
	["FOREMAN", &"CREW_STRAY"],
]
const STRAY_LESSON := &"CREW_STRAY_LESSON"

const TOWED := [
	[
		[["FOREMAN", &"CREW_TOWED_1_1_1"],
			["OLLO", &"CREW_TOWED_1_1_2"],
			["KIT", &"CREW_TOWED_1_1_3"]],
		[["DALLA", &"CREW_TOWED_1_2_1"],
			["FOREMAN", &"CREW_TOWED_1_2_2"]],
		[["KIT", &"CREW_TOWED_1_3_1"],
			["FOREMAN", &"CREW_TOWED_1_3_2"]],
		[["OLLO", &"CREW_TOWED_1_4_1"],
			["DALLA", &"CREW_TOWED_1_4_2"]],
		[["KIT", &"CREW_TOWED_1_5_1"],
			["FOREMAN", &"CREW_TOWED_1_5_2"]],
	],
	[
		[["FOREMAN", &"CREW_TOWED_2_1_1"],
			["DALLA", &"CREW_TOWED_2_1_2"],
			["KIT", &"CREW_TOWED_2_1_3"],
			["FOREMAN", &"CREW_TOWED_2_1_4"]],
		[["FOREMAN", &"CREW_TOWED_2_2_1"],
			["OLLO", &"CREW_TOWED_2_2_2"],
			["DALLA", &"CREW_TOWED_2_2_3"]],
		[["KIT", &"CREW_TOWED_2_3_1"],
			["FOREMAN", &"CREW_TOWED_2_3_2"]],
		[["DALLA", &"CREW_TOWED_2_4_1"],
			["OLLO", &"CREW_TOWED_2_4_2"]],
		[["FOREMAN", &"CREW_TOWED_2_5_1"],
			["KIT", &"CREW_TOWED_2_5_2"]],
	],
	[
		[["FOREMAN", &"CREW_TOWED_3_1_1"],
			["DALLA", &"CREW_TOWED_3_1_2"],
			["KIT", &"CREW_TOWED_3_1_3"],
			["FOREMAN", &"CREW_TOWED_3_1_4"]],
		[["OLLO", &"CREW_TOWED_3_2_1"],
			["FOREMAN", &"CREW_TOWED_3_2_2"]],
		[["DALLA", &"CREW_TOWED_3_3_1"],
			["KIT", &"CREW_TOWED_3_3_2"],
			["FOREMAN", &"CREW_TOWED_3_3_3"]],
		[["DALLA", &"CREW_TOWED_3_4_1"],
			["FOREMAN", &"CREW_TOWED_3_4_2"]],
		[["KIT", &"CREW_TOWED_3_5_1"],
			["OLLO", &"CREW_TOWED_3_5_2"]],
	],
]

const SHOWER_BUILDUP := [
	[0.8, "OLLO", &"CREW_SHOWER_BUILDUP_1"],
	[0.88, "KIT", &"CREW_SHOWER_BUILDUP_2"],
	[0.95, "FOREMAN", &"CREW_SHOWER_BUILDUP_3"],
]

const STORM := [
	[0.0, "OLLO", &"CREW_STORM_1"],
	[0.1, "KIT", &"CREW_STORM_2"],
	[0.22, "FOREMAN", &"CREW_STORM_3"],
	[0.36, "OLLO", &"CREW_STORM_4"],
	[0.5, "FOREMAN", &"CREW_STORM_5"],
	[0.64, "DALLA", &"CREW_STORM_6"],
	[0.78, "DALLA", &"CREW_STORM_7"],
	[0.88, "FOREMAN", &"CREW_STORM_8"],
]

const FIRST_DELIVERY := {
	Progress.Stage.DAY_1: [
		["FOREMAN", &"CREW_FIRST_DELIVERY_DAY_1_1"],
		["DALLA", &"CREW_FIRST_DELIVERY_DAY_1_2"],
	],
	Progress.Stage.ORDINARY: [
		["KIT", &"CREW_FIRST_DELIVERY_ORDINARY_1"],
		["FOREMAN", &"CREW_FIRST_DELIVERY_ORDINARY_2"],
		["DALLA", &"CREW_FIRST_DELIVERY_ORDINARY_3"],
		["OLLO", &"CREW_FIRST_DELIVERY_ORDINARY_4"],
		["KIT", &"CREW_FIRST_DELIVERY_ORDINARY_5"],
		["FOREMAN", &"CREW_FIRST_DELIVERY_ORDINARY_6"],
		["DALLA", &"CREW_FIRST_DELIVERY_ORDINARY_7"],
		["OLLO", &"CREW_FIRST_DELIVERY_ORDINARY_8"],
	],
	Progress.Stage.HEADING: [
		["FOREMAN", &"CREW_FIRST_DELIVERY_HEADING_1"],
		["KIT", &"CREW_FIRST_DELIVERY_HEADING_2"],
		["DALLA", &"CREW_FIRST_DELIVERY_HEADING_3"],
		["FOREMAN", &"CREW_FIRST_DELIVERY_HEADING_4"],
	],
}

const DELIVERY := {
	Progress.Stage.DAY_1: [
		["KIT", &"CREW_DELIVERY_DAY_1_1"],
		["DALLA", &"CREW_DELIVERY_DAY_1_2"],
		["OLLO", &"CREW_DELIVERY_DAY_1_3"],
		["FOREMAN", &"CREW_DELIVERY_DAY_1_4"],
		["KIT", &"CREW_DELIVERY_DAY_1_5"],
		["DALLA", &"CREW_DELIVERY_DAY_1_6"],
		["OLLO", &"CREW_DELIVERY_DAY_1_7"],
		["FOREMAN", &"CREW_DELIVERY_DAY_1_8"],
	],
	Progress.Stage.ORDINARY: [
		["DALLA", &"CREW_DELIVERY_ORDINARY_1"],
		["OLLO", &"CREW_DELIVERY_ORDINARY_2"],
		["FOREMAN", &"CREW_DELIVERY_ORDINARY_3"],
		["KIT", &"CREW_DELIVERY_ORDINARY_4"],
		["DALLA", &"CREW_DELIVERY_ORDINARY_5"],
		["KIT", &"CREW_DELIVERY_ORDINARY_6"],
		["FOREMAN", &"CREW_DELIVERY_ORDINARY_7"],
		["OLLO", &"CREW_DELIVERY_ORDINARY_8"],
		["DALLA", &"CREW_DELIVERY_ORDINARY_9"],
		["KIT", &"CREW_DELIVERY_ORDINARY_10"],
		["FOREMAN", &"CREW_DELIVERY_ORDINARY_11"],
		["OLLO", &"CREW_DELIVERY_ORDINARY_12"],
		["DALLA", &"CREW_DELIVERY_ORDINARY_13"],
		["KIT", &"CREW_DELIVERY_ORDINARY_14"],
		["FOREMAN", &"CREW_DELIVERY_ORDINARY_15"],
	],
	Progress.Stage.HEADING: [
		["OLLO", &"CREW_DELIVERY_HEADING_1"],
		["DALLA", &"CREW_DELIVERY_HEADING_2"],
		["KIT", &"CREW_DELIVERY_HEADING_3"],
		["FOREMAN", &"CREW_DELIVERY_HEADING_4"],
		["KIT", &"CREW_DELIVERY_HEADING_5"],
		["DALLA", &"CREW_DELIVERY_HEADING_6"],
		["OLLO", &"CREW_DELIVERY_HEADING_7"],
		["FOREMAN", &"CREW_DELIVERY_HEADING_8"],
	],
}

const IDLE := {
	Progress.Stage.DAY_1: [
		[["OLLO", &"CREW_IDLE_DAY_1_1_1"],
			["KIT", &"CREW_IDLE_DAY_1_1_2"]],
		[["FOREMAN", &"CREW_IDLE_DAY_1_2"]],
		[["DALLA", &"CREW_IDLE_DAY_1_3"]],
		[["KIT", &"CREW_IDLE_DAY_1_4"]],
		[["OLLO", &"CREW_IDLE_DAY_1_5"]],
		[["FOREMAN", &"CREW_IDLE_DAY_1_6"]],
		[["DALLA", &"CREW_IDLE_DAY_1_7_1"],
			["OLLO", &"CREW_IDLE_DAY_1_7_2"]],
		[["OLLO", &"CREW_IDLE_DAY_1_8"]],
		[["KIT", &"CREW_IDLE_DAY_1_9_1"],
			["FOREMAN", &"CREW_IDLE_DAY_1_9_2"]],
		[["DALLA", &"CREW_IDLE_DAY_1_10"]],
		[["OLLO", &"CREW_IDLE_DAY_1_11_1"],
			["DALLA", &"CREW_IDLE_DAY_1_11_2"]],
		[["KIT", &"CREW_IDLE_DAY_1_12"]],
		[["FOREMAN", &"CREW_IDLE_DAY_1_13"]],
		[["OLLO", &"CREW_IDLE_DAY_1_14_1"],
			["KIT", &"CREW_IDLE_DAY_1_14_2"]],
	],
	Progress.Stage.ORDINARY: [
		[["KIT", &"CREW_IDLE_ORDINARY_1_1"],
			["OLLO", &"CREW_IDLE_ORDINARY_1_2"]],
		[["OLLO", &"CREW_IDLE_ORDINARY_2"]],
		[["FOREMAN", &"CREW_IDLE_ORDINARY_3"]],
		[["OLLO", &"CREW_IDLE_ORDINARY_4_1"],
			["FOREMAN", &"CREW_IDLE_ORDINARY_4_2"]],
		[["DALLA", &"CREW_IDLE_ORDINARY_5"]],
		[["OLLO", &"CREW_IDLE_ORDINARY_6_1"],
			["FOREMAN", &"CREW_IDLE_ORDINARY_6_2"]],
		[["KIT", &"CREW_IDLE_ORDINARY_7_1"],
			["OLLO", &"CREW_IDLE_ORDINARY_7_2"]],
		[["DALLA", &"CREW_IDLE_ORDINARY_8_1"],
			["KIT", &"CREW_IDLE_ORDINARY_8_2"]],
		[["KIT", &"CREW_IDLE_ORDINARY_9"]],
		[["FOREMAN", &"CREW_IDLE_ORDINARY_10"]],
		[["OLLO", &"CREW_IDLE_ORDINARY_11_1"],
			["DALLA", &"CREW_IDLE_ORDINARY_11_2"]],
		[["DALLA", &"CREW_IDLE_ORDINARY_12"]],
		[["KIT", &"CREW_IDLE_ORDINARY_13_1"],
			["FOREMAN", &"CREW_IDLE_ORDINARY_13_2"]],
		[["OLLO", &"CREW_IDLE_ORDINARY_14_1"],
			["DALLA", &"CREW_IDLE_ORDINARY_14_2"]],
		[["FOREMAN", &"CREW_IDLE_ORDINARY_15_1"],
			["KIT", &"CREW_IDLE_ORDINARY_15_2"]],
		[["OLLO", &"CREW_IDLE_ORDINARY_16_1"],
			["DALLA", &"CREW_IDLE_ORDINARY_16_2"]],
		[["KIT", &"CREW_IDLE_ORDINARY_17"]],
		[["DALLA", &"CREW_IDLE_ORDINARY_18"]],
		[["OLLO", &"CREW_IDLE_ORDINARY_19_1"],
			["FOREMAN", &"CREW_IDLE_ORDINARY_19_2"]],
		[["KIT", &"CREW_IDLE_ORDINARY_20_1"],
			["OLLO", &"CREW_IDLE_ORDINARY_20_2"]],
	],
	Progress.Stage.HEADING: [
		[["OLLO", &"CREW_IDLE_HEADING_1"]],
		[["KIT", &"CREW_IDLE_HEADING_2_1"],
			["FOREMAN", &"CREW_IDLE_HEADING_2_2"]],
		[["DALLA", &"CREW_IDLE_HEADING_3"]],
		[["OLLO", &"CREW_IDLE_HEADING_4_1"],
			["FOREMAN", &"CREW_IDLE_HEADING_4_2"]],
		[["KIT", &"CREW_IDLE_HEADING_5"]],
		[["FOREMAN", &"CREW_IDLE_HEADING_6"]],
		[["DALLA", &"CREW_IDLE_HEADING_7"]],
		[["OLLO", &"CREW_IDLE_HEADING_8_1"],
			["KIT", &"CREW_IDLE_HEADING_8_2"]],
		[["KIT", &"CREW_IDLE_HEADING_9"]],
		[["FOREMAN", &"CREW_IDLE_HEADING_10"]],
	],
}

const PINGED := {
	"DALLA": [
		&"CREW_PINGED_DALLA_1",
		&"CREW_PINGED_DALLA_2",
		&"CREW_PINGED_DALLA_3",
		&"CREW_PINGED_DALLA_4",
		&"CREW_PINGED_DALLA_5",
		&"CREW_PINGED_DALLA_6",
		&"CREW_PINGED_DALLA_7",
		&"CREW_PINGED_DALLA_8",
		&"CREW_PINGED_DALLA_9",
		&"CREW_PINGED_DALLA_10",
		&"CREW_PINGED_DALLA_11",
		&"CREW_PINGED_DALLA_12",
		&"CREW_PINGED_DALLA_13",
		&"CREW_PINGED_DALLA_14",
		&"CREW_PINGED_DALLA_15",
	],
	"OLLO": [
		&"CREW_PINGED_OLLO_1",
		&"CREW_PINGED_OLLO_2",
		&"CREW_PINGED_OLLO_3",
		&"CREW_PINGED_OLLO_4",
		&"CREW_PINGED_OLLO_5",
		&"CREW_PINGED_OLLO_6",
		&"CREW_PINGED_OLLO_7",
		&"CREW_PINGED_OLLO_8",
		&"CREW_PINGED_OLLO_9",
		&"CREW_PINGED_OLLO_10",
		&"CREW_PINGED_OLLO_11",
		&"CREW_PINGED_OLLO_12",
	],
}

const ROLL_CALL_OPEN := {
	Progress.Stage.DAY_1: [["FOREMAN", &"CREW_ROLL_CALL_OPEN_DAY_1"]],
	Progress.Stage.ORDINARY: [
		["FOREMAN", &"CREW_ROLL_CALL_OPEN_ORDINARY_1"],
		["FOREMAN", &"CREW_ROLL_CALL_OPEN_ORDINARY_2"],
	],
	Progress.Stage.HEADING: [["FOREMAN", &"CREW_ROLL_CALL_OPEN_HEADING"]],
}

const CHECK_IN := {
	Progress.Stage.DAY_1: [{
		"DALLA": &"CREW_CHECK_IN_DAY_1_DALLA",
		"KIT": &"CREW_CHECK_IN_DAY_1_KIT",
		"OLLO": &"CREW_CHECK_IN_DAY_1_OLLO",
	}],
	Progress.Stage.HEADING: [{
		"DALLA": &"CREW_CHECK_IN_HEADING_DALLA",
		"KIT": &"CREW_CHECK_IN_HEADING_KIT",
		"OLLO": &"CREW_CHECK_IN_HEADING_OLLO",
	}],
	Progress.Stage.ORDINARY: [
		{
			"DALLA": &"CREW_CHECK_IN_ORDINARY_1_DALLA",
			"KIT": &"CREW_CHECK_IN_ORDINARY_1_KIT",
			"OLLO": &"CREW_CHECK_IN_ORDINARY_1_OLLO",
		},
		{
			"DALLA": &"CREW_CHECK_IN_ORDINARY_2_DALLA",
			"KIT": &"CREW_CHECK_IN_ORDINARY_2_KIT",
			"OLLO": &"CREW_CHECK_IN_ORDINARY_2_OLLO",
		},
	],
}

const TALLY_INTRO := &"CREW_TALLY_INTRO"
const TALLY_NAMES := {"DALLA": "Dalla", "OLLO": "Ollo", "NEW HAND": &"CREW_TALLY_NAMES_NEW_HAND"}

const VERDICT := {
	"day1_none": [[["FOREMAN", &"CREW_VERDICT_DAY1_NONE"]]],
	"day1_last": [[
		["FOREMAN", &"CREW_VERDICT_DAY1_LAST_1"],
		["DALLA", &"CREW_VERDICT_DAY1_LAST_2"],
	]],
	"second": [
		[
			["FOREMAN", &"CREW_VERDICT_SECOND_1_1"],
			["DALLA", &"CREW_VERDICT_SECOND_1_2"],
		],
		[
			["FOREMAN", &"CREW_VERDICT_SECOND_2_1"],
			["KIT", &"CREW_VERDICT_SECOND_2_2"],
		],
	],
	"short": [
		[["FOREMAN", &"CREW_VERDICT_SHORT_1"]],
		[["FOREMAN", &"CREW_VERDICT_SHORT_2"]],
	],
	"none": [
		[
			["FOREMAN", &"CREW_VERDICT_NONE_1_1"],
			["OLLO", &"CREW_VERDICT_NONE_1_2"],
		],
		[["FOREMAN", &"CREW_VERDICT_NONE_2"]],
	],
	"signal_waiting": [[
		["FOREMAN", &"CREW_VERDICT_SIGNAL_WAITING"],
	]],
	"stone_out": [[
		["FOREMAN", &"CREW_VERDICT_STONE_OUT"],
	]],
	"tallow_done": [[
		["FOREMAN", &"CREW_VERDICT_TALLOW_DONE"],
	]],
}

const FORECAST := ["FOREMAN", &"CREW_FORECAST"]
const FORECAST_NEAR := ["FOREMAN", &"CREW_FORECAST_NEAR"]

const CARRIER_DUE_FIRST := [
	["FOREMAN", &"CREW_CARRIER_DUE_FIRST_1"],
	["KIT", &"CREW_CARRIER_DUE_FIRST_2"],
]
const CARRIER_DUE := [
	["FOREMAN", &"CREW_CARRIER_DUE"],
]
const MOSS_HELLO: Array[StringName] = [
	&"CREW_MOSS_HELLO_1",
	&"CREW_MOSS_HELLO_2",
	&"CREW_MOSS_HELLO_3",
]
const MOSS_TRADER_GREETING: Array[Array] = [
	[&"CREW_MOSS_TRADER_GREETING_1_1", &"CREW_MOSS_TRADER_GREETING_1_2"],
	[&"CREW_MOSS_TRADER_GREETING_2_1", &"CREW_MOSS_TRADER_GREETING_2_2"],
	[&"CREW_MOSS_TRADER_GREETING_3_1", &"CREW_MOSS_TRADER_GREETING_3_2"],
]
const MOSS_SHORT := &"CREW_MOSS_SHORT"
const MOSS_OWNED := &"CREW_MOSS_OWNED"
const MOSS_CLOSED := &"CREW_MOSS_CLOSED"
const MOSS_NO_SUCH := &"CREW_MOSS_NO_SUCH"
const MOSS_BEER_GONE := &"CREW_MOSS_BEER_GONE"
const BEER_CREW := [
	["KIT", &"CREW_BEER_CREW_1"],
	["OLLO", &"CREW_BEER_CREW_2"],
	["DALLA", &"CREW_BEER_CREW_3"],
	["FOREMAN", &"CREW_BEER_CREW_4"],
	["KIT", &"CREW_BEER_CREW_5"],
	["OLLO", &"CREW_BEER_CREW_6"],
	["DALLA", &"CREW_BEER_CREW_7"],
	["KIT", &"CREW_BEER_CREW_8"],
	["FOREMAN", &"CREW_BEER_CREW_9"],
	["OLLO", &"CREW_BEER_CREW_10"],
]
const MOUTHWASH_CREW := ["KIT", &"CREW_MOUTHWASH_CREW"]
