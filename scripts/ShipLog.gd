extends RefCounted
class_name ShipLog

const INFO := "info"
const WARN := "warn"
const ERR := "err"
const COMM := "comm"
const SYS := "SYS"
const SONAR := "SONR"
const MOUNT := "MNT"
const DIAG := "DIAG"
const MAX_ENTRIES := 500

var entries: Array[Dictionary] = []


func add(at: float, source: String, name: String, value: String, status := INFO, day := 0) -> Dictionary:
	var entry := {"at": at, "source": source, "name": name, "value": value, "status": status, "day": day}
	entries.append(entry)
	while entries.size() > MAX_ENTRIES:
		entries.pop_front()
	return entry


func add_comm(at: float, who: String, text: String, day := 0) -> void:
	for i in range(entries.size() - 1, -1, -1):
		var e := entries[i]
		if e["status"] == COMM:
			if e["source"] == who and e["name"] == text:
				return
			break
	add(at, who, text, "", COMM, day)


func has_comm_from(who: String) -> bool:
	return entries.any(func(e: Dictionary) -> bool:
		return e["status"] == COMM and e["source"] == who and e["name"] != "")


func clear() -> void:
	entries.clear()


func to_array() -> Array:
	return entries.duplicate(true)


static func from_array(saved: Array) -> ShipLog:
	var out := ShipLog.new()
	for e in saved:
		if e is Dictionary:
			out.add(float(e.get("at", 0.0)), str(e.get("source", "")), str(e.get("name", "")),
				str(e.get("value", "")), str(e.get("status", INFO)), int(e.get("day", 0)))
	return out


static func stamp(at: float) -> String:
	var s := maxi(int(at), 0)
	if s >= 3600:
		return "T+%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "T+%02d:%02d" % [s / 60, s % 60]


static func status_color(status: String) -> Color:
	match status:
		WARN:
			return Colors.PRIMARY
		ERR:
			return Colors.DANGER
	return Colors.TEXT_MUTED
