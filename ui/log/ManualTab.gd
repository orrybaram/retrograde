class_name ManualTab
extends PagedTab

const PAGES_WIDTH := 260.0

const STEP_GAP := 4
const LINE_GAP := 4
const PART_GAP := 12
const CAUTION_PAD := 8.0
const GLOW_FILM := 0.37
const GLOW_INSET := 5.0
const GLOW_GROUND := 0.42

var gs: GameState = null

var _cursor := 0
var _figure: ManualFigure
var _lock: ServiceLock
var _pen: ManualPen
var _show: UnlockShow
var _install: DiskInstall
var _from_moss := false
var _title: RichTextLabel
var _row: Control
var _new_rows: Array[Control] = []
var _glow_time := 0.0
var _glowing := false


func _init() -> void:
	super()
	_detail.add_theme_constant_override("separation", PART_GAP)
	_scroll.custom_minimum_size.x = PAGES_WIDTH
	_columns.add_child(TerminalScreen.rule(true))
	_figure = ManualFigure.new()
	_columns.add_child(_figure)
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
	_install = DiskInstall.new()
	_install.said.connect(func() -> void: foot_changed.emit())
	_install.finished.connect(_on_installed)
	stack.add_child(_install)
	_pen.written.connect(func() -> void: foot_changed.emit())
	add_child(stack)


func tab_title() -> String:
	return Loc.t(&"MANUAL_TAB")


func selected_id() -> String:
	return _pages()[_cursor]["id"]


func lock() -> ServiceLock:
	return _lock


func unlock_show() -> UnlockShow:
	return _show


func disk() -> DiskInstall:
	return _install


func install() -> void:
	_from_moss = true
	for i in _pages().size():
		if _pages()[i]["id"] == Manual.HARVESTING:
			_cursor = i
	_install.start(func() -> Array: return _new_rows.map(func(r: Control) -> Rect2: return r.get_global_rect()))
	_redraw()
	foot_changed.emit()


func holds_keys() -> bool:
	return _lock.is_open() or _show.is_playing() or _install.is_running() or _is_first_writing()


func _is_first_writing() -> bool:
	return _from_moss and _pen.is_writing() and _pen.page_id() == Manual.HARVESTING


func message() -> String:
	if _install.is_running():
		return _install.message()
	if _pen.is_writing():
		return Loc.t(&"MANUAL_NEW_NOTES") % Manual.HARVESTING.get_slice(".", 0)
	if _lock.is_open():
		return ""
	return super() if can_scroll() else Loc.t(&"MANUAL_PAGE_OF") % [_cursor + 1, _pages().size()]


func message_color() -> Color:
	return Colors.DANGER if _install.is_stuck() else super()


func hint() -> String:
	if _install.is_running():
		return Loc.t(&"MANUAL_ANY_KEY_SKIP")
	if _from_moss:
		return Loc.t(&"MANUAL_HINT_BACK_TO") % [Controls.nav_label(), Controls.label(&"menu_back"), MossCarrier.CALLSIGN]
	if _lock.is_open():
		return _lock.hint()
	if _locked():
		return Loc.t(&"MANUAL_HINT_SERVICE_KEY") % [Controls.label(&"menu_accept"), super()]
	return super()


func on_hidden() -> void:
	_show.stop()
	_lock.close()
	if _install.is_running():
		_pen.mark("", null)
	else:
		_see()
	_install.stop()
	_from_moss = false
	_glow(0.0)


func refresh() -> void:
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	var at := _page.scroll_vertical
	_redraw()
	_page.scroll_vertical = at


func handle_action(action: StringName) -> bool:
	if _install.is_running():
		_install.skip()
		return true
	if _show.is_playing():
		_show.skip()
		return true
	if _is_first_writing():
		_pen.finish()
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
	_see()
	_cursor = posmod(_cursor + (1 if action == &"menu_down" else -1), _pages().size())
	Sfx.play("ui_move")
	_redraw()
	return true


