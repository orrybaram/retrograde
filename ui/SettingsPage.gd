class_name SettingsPage
extends HBoxContainer

## The settings, as a page of somebody's terminal: the sections down the left (Settings.SECTIONS)
## and the rows of the one picked on the right. ENTER steps into a section and BACK out of it;
## inside, LEFT/RIGHT turn the row picked. A level is a mark on a ruled line, a choice a word
## between arrows. Everything takes as it is turned. The last section is CONTROLS, a page of its
## own (ControlsUI) that takes its keys itself once it is stepped into.
##
## The terminal it is a page of owns the keys: it hands menu actions to `handle` and shows
## `message` and `hint` at its foot whenever `foot_changed` says to.

signal foot_changed

const LIST_WIDTH := 300.0
const SAMPLE := "SRV-7 CONTROL. YOU ARE CLEAR OF THE BERTH."
const SAMPLE_CHARS_PER_SEC := 40.0
const SAMPLE_HOLD := 2.0
const JOLT_TIME := 0.35

var _list: VBoxContainer
var _page: VBoxContainer
var _rows: VBoxContainer
var _controls: ControlsUI
var _sample: Label
## Its place in Settings.SECTIONS; one past them is CONTROLS.
var _section := 0
var _row := 0
## In the section's rows, rather than picking one.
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


## From the top, on the first section.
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
	return Settings.SECTIONS[i]["title"] if i < Settings.SECTIONS.size() else ControlsUI.TITLE


func _on_controls() -> bool:
	return _section == Settings.SECTIONS.size()


## What the picked setting does, or what was just done.
func message() -> String:
	if _inside and _on_controls():
		return _controls.message()
	if _said != "":
		return _said
	var r := _picked()
	return r["help"] if _inside and not r.is_empty() else ""


## `back_verb` is what BACK does from the sections; inside one it steps out.
func hint(back_verb: String) -> String:
	if not _inside:
		return Controls.menu_hint("OPEN", back_verb)
	if _on_controls():
		return _controls.hint()
	if _picked().is_empty():
		return Controls.menu_hint("RESET", "BACK")
	return "%s SELECT   %s CHANGE   %s BACK" % [Controls.nav_label(),
		"D-PAD" if Controls.using_pad else "LEFT/RIGHT", Controls.label(&"menu_back")]


## Whether it took the action: BACK from the sections is the terminal's.
func handle(action: StringName, echo := false) -> bool:
	if _inside and _on_controls() and action != &"menu_back":
		return true  # its own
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
		_said = section() + " IS BACK TO STANDARD."
		Sfx.play("ui_select")
		_redraw()
	elif r["kind"] == Settings.Kind.LEVEL and Settings.choice(r["id"]) >= Settings.STEPS:
		_turn(-Settings.STEPS)  # round to OFF, for ENTER or a click alone
	else:
		_turn(1)


func _turn(by: int) -> void:
	var r := _picked()
	if r.is_empty():
		return
	_said = ""
	Settings.step(r["id"], by)
	# Heard at the new level, through what it is the level of
	var id: StringName = r["id"]
	if id == &"voices":
		Sfx.play(&"voice_bex")
	else:
		Sfx.play(&"ui_move")
	if id == &"shake":
		_jolt()
	_typed = 0.0
	_redraw()


## The setting under the cursor; {} on RESET and all over CONTROLS.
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
		TerminalScreen.row("RESET " + section(), "", _inside and _row == _settings().size()), _click_row.bind(_settings().size())))
	if section() == "TEXT":
		_sample = TerminalScreen.text(SAMPLE)
		_sample.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_page.add_child(TerminalScreen.inset(_sample, 40.0))
		_type_sample()
	foot_changed.emit()


func _make_row(r: Dictionary, picked: bool) -> Control:
	var id: StringName = r["id"]
	if r["kind"] == Settings.Kind.OPTION:
		return TerminalScreen.row(r["label"], "< %s >" % Settings.shown(id), picked)
	var made := TerminalScreen.row(r["label"], Settings.shown(id).lpad(4), picked)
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
	if _typed > SAMPLE.length() + Settings.typing(SAMPLE_CHARS_PER_SEC) * SAMPLE_HOLD:
		_typed = 0.0
	_type_sample()


func _type_sample() -> void:
	_sample.visible_characters = mini(int(_typed), SAMPLE.length())


## The page knocked about as hard as the ship would be now.
func _jolt() -> void:
	var by := 14.0 * Settings.share(&"shake")
	var home := position
	var shake := create_tween()
	shake.tween_method(func(t: float) -> void:
		position = home + Vector2(sin(t * 47.0), cos(t * 39.0)) * by * (1.0 - t), 0.0, 1.0, JOLT_TIME)
	shake.tween_callback(func() -> void: position = home)


## A level: a ruled line with a tick a step, and a mark on it.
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
