extends RefCounted
class_name StationGoods

## Station goods: the things for SRV-7 itself that MOSS sells off his carrier (TraderStock),
## as opposed to ship gear (Gear). The observatory globe itself (OBSERVATORY: until it is
## bought an empty frame stands in its place in the spine), three plants for it (FERN, VINE,
## MARIGOLD), which grow by the days since they were bought and can't be had before the globe
## is (`needs`), and the string lights (LIGHTS, along the crew modules). Each is owned once.
##
## The ledger keeps them under Progress.STATION_GOODS, one key per good as "<id>@<day>": the
## good and the calendar day it was bought on (Calendar.day). Ask `owns` and `day_bought`
## rather than reading the keys. Bought goods are announced (EventBus.station_goods_bought).
##
## Names only Progress: anything on SRV-7 can ask it without a class_name cycle.

## The observatory globe: glass, gallery, lift and the garden's trellis, set into the spine
## forward of the med bay (Observatory).
const OBSERVATORY := "observatory"
## A fern for the globe's trellis.
const FERN := "fern"
## A climbing vine, which climbs the trellis and wraps over its frame.
const VINE := "vine"
## The flowering plant: a marigold.
const MARIGOLD := "marigold"
## String lights along the crew modules.
const LIGHTS := "string_lights"

## Every station good, the globe first.
const ALL: Array[String] = [OBSERVATORY, FERN, VINE, MARIGOLD, LIGHTS]
## The goods that grow in the globe.
const PLANTS: Array[String] = [FERN, VINE, MARIGOLD]
## What separates a good from its day in a ledger key.
const SEP := "@"


## The good `id` has to stand on: a plant needs the globe. "" for one that needs nothing.
static func needs(id: String) -> String:
	return OBSERVATORY if id in PLANTS else ""


## Whether `progress` holds station good `id` (bought on any day).
static func owns(progress: Progress, id: String) -> bool:
	return day_bought(progress, id) >= 0


## The calendar day station good `id` was bought on, or -1 when it isn't owned.
static func day_bought(progress: Progress, id: String) -> int:
	if progress == null:
		return -1
	for key in progress.list(Progress.STATION_GOODS):
		var parts := key.split(SEP)
		if parts.size() == 2 and parts[0] == id:
			return parts[1].to_int()
	return -1


## How many days station good `id` has stood on SRV-7 by calendar day `today`: 0 on the day
## it was bought, -1 when it isn't owned. What a plant grows by.
static func days_owned(progress: Progress, id: String, today: int) -> int:
	var bought := day_bought(progress, id)
	return -1 if bought < 0 else maxi(0, today - bought)


## Every station good `progress` holds, in the order they were bought.
static func owned(progress: Progress) -> PackedStringArray:
	var out := PackedStringArray()
	if progress == null:
		return out
	for key in progress.list(Progress.STATION_GOODS):
		var id := key.split(SEP)[0]
		if id in ALL and not id in out:
			out.append(id)
	return out


## Marks station good `id` bought on calendar `day`, written through, and announces it
## (EventBus.station_goods_bought). Returns whether this call is what marked it: an unknown
## id, or one already owned, is left as it is.
static func record(progress: Progress, id: String, day: int) -> bool:
	if not id in ALL or owns(progress, id):
		return false
	if not progress.mark(Progress.STATION_GOODS, "%s%s%d" % [id, SEP, day]):
		return false
	EventBus.station_goods_bought.emit(id)
	return true
