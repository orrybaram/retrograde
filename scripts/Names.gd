extends RefCounted
class_name Names

## The names of the game's places and people, in one place, because they will change.
## Code uses the constants. Text in data files (.tres, .tscn) writes `{station}` or
## `{guide}` and the field fills it in on load (`fill`); radio lines fill it when they show.
##
## Names nothing else by class_name, so anything can use it without a load-order cycle.

## The home station: the one in pieces at the start, whose core Act 1 wakes.
## A salvage and recovery vessel (SRV). This short form is what people say and panels show.
const STATION := "SRV-7"
## Its name, and the two together.
const STATION_NAME := "EREBVS"
const STATION_FULL := STATION + " " + STATION_NAME
## The first derelict, a cargo carrier.
const DERELICT := "TALLOW"
## The stores pod off the CALLOW (CallowPod): its drawer's Record, and the log's line on it.
const HAULER_STORES := "CALLOW STORES 3"
## The Guide's designation. Its Record is filed under it in the Log (NPCData.record_key),
## so the met-Automatons ledger in a save is keyed by it too.
const GUIDE := "UNIT-7"
## What the player sees instead: the robot has no name. GUIDE is only the key it is saved under.
const GUIDE_SHOWN := "???"
## What a Gate, and a chunk of one, is called on screen: nothing anyone knows. The HUD, chart
## and trackers never name it; the crew call it what they like in their own lines.
const GATE_SHOWN := "???"

## The placeholders `fill` replaces, and what with.
const VARS := {
	"station": STATION,
	"guide": "THE ROBOT",
}

## `text` with every `{station}` and `{guide}` filled in. Any other `{...}` is left alone.
static func fill(text: String) -> String:
	if not text.contains("{"):
		return text
	var out := text
	for key in VARS:
		out = out.replace("{%s}" % key, VARS[key])
	return out

## Every string in `lines`, filled.
static func fill_all(lines: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for line in lines:
		out.append(fill(line))
	return out
