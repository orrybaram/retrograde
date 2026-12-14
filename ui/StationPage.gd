extends VBoxContainer
class_name StationPage

## Docked at a port, told as MOSS's page is (TraderPage): a line of scene as the pilot comes
## aboard, then numbered replies on a TalkLog. At SRV-7 the first of them are the day's moments
## with the crew (CrewTalk), at most two, each one short exchange that ends back in the
## corridor. Then the ship, with a Component to fit or take off, "Head back out", and set apart
## under a rule the one that ends the day. ESC leaves any time.
##
## The mechanical bay (MechBay) is a moment the pilot walks about in: its own replies, until they
## go back to the corridor or find what is there.
##
## SpacePortDialogue opens it (`open`, or `resume` back from the ship), passes it the keys
## (`handle`) and shows where it is, the day and battery, and its message and keys round it
## (`place`, `aside`, `message`, `hint`) whenever they change (`changed`).

signal leave_requested
signal rest_requested
## The pilot wants the ship's page (ShipPage).
signal ship_requested
## A moment was read (SpacePortDialogue saves).
signal heard
signal changed

const CORRIDOR := "CORRIDOR"
const DOCK := "DOCK"

var _gs: GameState = null
## Whether this is SRV-7, where the crew are.
var _home := false
## () -> the ship reply's text, or "" for none.
var _ship_reply := Callable()
var _place := DOCK
var _talk: TalkLog
## The replies up, each {"id", "text"} with a moment's own keys.
var _offered: Array[Dictionary] = []
## The part of the ship the exchange typing out is in ("" in the corridor).
var _at := ""
## Whether the pilot is in the mechanical bay, its replies up in place of the corridor's.
var _in_bay := false


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_talk = TalkLog.new()
	_talk.chosen.connect(_on_chosen)
	_talk.changed.connect(_refresh)
	add_child(_talk)


## Comes aboard. `home`: this is SRV-7, and running. `ship_reply`: see _ship_reply.
func open(gs: GameState, home: bool, ship_reply: Callable) -> void:
	_gs = gs
	_home = home
	_ship_reply = ship_reply
	_at = ""
	_in_bay = false
	_talk.clear()
	_talk.write_all(CrewTalk.arrive(_progress(), Calendar.day) if home else CrewTalk.ARRIVE_NOBODY)
	_offer(is_spent())


## Back from the ship's page, the talk as it was left.
func resume() -> void:
	_offer()


## The keys, while it is up. Returns whether it took the event.
func handle(event: InputEvent) -> bool:
	if Controls.menu_action(event) == &"menu_back":
		Sfx.play("ui_back")
		leave_requested.emit()
		return true
	return _talk.handle(event)


## Puts the replies up, the cursor on turning in if `on_rest`.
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
	_offered.append({"id": "out", "text": CrewTalk.OUT})
	# Last, and set apart: the one that ends the day
	_offered.append({
		"id": "rest", "text": CrewTalk.REST, "apart": true,
		"right": "END DAY" if can_rest() else "BATTERY FULL", "dim": not can_rest(),
	})
	_talk.offer(_offered, _offered.size() - 1 if on_rest else 0)


func _on_chosen(index: int) -> void:
	var m := _offered[index]
	if _in_bay:
		_on_bay_chosen(m)
		return
	match m["id"]:
		"out":
			leave_requested.emit()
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
	# Read before it has typed out: leaving half way through doesn't bring it back
	CrewTalk.hear(_progress(), Calendar.day, m["id"])
	heard.emit()
	_offer()


## `m` done in the bay. Finding the disc ends it, and counts as one of the day's moments.
func _on_bay_chosen(m: Dictionary) -> void:
	_in_bay = not m["id"] in [MechBay.LEAVE["id"], MechBay.LOAD["id"]]
	_at = MechBay.PLACE
	_talk.write(TalkLog.Kind.YOU, m["text"])
	_talk.write_all(m["lines"])
	MechBay.do(_progress(), m["id"])
	if m["id"] == MechBay.LOAD["id"]:
		CrewTalk.hear(_progress(), Calendar.day, MechBay.ID)
	heard.emit()
	_offer()


## Whether `who` is aboard: always the Foreman and Bex, who don't fly, and the others while
## their ship is on its pad.
func is_in(who: String) -> bool:
	if who in CrewDays.BERTHS:
		var fleet := CrewFleet.find(get_tree()) if is_inside_tree() else null
		var s := fleet.ship(who) if fleet else null
		return s != null and s.is_docked()
	return true


## REST is only offered once some of the battery is spent, so a fresh pilot can't end the day
## by accident.
func can_rest() -> bool:
	return _gs == null or _gs.cell.left < _gs.cell.capacity


## Nothing left in the battery but its reserve.
func is_spent() -> bool:
	return _gs != null and _gs.cell.left <= 0.0


func _progress() -> Progress:
	return _gs.progress if _gs else null


func _refresh() -> void:
	if not _talk.busy():
		_at = MechBay.PLACE if _in_bay else ""
	_place = _at if _at != "" else (CORRIDOR if _home else DOCK)
	changed.emit()


## The key hint for what is up now.
func hint() -> String:
	return _talk.hint("CONFIRM", "LEAVE")


func message() -> String:
	return _talk.message()


## The day and what is left of the battery.
func aside() -> String:
	var out := "DAY %03d" % Calendar.day
	if _gs:
		out += "   BATTERY %s" % ("SPENT" if is_spent() else "%d%%" % ceili(100.0 * _gs.cell.left / _gs.cell.capacity))
	return out


## The talk, for asking what is said and offered.
func talk() -> TalkLog:
	return _talk


## The part of the ship named at the top.
func place() -> String:
	return _place
