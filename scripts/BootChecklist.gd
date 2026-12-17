extends RefCounted
class_name BootChecklist

const THRUST := &"thrust"
const REVERSE := &"reverse_thrust"
const TURN_LEFT := &"turn_left"
const TURN_RIGHT := &"turn_right"
const SWEEP := &"sweep"
const CLAMP := &"clamp"
const STRAFE_LEFT := &"strafe_left"
const STRAFE_RIGHT := &"strafe_right"
const RELEASE := &"release"
const SEATED := &"seated"

const FLIGHT := "flight"
const SONAR := "sonar"
const MAGNET := "magnet"
const LATERAL := "lateral"
const LET_GO := "let_go"
const ORDER: Array[String] = [FLIGHT, SONAR, MAGNET, LATERAL, LET_GO]

const SECTIONS := {
	FLIGHT: {"head": &"DIAG_PROPULSION", "checks": [
		{"id": "thrust", "label": &"DIAG_THRUST", "keys": [&"thrust"], "all": [THRUST]},
		{"id": "reverse", "label": &"DIAG_REVERSE", "keys": [&"reverse_thrust"], "all": [REVERSE]},
		{"id": "turn", "label": &"DIAG_YAW", "keys": [&"turn_left", &"turn_right"], "all": [TURN_LEFT, TURN_RIGHT]},
	]},
	SONAR: {"head": &"DIAG_SONAR", "checks": [
		{"id": "sweep", "label": &"DIAG_SWEEP", "keys": [&"action"], "all": [SWEEP], "hold": true},
	]},
	MAGNET: {"head": &"DIAG_CLAMP", "range": &"DIAG_LUG", "checks": [
		{"id": "clamp", "label": &"DIAG_ENGAGE", "keys": [&"action"], "all": [CLAMP], "hold": true},
	]},
	LATERAL: {"head": &"DIAG_RCS", "checks": [
		{"id": "strafe", "label": &"DIAG_STRAFE", "keys": [&"strafe_left", &"strafe_right"], "all": [STRAFE_LEFT, STRAFE_RIGHT]},
	]},
	LET_GO: {"head": &"DIAG_MOUNT", "range": &"DIAG_SEAT", "checks": [
		{"id": "release", "label": &"DIAG_INSTALL", "keys": [&"action"], "any": [SEATED], "hold": true},
	]},
}

const RANGE_UNKNOWN := "--"
const IN_RANGE := &"DIAG_IN_RANGE"
const NAV := [&"DIAG_NAV", &"DIAG_ONLINE"]

const CONTACT := [&"DIAG_CONTACT", &"FREIGHT_GENERIC"]
const TITLE := &"DIAG_MANUAL_DIAGNOSTIC"
const RESULT := [&"DIAG_DIAGNOSTIC", &"DIAG_PASS"]
const INTRO := "intro"
const PASSED := "passed"

const LABEL_COL := 14
const KEY_COL := 14
const STAMP_WAIT := "[ -- ]"
const STAMP_OK := &"COMMON_STAMP_OK"
const HOLD_CELLS := 4
const CURSOR := "█"
const CURSOR_HZ := 2.0

const TYPE_RATE := 55.0
const STAMP_DELAY := 0.25
const NUDGE_AFTER := 7.0
const NUDGE_EVERY := 6.0
const NUDGE_FOR := 1.4
const CLEAR_DELAY := 2.0
const COMPLETE_HOLD := 3.5

enum Kind { BLANK, HEAD, CHECK, FIELD, TITLE }

var time := 0.0
var hold_progress := 0.0
var _rows: Array[Dictionary] = []
var _used := {}
var _open := {}
var _done := {}
var typed_chars := 0
var _cleared := {}
var _contact := false
var _nav := false
var _contact_at := -1.0
var _complete_at := -1.0
var _label_of: Callable


func _init(label_of := Callable()) -> void:
	_label_of = label_of if label_of.is_valid() else Controls.label
	_add(Kind.TITLE, INTRO, Loc.t(TITLE))


func open(section: String) -> void:
	if _open.has(section) or not SECTIONS.has(section):
		return
	_open[section] = true
	if not _rows.is_empty():
		_add(Kind.BLANK, section)
	_add(Kind.HEAD, section, Loc.t(SECTIONS[section]["head"]))
	for c in SECTIONS[section]["checks"]:
		var row := _add(Kind.CHECK, section)
		row["check"] = c
	if SECTIONS[section].has("range"):
		_add_field(section, Loc.t(SECTIONS[section]["range"]), RANGE_UNKNOWN, Colors.TERM_DIM)["range"] = true
	if section == SONAR and _contact:
		_add_contact()


func set_range(section: String, value: String, ink: Color) -> void:
	for row in _rows:
		if row["section"] != section:
			continue
		if row.get("range", false):
			row["value"] = value
			row["ink"] = ink
		elif row["kind"] == Kind.CHECK:
			if value != Loc.t(IN_RANGE):
				row.erase("armed_at")
			elif not row.has("armed_at"):
				row["armed_at"] = time


