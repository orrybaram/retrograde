extends RefCounted
# Must not name any other class (load-order cycle).
class_name Names

const STATION := "SRV-7"
const STATION_NAME := "EREBVS"
const STATION_FULL := STATION + " " + STATION_NAME
const COMPANY := "SELADYNE"
const COMPANY_TRADE := "ORBITAL LOGISTICS"
const COMPANY_FULL := COMPANY + " " + COMPANY_TRADE
const COMPANY_SHORT := "SOL"
const DERELICT := "TALLOW"
const HAULER_STORES := "CALLOW STORES 3"
const GUIDE := "UNIT-7"
const GUIDE_SHOWN := "???"
const GATE_SHOWN := "???"

const VARS := {
	"company_full": COMPANY_FULL,
	"station": STATION,
	"station_full": STATION_FULL,
	"guide": "THE ROBOT",
}

static func fill(text: String) -> String:
	if not text.contains("{"):
		return text
	var out := text
	for key in VARS:
		out = out.replace("{%s}" % key, VARS[key])
	return out

static func fill_all(lines: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for line in lines:
		out.append(fill(line))
	return out
