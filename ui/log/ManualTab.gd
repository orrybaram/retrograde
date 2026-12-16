class_name ManualTab
extends PagedTab

## The Log's SHIP tab: the ship's handbook (Manual). Its pages down the left under their
## sections, as RecordsTab lists its Records, the one the cursor is on beside them as a checklist (item, dotted leader, action), and that page's
## drawing (ManualFigure) at the right. What a page
## blacks out is drawn as bars and is nowhere in the text.
##
## A page under the service lock says so, and CONFIRM on it brings the lock up over the tab
## (ServiceLock). It holds every key until it is put away; the right key clears the page for good,
## with some ceremony (UnlockShow).

## The list, just the longest title wide: the drawing needs its room, and the page the rest.
const PAGES_WIDTH := 260.0

const STEP_GAP := 4
## Between wrapped lines, so the bars on one don't run into those on the next.
const LINE_GAP := 4
## Between the parts of a page: tight enough that the regulator's fits without scrolling.
const PART_GAP := 12
const CAUTION_PAD := 8.0

var gs: GameState = null

var _cursor := 0
var _figure: ManualFigure
var _lock: ServiceLock
var _pen: ManualPen
var _show: UnlockShow
## The page's name, as drawn now.
var _title: RichTextLabel
## The list's row for the page the cursor is on.
var _row: Control


func _init() -> void:
	super()
	_detail.add_theme_constant_override("separation", PART_GAP)
	_scroll.custom_minimum_size.x = PAGES_WIDTH
	_columns.add_child(TerminalScreen.rule(true))
	_figure = ManualFigure.new()
	_columns.add_child(_figure)
	# The lock lies over the page and its list: a MarginContainer stacks its children
	var stack := MarginContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	remove_child(_columns)
	stack.add_child(_columns)
	_pen = ManualPen.new(_figure)
	stack.add_child(_pen)
	_lock = ServiceLock.new()
	_lock.accepted.connect(_on_key_accepted)
	_lock.closed.connect(func() -> void: foot_changed.emit())
	stack.add_child(_lock)
	_show = UnlockShow.new()
	_show.cleared.connect(_on_cleared)
	stack.add_child(_show)
	add_child(stack)


func tab_title() -> String:
	return "SHIP"


## The page the cursor is on ("4.3"). For tests and playtests.
func selected_id() -> String:
	return _pages()[_cursor]["id"]


## The service lock over the page, for tests and playtests.
func lock() -> ServiceLock:
	return _lock


## The page clearing, for tests and playtests.
func unlock_show() -> UnlockShow:
	return _show


func holds_keys() -> bool:
	return _lock.is_open() or _show.is_playing()


func message() -> String:
	if _lock.is_open():
		return ""
	return super() if can_scroll() else "PAGE %d OF %d" % [_cursor + 1, _pages().size()]


func hint() -> String:
	if _lock.is_open():
		return _lock.hint()
	if _locked():
		return "%s SERVICE KEY   %s" % [Controls.label(&"menu_accept"), super()]
	return super()


func on_hidden() -> void:
	_show.stop()
	_lock.close()


func refresh() -> void:
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	var at := _page.scroll_vertical
	_redraw()
	_page.scroll_vertical = at


func handle_action(action: StringName) -> bool:
	if _show.is_playing():
		_show.skip()
		return true
	if _lock.is_open():
		return _lock.handle_action(action)
	if action == &"menu_accept" and _locked():
		Sfx.play("ui_select")
		_lock.open(Manual.key_columns(gs.progress if gs else null))
		return true
	if action != &"menu_up" and action != &"menu_down":
		return false
	_show.stop()
	_cursor = posmod(_cursor + (1 if action == &"menu_down" else -1), _pages().size())
	Sfx.play("ui_move")
	_redraw()
	return true


func _redraw() -> void:
	_clear(_list)
	_clear(_detail)
	_page.scroll_vertical = 0
	var progress := gs.progress if gs else null
	var section := ""
	var pages := _pages()
	_cursor = mini(_cursor, pages.size() - 1)
	for i in pages.size():
		var p := pages[i]
		if p["section"] != section:
			section = p["section"]
			_list.add_child(TerminalScreen.gap(MARGIN))
			_list.add_child(TerminalScreen.row(section.trim_prefix("SECTION "), "", false,
				{"size": TerminalScreen.SMALL, "color": Colors.TERM_DIM}))
		var title := Manual.shown(p.get("row", p["title"]), Manual.is_dark(p, progress))
		var row := TerminalScreen.row("%s %s" % [p["id"], title], "", i == _cursor,
			{"size": TerminalScreen.SMALL, "indent": 2, "color": Colors.TERM})
		_list.add_child(row)
		if i == _cursor:
			_row = row
	var page := pages[_cursor]
	var dark := Manual.is_dark(page, progress) or _show.is_dark()
	var say := func(key: String) -> String: return Manual.shown(page[key], dark)
	var head := TerminalScreen.column()
	head.add_child(_text(say.call("section"), Colors.TERM_DIM, TerminalScreen.SMALL))
	_title = _text(say.call("title"), Colors.TERM_HIGH)
	head.add_child(_title)
	if page.has("intro"):
		head.add_child(_text(say.call("intro"), Colors.TERM_DIM, TerminalScreen.SMALL))
	_detail.add_child(head)
	var checks := TerminalScreen.column(STEP_GAP)
	for stat: Array in page.get("stats", []):
		checks.add_child(_check("", stat[0], stat[1]))
	for i in page["checks"].size():
		var check: Array = page["checks"][i]
		checks.add_child(_check(str(i + 1), Manual.shown(check[0], dark), Manual.shown(check[1], dark) if check.size() > 1 else ""))
	_detail.add_child(checks)
	if page.has("caution"):
		_detail.add_child(_caution(say.call("caution")))
	var marked: RichTextLabel = null  # what the pen on the page starts from
	if page.has("rating"):
		var rating := _check("", page["rating"][0], page["rating"][1])
		marked = rating.get_child(-1)
		_detail.add_child(rating)
	if page.has("note"):
		var note := HBoxContainer.new()
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.add_theme_constant_override("separation", int(TerminalScreen.CELL.x / 2.0))
		var word := TerminalScreen.text("NOTE", Colors.TERM_DIM, TerminalScreen.SMALL)
		word.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		note.add_child(word)
		var said := _text(say.call("note"), Colors.TERM, TerminalScreen.SMALL)
		note.add_child(said)
		if marked == null:
			marked = said
		_detail.add_child(note)
	if Manual.is_locked(page, progress):
		_detail.add_child(_locked_line())
	_figure.show_page(page["id"], dark)
	_pen.mark(page["id"] if Manual.is_marked(page, progress) else "", marked)


