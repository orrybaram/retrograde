class_name ShipLogPage
extends VBoxContainer

enum Kind { ALL, CONVOS, SYSTEM }

const MAX_ROWS := 200
const ROW_GAP := 20
const MESSAGE_GAP := 12
const SPEECH_GAP := 20.0
const TALK_GAP := 60.0
const EMPTY := &"LOG_NO_ENTRIES"

var kind := Kind.ALL
var scroll: ScrollContainer
var _rows: VBoxContainer
var _count := 0
var _at_end := true
var _at := 0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows = TerminalScreen.column()
	scroll = ScrollContainer.new()
	add_child(TerminalScreen.gap(ROW_GAP))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	scroll.custom_minimum_size.x = TerminalScreen.READ_WIDTH + TerminalScreen.CELL.x * 2.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	LogTab.style_scroll(scroll)
	scroll.add_child(_rows)
	scroll.get_v_scroll_bar().changed.connect(_settle)
	add_child(scroll)


func message() -> String:
	return (Loc.t(&"LOG_LINE_COUNT_ONE") if _count == 1 else Loc.t(&"LOG_LINE_COUNT")) % _count


func show_log(log: ShipLog, which: Kind) -> void:
	if which == kind and visible:
		_remember()
	else:
		_at_end = true
	kind = which
	visible = true
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.free()
	var entries: Array[Dictionary] = []
	if log:
		entries = log.entries.filter(func(e: Dictionary) -> bool: return is_kind(e, kind))
	_count = entries.size()
	if entries.is_empty():
		_rows.add_child(TerminalScreen.inset(TerminalScreen.text(Loc.t(EMPTY), Colors.TERM_DIM, TerminalScreen.READ)))
		return
	var day := 0
	var speech: VBoxContainer = null
	var last := {}
	for i in range(maxi(entries.size() - MAX_ROWS, 0), entries.size()):
		var entry := entries[i]
		var new_day: bool = entry["day"] > 0 and entry["day"] != day
		if new_day:
			day = entry["day"]
			if _rows.get_child_count() > 0:
				_rows.add_child(TerminalScreen.gap(ROW_GAP))
			_rows.add_child(_day_rule(day))
		elif not last.is_empty() and entry["at"] - last["at"] > TALK_GAP:
			_rows.add_child(TerminalScreen.gap(ROW_GAP * 2))
		elif entry["status"] == ShipLog.COMM or last["status"] == ShipLog.COMM:
			if not _continues(last, entry):
				_rows.add_child(TerminalScreen.gap(ROW_GAP))
		if new_day or not _continues(last, entry):
			speech = null
		if entry["status"] != ShipLog.COMM:
			_rows.add_child(_event(entry))
		else:
			if speech == null:
				speech = _speech(entry)
				_rows.add_child(TerminalScreen.inset(speech))
			else:
				speech.add_child(TerminalScreen.gap(MESSAGE_GAP))
			speech.add_child(_words(entry["name"]))
		last = entry
	_settle()


static func is_kind(entry: Dictionary, which: Kind) -> bool:
	return which == Kind.ALL or (entry["status"] == ShipLog.COMM) == (which == Kind.CONVOS)


func to_end() -> void:
	_at_end = true
	_settle()


static func _continues(last: Dictionary, entry: Dictionary) -> bool:
	return not last.is_empty() and last["status"] == ShipLog.COMM and entry["status"] == ShipLog.COMM \
		and last["source"] == entry["source"] and entry["at"] - last["at"] <= SPEECH_GAP


func _process(delta: float) -> void:
	if is_visible_in_tree() and LogTab.glide(scroll, delta):
		_remember()


func _remember() -> void:
	_at = scroll.scroll_vertical
	var bar := scroll.get_v_scroll_bar()
	_at_end = _at >= int(bar.max_value - bar.page)


func _settle() -> void:
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value) if _at_end else _at


func lines() -> PackedStringArray:
	var out := PackedStringArray()
	for row in _rows.get_children():
		var parts := _texts(row)
		if not parts.is_empty():
			out.append(" ".join(parts))
	return out


static func _texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if node is Label and not (node as Label).clip_text:
		out.append((node as Label).text)
	for child in node.get_children():
		out.append_array(_texts(child))
	return out


static func line_text(entry: Dictionary) -> String:
	if entry["status"] == ShipLog.COMM:
		return entry["name"]
	return "%s  %s" % [entry["name"], entry["value"]]


func _day_rule(day: int) -> Control:
	return TerminalScreen.inset(TerminalScreen.text(Loc.t(&"COMMON_DAY") % day, Colors.TERM_DIM, TerminalScreen.READ))


func _event(entry: Dictionary) -> Control:
	var bright: bool = entry["status"] in [ShipLog.WARN, ShipLog.ERR]
	return TerminalScreen.row("%s  %s" % [ShipLog.stamp(entry["at"]), entry["name"]], entry["value"], false,
		{"size": TerminalScreen.READ, "dots": true, "color": Colors.TERM_HIGH if bright else Colors.TERM})


func _speech(entry: Dictionary) -> VBoxContainer:
	var block := TerminalScreen.column()
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", TerminalScreen.READ)
	head.add_child(TerminalScreen.text(entry["source"], TalkLog.name_color(entry["source"]), TerminalScreen.READ))
	head.add_child(TerminalScreen.text(ShipLog.stamp(entry["at"]), Colors.TERM_DIM, TerminalScreen.READ))
	block.add_child(head)
	return block


func _words(text: String) -> Label:
	var words := TerminalScreen.text(text, Colors.TERM_HIGH, TerminalScreen.READ)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return words
