extends VBoxContainer
class_name StationPage

signal leave_requested
signal rest_requested
signal ship_requested
signal heard
signal disk_given
signal changed

const CORRIDOR := &"PORT_CORRIDOR"
const DOCK := &"COMMON_DOCK"

var _gs: GameState = null
var _home := false
var _ship_reply := Callable()
var _place := Loc.t(DOCK)
var _talk: TalkLog
var _offered: Array[Dictionary] = []
var _at := ""
var _in_bay := false
var _disk_on_table := false


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_talk = TalkLog.new()
	_talk.chosen.connect(_on_chosen)
	_talk.changed.connect(_refresh)
	add_child(_talk)


func open(gs: GameState, home: bool, ship_reply: Callable) -> void:
	_gs = gs
	_home = home
	_ship_reply = ship_reply
	_at = ""
	_in_bay = false
	_disk_on_table = false
	_talk.clear()
	_talk.write_all(CrewTalk.arrive(_progress(), Calendar.day) if home else CrewTalk.ARRIVE_NOBODY)
	_offer(is_spent())


func resume() -> void:
	_offer()


func handle(event: InputEvent) -> bool:
	if Controls.menu_action(event) == &"menu_back":
		if _disk_on_table:
			return true
		Sfx.play("ui_back")
		leave_requested.emit()
		return true
	return _talk.handle(event)


func _offer(on_rest := false) -> void:
	_offered.clear()
	if _in_bay:
		_offered.append_array(MechBay.offers(_progress()))
		_talk.offer(_offered, 0)
		return
	if _home and _progress():
		var shown := CrewTalk.moments(_progress(), Calendar.day, is_in)
		CrewTalk.note_offered(_progress(), Calendar.day, shown)
		_offered.append_array(shown)
	var ship: String = _ship_reply.call() if _ship_reply.is_valid() else ""
	if ship != "":
		_offered.append({"id": "ship", "text": ship})
	_offered.append({
		"id": "rest", "text": CrewTalk.REST, "apart": true,
		"right": Loc.t(&"COMMON_END_DAY") if can_rest() else Loc.t(&"PORT_BATTERY_FULL"), "dim": not can_rest(),
	})
	_talk.offer(_offered, _offered.size() - 1 if on_rest else 0)


func _on_chosen(index: int) -> void:
	var m := _offered[index]
	if _in_bay:
		_on_bay_chosen(m)
		return
	match m["id"]:
		CrewTalk.TAKE_DISK["id"]:
			_disk_on_table = false
			_progress().flag(Progress.MANUAL_MARKED)
			disk_given.emit()
			return
		"ship":
			ship_requested.emit()
			return
		"rest":
			if can_rest():
				rest_requested.emit()
				return
			_talk.write(TalkLog.Kind.YOU, m["text"])
			_talk.write_all(CrewTalk.NOT_TIRED)
			_offer()
			return
		MechBay.ID:
			_in_bay = true
			_talk.write(TalkLog.Kind.YOU, m["text"])
			_talk.write_all(MechBay.enter_lines(_progress()))
			_offer()
			return
	_at = m["place"]
	_talk.write(TalkLog.Kind.YOU, m["text"])
	_talk.write_all(m["lines"])
	CrewTalk.hear(_progress(), Calendar.day, m["id"])
	heard.emit()
	if m["id"] == CrewTalk.DISK["id"]:
		_disk_on_table = true
		_offered.assign([CrewTalk.TAKE_DISK])
		_talk.offer(_offered)
		return
	_offer()


func _on_bay_chosen(m: Dictionary) -> void:
	_in_bay = m["id"] != MechBay.LEAVE["id"]
	_at = MechBay.PLACE
	_talk.write(TalkLog.Kind.YOU, m["text"])
	_talk.write_all(m["lines"])
	MechBay.do(_progress(), m["id"])
	heard.emit()
	_offer()


func is_in(who: String) -> bool:
	if who in CrewDays.BERTHS:
		var fleet := CrewFleet.find(get_tree()) if is_inside_tree() else null
		var s := fleet.ship(who) if fleet else null
		return s != null and s.is_docked()
	return true


func can_rest() -> bool:
	return _gs == null or _gs.cell.left < _gs.cell.capacity


func is_spent() -> bool:
	return _gs != null and _gs.cell.left <= 0.0


func _progress() -> Progress:
	return _gs.progress if _gs else null


func _refresh() -> void:
	if not _talk.busy():
		_at = MechBay.PLACE if _in_bay else ""
	_place = Loc.t(_at) if _at != "" else (Loc.t(CORRIDOR) if _home else Loc.t(DOCK))
	changed.emit()


func hint() -> String:
	return _talk.hint(Loc.t(&"COMMON_CONFIRM"), Loc.t(&"COMMON_LEAVE"))


func message() -> String:
	return _talk.message()


func aside() -> String:
	var out := Loc.t(&"COMMON_DAY_PADDED") % Calendar.day
	if _gs:
		out += "   " + Loc.t(&"PORT_BATTERY") % (Loc.t(&"PORT_SPENT") if is_spent() else "%d%%" % ceili(100.0 * _gs.cell.left / _gs.cell.capacity))
	return out


func talk() -> TalkLog:
	return _talk


func place() -> String:
	return _place
