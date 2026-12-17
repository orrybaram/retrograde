extends RefCounted
# Name only Progress here (class cycle).
class_name StationGoods

const OBSERVATORY := "observatory"
const FERN := "fern"
const VINE := "vine"
const MARIGOLD := "marigold"
const LIGHTS := "string_lights"

const ALL: Array[String] = [OBSERVATORY, FERN, VINE, MARIGOLD, LIGHTS]
const PLANTS: Array[String] = [FERN, VINE, MARIGOLD]
const SEP := "@"


static func owns(progress: Progress, id: String) -> bool:
	return day_bought(progress, id) >= 0


static func day_bought(progress: Progress, id: String) -> int:
	if progress == null:
		return -1
	for key in progress.list(Progress.STATION_GOODS):
		var parts := key.split(SEP)
		if parts.size() == 2 and parts[0] == id:
			return parts[1].to_int()
	return -1


static func days_owned(progress: Progress, id: String, today: int) -> int:
	var bought := day_bought(progress, id)
	return -1 if bought < 0 else maxi(0, today - bought)


static func owned(progress: Progress) -> PackedStringArray:
	var out := PackedStringArray()
	if progress == null:
		return out
	for key in progress.list(Progress.STATION_GOODS):
		var id := key.split(SEP)[0]
		if id in ALL and not id in out:
			out.append(id)
	return out


static func record(progress: Progress, id: String, day: int) -> bool:
	if not id in ALL or owns(progress, id):
		return false
	if not progress.mark(Progress.STATION_GOODS, "%s%s%d" % [id, SEP, day]):
		return false
	EventBus.station_goods_bought.emit(id)
	return true
