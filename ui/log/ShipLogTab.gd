class_name ShipLogTab
extends LogTab

## The Log's first tab: the ship's log (ShipLog), read top to bottom, oldest first, opening at
## the newest line. Radio talk reads as a transcript: one speaker's lines in a row sit under
## their name and the time, in their colour. Ship events are quiet one-line rows between, a
## dot carrying the status. A rule names each day; an entry from a save that kept no day
## gets none. UP and DOWN scroll. Only the newest MAX_ROWS entries are listed.

const TEXT_SIZE := TerminalWindow.SMALL_SIZE * 2
const SMALL_SIZE := TerminalWindow.HEADER_SIZE
const MAX_ROWS := 200
const SCROLL_STEP := 120
const DOT := 9.0
const LINE_SPACING := 8
## How long a line can trail the same speaker's last and still sit under the same name.
const SPEECH_GAP := 20.0
## A longer silence than this starts a new conversation, set further apart.
const TALK_GAP := 60.0
const EMPTY := "NO ENTRIES"

var gs: GameState = null
var _rows: VBoxContainer
var _scroll: ScrollContainer
## Where the list should sit once its wrapped lines have been laid out: at its end, or at _at.
var _at_end := true
var _at := 0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows = _column(22)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	LogTab.style_scroll(_scroll)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 60)
	margin.add_child(_rows)
	_scroll.add_child(margin)
	_scroll.get_v_scroll_bar().changed.connect(_settle)
	add_child(_scroll)


static func _column(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", separation)
	return box


func tab_title() -> String:
	return "LOG"


func hint() -> String:
	return "[%s] SCROLL   %s" % [Controls.nav_label(), shell_keys()]


func on_shown() -> void:
	_at_end = true
	_settle()


func refresh() -> void:
	_remember()
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.free()
	var log := gs.ship_log if gs else null
	if log == null or log.entries.is_empty():
		_rows.add_child(TerminalWindow.label(EMPTY, TEXT_SIZE, Colors.PRIMARY_DIM))
		return
	var day := 0
	var speech: VBoxContainer = null
	var last := {}
	for i in range(maxi(log.entries.size() - MAX_ROWS, 0), log.entries.size()):
		var entry := log.entries[i]
		var new_day: bool = entry["day"] > 0 and entry["day"] != day
		if new_day:
			day = entry["day"]
			if _rows.get_child_count() > 0:
				_rows.add_child(Control.new())
			_rows.add_child(_day_rule(day))
		elif not last.is_empty() and entry["at"] - last["at"] > TALK_GAP:
			_rows.add_child(Control.new())
		if new_day or not _continues(last, entry):
			speech = null
		if entry["status"] != ShipLog.COMM:
			_rows.add_child(_event(entry))
		else:
			if speech == null:
				speech = _speech(entry)
				_rows.add_child(speech)
			speech.add_child(_words(entry["name"]))
		last = entry


## Whether `entry` is the same speaker carrying straight on from `last`.
static func _continues(last: Dictionary, entry: Dictionary) -> bool:
	return not last.is_empty() and last["status"] == ShipLog.COMM and entry["status"] == ShipLog.COMM \
		and last["source"] == entry["source"] and entry["at"] - last["at"] <= SPEECH_GAP


func handle_action(action: StringName) -> bool:
	match action:
		&"menu_up":
			_scroll_by(-SCROLL_STEP)
			return true
		&"menu_down":
			_scroll_by(SCROLL_STEP)
			return true
	return false


func _scroll_by(step: int) -> void:
	_scroll.scroll_vertical += step
	_remember()


## Where the list sits now, however it got there: the wheel moves it without an action.
func _remember() -> void:
	_at = _scroll.scroll_vertical
	var bar := _scroll.get_v_scroll_bar()
	_at_end = _at >= int(bar.max_value - bar.page)


## Lines wrap after they are added, which changes how long the list is: put it back where it
## was, or at its end, each time that happens.
func _settle() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value) if _at_end else _at


## The text of every listed block, as the player reads it (for tests).
func lines() -> PackedStringArray:
	var out := PackedStringArray()
	for row in _rows.get_children():
		var parts := _texts(row)
		if not parts.is_empty():
			out.append(" ".join(parts))
	return out


static func _texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		out.append_array(_texts(child))
	return out


static func line_text(entry: Dictionary) -> String:
	if entry["status"] == ShipLog.COMM:
		return entry["name"]
	return "%s  %s" % [entry["name"], entry["value"]]


static func _row(separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", separation)
	return row


func _day_rule(day: int) -> Control:
	var row := _row(16)
	row.add_child(TerminalWindow.label("DAY %d" % day, SMALL_SIZE, Colors.PRIMARY))
	var line := TerminalWindow.rule()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row


func _event(entry: Dictionary) -> Control:
	var row := _row(16)
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(DOT, DOT)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.color = ShipLog.status_color(entry["status"])
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	row.add_child(TerminalWindow.label(ShipLog.stamp(entry["at"]), SMALL_SIZE, Colors.HULL_LIGHT))
	row.add_child(TerminalWindow.label(entry["name"], SMALL_SIZE, Colors.HULL_LIGHT))
	row.add_child(TerminalWindow.label(entry["value"], SMALL_SIZE, Colors.TEXT_SECONDARY))
	return row


func _speech(entry: Dictionary) -> VBoxContainer:
	var block := _column(14)
	var head := _row(18)
	head.add_child(TerminalWindow.label(entry["source"], SMALL_SIZE, CrewChannel.callsign_color(entry["source"])))
	head.add_child(TerminalWindow.label(ShipLog.stamp(entry["at"]), SMALL_SIZE, Colors.HULL_LIGHT))
	block.add_child(head)
	return block


func _words(text: String) -> Label:
	var words := TerminalWindow.label(text, TEXT_SIZE, Colors.TEXT)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_constant_override("line_spacing", LINE_SPACING)
	return words