func range_value(section: String) -> String:
	for row in _rows:
		if row["section"] == section and row.get("range", false):
			return row["value"]
	return ""


func nav_online() -> void:
	if _nav:
		return
	_nav = true
	var at := 0
	for i in _rows.size():
		if _rows[i]["section"] == INTRO:
			at = i + 1
	var row := _add_field(INTRO, Loc.t(NAV[0]), Loc.t(NAV[1]), Colors.NAV, true)
	_rows.erase(row)
	_rows.insert(at, row)


func is_nav_online() -> bool:
	return _nav


func restore(passed: Array[String]) -> void:
	for section in ORDER:
		if not section in passed:
			continue
		_open[section] = true
		_cleared[section] = true
		for c in SECTIONS[section]["checks"]:
			_done[c["id"]] = time
		var row := _add_field(PASSED, Loc.t(SECTIONS[section]["head"]), Loc.t(STAMP_OK), Colors.SUCCESS)
		row["shown"] = _text_of(row).length()
		row["reached"] = true


func cleared_sections() -> Array[String]:
	var out: Array[String] = []
	for section in ORDER:
		if _cleared.has(section):
			out.append(section)
	return out


func is_open(section: String) -> bool:
	return _open.has(section)


func is_live(section: String) -> bool:
	if _cleared.has(section):
		return true
	for row in _rows:
		if row["section"] == section and row["kind"] == Kind.HEAD:
			return row["shown"] >= _text_of(row).length()
	return false


func use(mark: StringName) -> void:
	_used[mark] = true


func is_used(mark: StringName) -> bool:
	return _used.has(mark)


func is_done(check_id: String) -> bool:
	return _done.has(check_id)


func stamped() -> int:
	return _done.size()


func is_cleared(section: String) -> bool:
	return _cleared.has(section)


func contact() -> void:
	if _contact:
		return
	_contact = true
	_contact_at = time
	if _open.has(SONAR) and not _cleared.has(SONAR):
		_add_contact()


func tick(dt: float) -> void:
	time += dt
	for row in _rows:
		row["reached"] = true
		var length := _text_of(row).length()
		if row["shown"] < length:
			var was := int(row["shown"])
			row["shown"] = minf(row["shown"] + TYPE_RATE * dt, length)
			typed_chars += int(row["shown"]) - was
			break
	for row in _rows:
		if row["kind"] != Kind.CHECK or _done.has(row["check"]["id"]):
			continue
		if not _typed(row) or time - row["typed_at"] < STAMP_DELAY:
			continue
		if _passes(row["check"]):
			_done[row["check"]["id"]] = time
	_clear_finished()
	if _complete_at < 0.0 and _all_cleared():
		_complete_at = time
		_rows.assign(_rows.filter(func(r: Dictionary) -> bool: return r["kind"] == Kind.TITLE or r["section"] == PASSED))
		_add(Kind.BLANK, "")
		_add_field("", Loc.t(RESULT[0]), Loc.t(RESULT[1]), Colors.SUCCESS)


func is_complete() -> bool:
	return _complete_at >= 0.0


func is_finished() -> bool:
	if not is_complete() or not _typed(_rows[-1]):
		return false
	return time - _rows[-1]["typed_at"] >= COMPLETE_HOLD


func render() -> String:
	return _render(true)


func plain() -> String:
	return _render(false)


func _add(kind: Kind, section: String, text := "") -> Dictionary:
	var row := {"kind": kind, "section": section, "text": text, "shown": 0.0, "born": time, "typed_at": -1.0}
	_rows.append(row)
	return row


func _add_contact() -> void:
	var at := _rows.size()
	for i in _rows.size():
		if _rows[i]["kind"] == Kind.CHECK and _rows[i]["check"]["id"] == "sweep":
			at = i + 1
	var row := _add_field(SONAR, Loc.t(CONTACT[0]), Loc.t(CONTACT[1]), Colors.TEXT)
	_rows.erase(row)
	_rows.insert(at, row)


func _add_field(section: String, name: String, value: String, ink: Color, aside := false) -> Dictionary:
	var row := _add(Kind.FIELD, section, name)
	row["value"] = value
	row["ink"] = ink
	row["aside"] = aside
	return row


func _typed(row: Dictionary) -> bool:
	if row["typed_at"] < 0.0 and row["shown"] >= _text_of(row).length():
		row["typed_at"] = time
	return row["typed_at"] >= 0.0


func _passes(check: Dictionary) -> bool:
	if check.has("any"):
		return check["any"].any(func(m: StringName) -> bool: return _used.has(m))
	return check["all"].all(func(m: StringName) -> bool: return _used.has(m))


