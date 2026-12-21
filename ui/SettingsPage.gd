class_name SettingsPage
extends HBoxContainer

signal foot_changed

const LIST_WIDTH := 300.0
const SAMPLE := &"SET_TEXT_SAMPLE"
const SAMPLE_CHARS_PER_SEC := 40.0
const SAMPLE_HOLD := 2.0
const JOLT_TIME := 0.35

var _list: VBoxContainer
var _page: VBoxContainer
var _rows: VBoxContainer
var _controls: ControlsUI
var _sample: Label
var _section := 0
var _row := 0
var _inside := false
var _said := ""
var _typed := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = TerminalScreen.column()
	_list.custom_minimum_size.x = LIST_WIDTH
	_list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_list)
	add_child(TerminalScreen.rule(true))
	_page = TerminalScreen.column()
	add_child(_page)
	_controls = ControlsUI.new()
	_controls.foot_changed.connect(func() -> void: foot_changed.emit())
	add_child(_controls)


func open() -> void:
	_section = 0
	_row = 0
	_inside = false
	_said = ""
	_redraw()


func is_inside() -> bool:
	return _inside


func section() -> String:
	return _title(_section)


func _title(i: int) -> String:
	return Loc.t(Settings.SECTIONS[i]["title"]) if i < Settings.SECTIONS.size() else Loc.t(ControlsUI.TITLE)


func _on_controls() -> bool:
	return _section == Settings.SECTIONS.size()


func message() -> String:
	if _inside and _on_controls():
		return _controls.message()
	if _said != "":
		return _said
	var r := _picked()
	return Loc.t(r["help"]) if _inside and not r.is_empty() else ""


func hint(back_verb: String) -> String:
	if not _inside:
		return Controls.menu_hint(Loc.t(&"SET_OPEN"), back_verb)
	if _on_controls():
		return _controls.hint()
	if _picked().is_empty():
		return Controls.menu_hint(Loc.t(&"SET_RESET"), Loc.t(&"COMMON_BACK"))
	return Loc.t(&"SET_SELECT_CHANGE_BACK") % [Controls.nav_label(),
		Loc.t(&"COMMON_D_PAD") if Controls.using_pad else Loc.t(&"CTRL_LEFT_RIGHT_KEYS"), Controls.label(&"menu_back")]


func handle(action: StringName, echo := false) -> bool:
	if _inside and _on_controls() and action != &"menu_back":
		return true
	match action:
		&"menu_up", &"menu_down":
			_move(1 if action == &"menu_down" else -1)
		&"menu_left", &"menu_right":
			var dir := 1 if action == &"menu_right" else -1
			if _inside:
				_turn(dir)
			elif dir > 0:
				_enter()
		&"menu_accept":
			if not echo:
				_accept()
		&"menu_back":
			if not _inside:
				return false
			_inside = false
			_said = ""
			Sfx.play("ui_back")
			_redraw()
		_:
			return false
	return true


func _move(dir: int) -> void:
	_said = ""
	if _inside:
		_row = posmod(_row + dir, _settings().size() + 1)
	else:
		_section = posmod(_section + dir, Settings.SECTIONS.size() + 1)
	Sfx.play("ui_move")
	_redraw()


func _enter() -> void:
	_inside = true
	_row = 0
	_said = ""
	Sfx.play("ui_select")
	_redraw()


func _accept() -> void:
	if not _inside:
		_enter()
		return
	var r := _picked()
	if r.is_empty():
		Settings.reset(_section)
		_said = Loc.t(&"SET_IS_BACK_TO_STANDARD") % section()
		Sfx.play("ui_select")
		_redraw()
	elif r["kind"] == Settings.Kind.LEVEL and Settings.choice(r["id"]) >= Settings.STEPS:
		_turn(-Settings.STEPS)
	else:
		_turn(1)


func _turn(by: int) -> void:
	var r := _picked()
	if r.is_empty():
		return
	_said = ""
	Settings.step(r["id"], by)
	var id: StringName = r["id"]
	if id == &"voices":
		Sfx.play(&"voice_kit")
	else:
		Sfx.play(&"ui_move")
	if id == &"shake":
		_jolt()
	_typed = 0.0
	_redraw()