func _pages() -> Array[Dictionary]:
	return Manual.pages(gs.progress if gs else null)


## The pen on the page, for tests and playtests.
func pen() -> ManualPen:
	return _pen


func _locked() -> bool:
	return Manual.is_locked(_pages()[_cursor], gs.progress if gs else null)


## The key went in: the page is clean for good, and the show takes the lock and the bars away.
func _on_key_accepted() -> void:
	_show.start(_lock, _detail, _figure, func() -> Array: return [_title, _row])
	if gs:
		gs.progress.flag(Progress.SERVICE_KEY)


func _on_cleared() -> void:
	_lock.lift(1.0)
	_redraw()
	foot_changed.emit()


## Under a locked page: that it is, and the key that opens its lock.
func _locked_line() -> Control:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", int(TerminalScreen.CELL.x / 2.0))
	line.add_child(TerminalScreen.text("SECTION LOCKED.", Colors.TERM_HIGH, TerminalScreen.SMALL))
	var key := PanelContainer.new()
	var box := TerminalScreen.fill(Color.TRANSPARENT)
	box.border_color = Colors.TERM_DIM
	box.set_border_width_all(int(TerminalScreen.RULE))
	box.content_margin_left = CAUTION_PAD
	box.content_margin_right = CAUTION_PAD
	key.add_theme_stylebox_override("panel", box)
	key.add_child(TerminalScreen.text(Controls.label(&"menu_accept"), Colors.TERM, TerminalScreen.SMALL))
	line.add_child(TerminalScreen.clickable(key, func() -> void:
		handle_action(&"menu_accept")
		foot_changed.emit()))
	line.add_child(TerminalScreen.text("SERVICE KEY", Colors.TERM_DIM, TerminalScreen.SMALL))
	return line


## One line of a checklist: its number, the item, a dotted leader, and what to do with it. With no
## `action` it is a step and nothing more; with no `number`, a rating or a stat.
func _check(number: String, item: String, action: String) -> Control:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", int(TerminalScreen.CELL.x / 2.0))
	if number != "":
		line.add_child(TerminalScreen.text(number, Colors.TERM_DIM, TerminalScreen.SMALL))
	line.add_child(_text(item, Colors.TERM_HIGH if number != "" else Colors.TERM_DIM, TerminalScreen.SMALL, false))
	if action == "":
		return line
	var leader := TerminalScreen.text(".".repeat(200), Colors.TERM_DIM, TerminalScreen.SMALL)
	leader.clip_text = true
	leader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(leader)
	line.add_child(_text(action, Colors.TERM_HIGH, TerminalScreen.SMALL, false))
	return line


## A CAUTION: boxed, its word on a bar.
func _caution(what: String) -> Control:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color.TRANSPARENT
	frame.border_color = Colors.TERM
	frame.set_border_width_all(int(TerminalScreen.RULE))
	frame.set_content_margin_all(CAUTION_PAD)
	box.add_theme_stylebox_override("panel", frame)
	var inside := TerminalScreen.column(STEP_GAP)
	var word := PanelContainer.new()
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	word.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var bar := TerminalScreen.fill(Colors.TERM_BAR)
	bar.content_margin_left = CAUTION_PAD
	bar.content_margin_right = CAUTION_PAD
	word.add_theme_stylebox_override("panel", bar)
	word.add_child(TerminalScreen.text("CAUTION", Colors.TERM_INK, TerminalScreen.SMALL))
	inside.add_child(word)
	inside.add_child(_text(what, Colors.TERM_HIGH, TerminalScreen.READ))
	box.add_child(inside)
	return box


## `what` as Manual.shown gives it, its bars (the font's solid block) in their own colour.
## `wraps` off: one line, as wide as it is.
func _text(what: String, color: Color, font_size := TerminalScreen.LARGE, wraps := true) -> RichTextLabel:
	var line := TerminalScreen.prose(font_size)
	if not wraps:
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	line.add_theme_constant_override("line_separation", LINE_GAP)
	line.add_theme_color_override("default_color", color)
	var bars := RegEx.create_from_string(Manual.BAR + "+")
	line.text = bars.sub(TerminalScreen.plain(what), TerminalScreen.ink("$0", ManualFigure.BAR_COLOR), true)
	return line