func _clear_finished() -> void:
	for section in ORDER:
		if not _open.has(section) or _cleared.has(section):
			continue
		var last := -1.0
		var all_done := true
		for c in SECTIONS[section]["checks"]:
			if not _done.has(c["id"]):
				all_done = false
				break
			last = maxf(last, _done[c["id"]])
		if section == SONAR and _contact:
			var contact := _rows.filter(func(r: Dictionary) -> bool: return r["kind"] == Kind.FIELD and r["section"] == SONAR)
			if not contact.is_empty() and not _typed(contact[0]):
				continue
			last = maxf(last, contact[0]["typed_at"] if not contact.is_empty() else _contact_at)
		if not all_done or time - last < CLEAR_DELAY:
			continue
		_cleared[section] = true
		_rows.assign(_rows.filter(func(r: Dictionary) -> bool: return r["section"] != section))
		var at := 0
		for i in _rows.size():
			if _rows[i]["section"] in [INTRO, PASSED]:
				at = i + 1
		var row := _add_field(PASSED, Loc.t(SECTIONS[section]["head"]), Loc.t(STAMP_OK), Colors.SUCCESS)
		_rows.erase(row)
		_rows.insert(at, row)


func _all_cleared() -> bool:
	return ORDER.all(func(s: String) -> bool: return _cleared.has(s))


func _segments(row: Dictionary) -> Array:
	match row["kind"]:
		Kind.BLANK:
			return []
		Kind.HEAD:
			return [[row["text"], Colors.TERM_DIM]]
		Kind.TITLE:
			return [[row["text"], Colors.TERM]]
		Kind.FIELD:
			var runs := field(row["text"], row["value"], row["ink"])
			if row.get("aside", false):
				runs[0][1] = Colors.TERM_DIM
				runs[1][1] = Colors.TERM_DIM
			return runs
	var c: Dictionary = row["check"]
	var done := _done.has(c["id"])
	var ink := Colors.TERM_DIM if done or not _armed(row) else Colors.TERM
	var name := Loc.t(c["label"])
	var out: Array = [
		[name + " ", ink],
		[".".repeat(maxi(LABEL_COL - name.length() - 1, 0)) + " ", Colors.TERM_DIM],
	]
	var key_len := 0
	if c.get("hold", false):
		out.append([Loc.t(&"DIAG_HOLD") + " ", ink])
		key_len += out[-1][0].length()
	for action in c["keys"]:
		var key := "[%s]" % _label_of.call(action)
		var spent := done or _used.has(action) or not _armed(row)
		out.append([key, Colors.TERM_DIM if spent else Colors.TERM])
		key_len += key.length()
	out.append([" ".repeat(maxi(1, KEY_COL - key_len)), Colors.TERM_DIM])
	if done:
		out.append([Loc.t(STAMP_OK), Colors.SUCCESS])
	elif c.get("hold", false) and hold_progress > 0.0:
		out.append([hold_meter(hold_progress), Colors.TERM])
	else:
		out.append([STAMP_WAIT, Colors.TERM_DIM])
	return out


static func field(name: String, value: String, ink: Color) -> Array:
	var width := LABEL_COL + KEY_COL + Loc.t(STAMP_OK).length()
	var dots := maxi(2, width - name.length() - value.length() - 2)
	return [[name + " ", Colors.TERM], [".".repeat(dots) + " ", Colors.TERM_DIM], [value, ink]]


func _text_of(row: Dictionary) -> String:
	var s := ""
	for seg in _segments(row):
		s += seg[0]
	return s


static func hold_meter(progress: float) -> String:
	var filled := clampi(roundi(progress * HOLD_CELLS), 0, HOLD_CELLS)
	return "[" + "█".repeat(filled) + "·".repeat(HOLD_CELLS - filled) + "]"


func _armed(row: Dictionary) -> bool:
	return not SECTIONS[row["section"]].has("range") or row.has("armed_at")


func _nudging(row: Dictionary) -> bool:
	if row["kind"] != Kind.CHECK or _done.has(row["check"]["id"]) or not _armed(row):
		return false
	var waited: float = time - row.get("armed_at", row["born"])
	return waited > NUDGE_AFTER and fmod(waited - NUDGE_AFTER, NUDGE_EVERY) < NUDGE_FOR \
		and int(time * 5.0) % 2 == 0


func _render(bbcode: bool) -> String:
	var lines: PackedStringArray = []
	var cursor_on := fmod(time * CURSOR_HZ, 2.0) < 1.0
	var typist: Dictionary = {}
	for row in _rows:
		var typing: bool = row["shown"] < _text_of(row).length()
		if not typist.is_empty() and (typing or not row.get("reached", false)):
			continue
		if typing:
			typist = row
		var budget := int(row["shown"]) if typing else 1 << 30
		var line := ""
		var nudge := _nudging(row)
		for seg in _segments(row):
			if budget <= 0:
				break
			var part: String = seg[0].substr(0, budget)
			budget -= part.length()
			var ink: Color = Colors.TERM_DIM if nudge else seg[1]
			line += "[color=#%s]%s[/color]" % [Colors.hex(ink), _escape(part)] if bbcode else part
		if typing or (row == _rows[-1] and is_complete() and cursor_on):
			line += "[color=#%s]%s[/color]" % [Colors.hex(Colors.TERM), CURSOR] if bbcode else CURSOR
		lines.append(line)
	return "\n".join(lines)


static func _escape(s: String) -> String:
	return s.replace("[", "\u0001").replace("]", "[rb]").replace("\u0001", "[lb]")
