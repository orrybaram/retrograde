class_name AskBand
extends Control

## A question across the middle of a terminal before something that can't be taken back: the
## question, the one thing it would do, and NO, where the cursor starts. Put over a
## TerminalScreen; while it is up (`visible`) its owner hands it every menu action (`handle`).

## Where it goes on the screen, unless its owner has something there worth seeing whole.
const TOP := 220.0
const LINES := 2
const PAD := 20.0

var _question: RichTextLabel
var _rows: VBoxContainer
var _verb := ""
var _do: Callable
var _sel := 1


## `lines` is the room for the question.
func _init(top := TOP, lines := LINES, pad := PAD) -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # nothing behind it can be clicked
	var band := ColorRect.new()
	band.color = Colors.TERM_GLASS
	band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	band.offset_top = top
	band.offset_bottom = top + TerminalScreen.CELL.y * (lines + 2) + pad * 4.0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	for preset in [Control.PRESET_TOP_WIDE, Control.PRESET_BOTTOM_WIDE]:
		var line := TerminalScreen.rule()
		line.set_anchors_preset(preset)
		line.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset == Control.PRESET_BOTTOM_WIDE else Control.GROW_DIRECTION_END
		band.add_child(line)
	var page := TerminalScreen.column()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.add_child(page)
	_question = TerminalScreen.prose()
	_question.add_theme_color_override("default_color", Colors.TERM_HIGH)
	_question.custom_minimum_size.y = TerminalScreen.CELL.y * lines
	page.add_child(TerminalScreen.inset(_question, pad, pad))
	_rows = TerminalScreen.column()
	page.add_child(_rows)


## Ask `question`; `verb` is what saying yes does, and `then` does it.
func ask(question: String, verb: String, then: Callable) -> void:
	_question.text = TerminalScreen.plain(question)
	_verb = verb
	_do = then
	_sel = 1
	visible = true
	_draw_rows()


func question() -> String:
	return _question.text


func hint() -> String:
	return Controls.menu_hint("CONFIRM", "BACK")


## Takes every menu action while it is up.
func handle(action: StringName, echo := false) -> void:
	match action:
		&"menu_up", &"menu_down":
			_sel = 1 - _sel
			Sfx.play("ui_move")
			_draw_rows()
		&"menu_accept":
			if not echo:
				_choose(_sel)
		&"menu_back":
			_choose(1)


func _choose(which: int) -> void:
	visible = false
	if which == 0:
		Sfx.play("ui_select")
		_do.call()
	else:
		Sfx.play("ui_back")


func _draw_rows() -> void:
	TerminalScreen.empty(_rows)
	for i in 2:
		_rows.add_child(TerminalScreen.clickable(TerminalScreen.row([_verb, "NO"][i], "", i == _sel), _choose.bind(i)))