func _redraw() -> void:
	_clear(_list)
	_new_rows.clear()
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
			_list.add_child(TerminalScreen.row("%s  %s" % [section, Loc.t(p["chapter"])], "", false,
				{"size": TerminalScreen.SMALL, "color": Colors.TERM_DIM}))
		var title := Manual.shown(p.get("row", p["title"]), Manual.is_dark(p, progress))
		var row := TerminalScreen.row("%s %s" % [p["id"], title], "", i == _cursor,
			{"size": TerminalScreen.SMALL, "indent": 2, "color": Colors.TERM})
		_list.add_child(row)
		if i == _cursor:
			_row = row
		if Manual.is_new(p, progress) and not _install.is_running():
			_new_rows.append(row)
			if i != _cursor:
				row.add_theme_stylebox_override("panel", _lit_ground(row.get_theme_stylebox("panel")))
	var page := pages[_cursor]
	var dark := Manual.is_dark(page, progress) or _show.is_dark()
	var say := func(key: String) -> String: return Manual.shown(page[key], dark)
	var head := TerminalScreen.column()
	head.add_child(_text(Loc.t(&"MANUAL_SECTION") % [page["section"], Loc.t(page["chapter"])], Colors.TERM_DIM, TerminalScreen.SMALL))
	_title = _text(say.call("title"), Colors.TERM_HIGH)
	head.add_child(_title)
	if page.has("intro"):
		head.add_child(_text(say.call("intro"), Colors.TERM_DIM, TerminalScreen.SMALL))
	if page.has("issuer"):
		head.add_child(_text(say.call("issuer"), Colors.TERM_DIM, TerminalScreen.SMALL))
	_detail.add_child(head)
	var checks := TerminalScreen.column(STEP_GAP)
	for stat: Array in page.get("stats", []):
		checks.add_child(_check("", Loc.t(stat[0]), Loc.t(stat[1])))
	for i in page["checks"].size():
		var check: Array = page["checks"][i]
		checks.add_child(_check(str(i + 1), Manual.shown(check[0], dark), Manual.shown(check[1], dark) if check.size() > 1 else ""))
	_detail.add_child(checks)
	if page.has("property"):
		_detail.add_child(_text(say.call("property"), Colors.TERM_DIM, TerminalScreen.SMALL))
	if page.has("caution"):
		_detail.add_child(_caution(say.call("caution")))
	var marked: RichTextLabel = null
	if page.has("rating"):
		var rating := _check("", Loc.t(page["rating"][0]), Loc.t(page["rating"][1]))
		marked = rating.get_child(-1)
		_detail.add_child(rating)
	if page.has("note"):
		var note := HBoxContainer.new()
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.add_theme_constant_override("separation", int(TerminalScreen.CELL.x / 2.0))
		var word := TerminalScreen.text(Loc.t(&"MANUAL_NOTE"), Colors.TERM_DIM, TerminalScreen.SMALL)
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
	_pen.mark(page["id"] if Manual.is_marked(page, progress) and not _install.is_running() else "", marked, Manual.is_new(page, progress))


func _see() -> void:
	if gs and _pen.page_id() != "":
		gs.progress.mark(Progress.MARKS_SEEN, _pen.page_id())


func _on_installed() -> void:
	_redraw()
	foot_changed.emit()


func _process(delta: float) -> void:
	super(delta)
	if _new_rows.is_empty() or _show.is_up() or not is_visible_in_tree():
		_glow(0.0)
		return
	_glow_time += delta
	_glow(minf(_glow_time * 5.0, 1.0) * (0.82 + 0.18 * sin(_glow_time * 3.0)))


func _glow(amount: float) -> void:
	if amount <= 0.0:
		if _glowing:
			_glowing = false
			_glow_time = 0.0
			if not _show.is_up():
				_film({"film": 0.0, "film_title": 0.0})
		return
	_glowing = true
	var over := _new_rows[0].get_global_rect().merge(_new_rows[-1].get_global_rect())
	var none := PackedFloat32Array()
	none.resize(UIGlow.FILM_SPOTS)
	_film({"film": GLOW_FILM, "film_time": _glow_time, "film_heat": none, "film_sweeps": [Vector4.ZERO, Vector4.ZERO], "film_dim": 0.0,
		"film_title": amount, "film_name": Vector4(over.position.x - 20.0, over.position.y + GLOW_INSET, over.end.x - 8.0, over.end.y - GLOW_INSET)})


func _film(values: Dictionary) -> void:
	if is_inside_tree():
		get_tree().call_group("ui_glow", "film", values)


func _lit_ground(was: StyleBox) -> StyleBox:
	var fade := Gradient.new()
	fade.set_color(0, Color(Colors.TERM_BAR, GLOW_GROUND))
	fade.set_color(1, Color(Colors.TERM_BAR, 0.0))
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	var out := StyleBoxTexture.new()
	out.texture = picture
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		out.set_content_margin(side, was.get_margin(side))
	return out


func _pages() -> Array[Dictionary]:
	return Manual.pages(gs.progress if gs else null)


func pen() -> ManualPen:
	return _pen


func _locked() -> bool:
	return Manual.is_locked(_pages()[_cursor], gs.progress if gs else null)


func _on_key_accepted() -> void:
	_show.start(_lock, _detail, _figure, func() -> Array: return [_title, _row])
	if gs:
		gs.progress.flag(Progress.SERVICE_KEY)


func _on_cleared() -> void:
	_lock.lift(1.0)
	_redraw()
	foot_changed.emit()


func _locked_line() -> Control:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", int(TerminalScreen.CELL.x / 2.0))
	line.add_child(TerminalScreen.text(Loc.t(&"MANUAL_SECTION_LOCKED"), Colors.TERM_HIGH, TerminalScreen.SMALL))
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
	line.add_child(TerminalScreen.text(Loc.t(&"MANUAL_SERVICE_KEY"), Colors.TERM_DIM, TerminalScreen.SMALL))
	return line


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
	word.add_child(TerminalScreen.text(Loc.t(&"MANUAL_CAUTION"), Colors.TERM_INK, TerminalScreen.SMALL))
	inside.add_child(word)
	inside.add_child(_text(what, Colors.TERM_HIGH, TerminalScreen.SMALL))
	box.add_child(inside)
	return box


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