func _picked() -> Dictionary:
	return _settings()[_row] if _row < _settings().size() else {}


func _settings() -> Array:
	return [] if _on_controls() else Settings.SECTIONS[_section]["rows"]


func _redraw() -> void:
	TerminalScreen.empty(_list)
	_list.add_child(TerminalScreen.gap(20.0))
	for i in Settings.SECTIONS.size() + 1:
		_list.add_child(TerminalScreen.clickable(
			TerminalScreen.row(_title(i), "", i == _section), _click_section.bind(i)))
	TerminalScreen.empty(_page)
	_sample = null
	_page.visible = not _on_controls()
	_controls.visible = _on_controls()
	if _on_controls():
		if _inside:
			_controls.enter()
		else:
			_controls.open()
		foot_changed.emit()
		return
	_page.add_child(TerminalScreen.inset(TerminalScreen.headline(section()), 6.0, 24.0))
	_rows = TerminalScreen.column()
	_page.add_child(_rows)
	for i in _settings().size():
		_rows.add_child(TerminalScreen.clickable(_make_row(_settings()[i], _inside and i == _row), _click_row.bind(i)))
	_rows.add_child(TerminalScreen.clickable(
		TerminalScreen.row(Loc.t(&"SET_RESET_SECTION") % section(), "", _inside and _row == _settings().size()), _click_row.bind(_settings().size())))
	if Settings.SECTIONS[_section].get("sample", false):
		_sample = TerminalScreen.text(Loc.t(SAMPLE))
		_sample.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_page.add_child(TerminalScreen.inset(_sample, 40.0))
		_type_sample()
	foot_changed.emit()


func _make_row(r: Dictionary, picked: bool) -> Control:
	var id: StringName = r["id"]
	if r["kind"] == Settings.Kind.OPTION:
		return TerminalScreen.row(Loc.t(r["label"]), "< %s >" % Settings.shown(id), picked)
	var made := TerminalScreen.row(Loc.t(r["label"]), Settings.shown(id).lpad(4), picked)
	var line := made.get_child(0)
	var gauge := Gauge.new(Settings.choice(id), Colors.TERM_INK if picked else Colors.TERM_HIGH)
	line.add_child(gauge)
	line.move_child(gauge, line.get_child_count() - 2)
	return made


func _click_section(i: int) -> void:
	_section = i
	_enter()


func _click_row(i: int) -> void:
	_inside = true
	_row = i
	_accept()


func _process(delta: float) -> void:
	if _sample == null or not is_visible_in_tree():
		return
	_typed += Settings.typing(SAMPLE_CHARS_PER_SEC) * delta
	if _typed > Loc.t(SAMPLE).length() + Settings.typing(SAMPLE_CHARS_PER_SEC) * SAMPLE_HOLD:
		_typed = 0.0
	_type_sample()


func _type_sample() -> void:
	_sample.visible_characters = mini(int(_typed), Loc.t(SAMPLE).length())


func _jolt() -> void:
	var by := 14.0 * Settings.share(&"shake")
	var home := position
	var shake := create_tween()
	shake.tween_method(func(t: float) -> void:
		position = home + Vector2(sin(t * 47.0), cos(t * 39.0)) * by * (1.0 - t), 0.0, 1.0, JOLT_TIME)
	shake.tween_callback(func() -> void: position = home)

class Gauge extends Control:
	const STEP := 24.0
	var _at: int
	var _color: Color

	func _init(at: int, color: Color) -> void:
		_at = at
		_color = color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(STEP * Settings.STEPS + 10.0, TerminalScreen.CELL.y)

	func _draw() -> void:
		draw_rect(Rect2(5, 19, STEP * Settings.STEPS, 2), _color)
		for i in Settings.STEPS + 1:
			draw_rect(Rect2(4 + i * STEP, 14, 2, 12), _color)
		draw_rect(Rect2(_at * STEP, 6, 10, 28), _color)
