extends Control
class_name StockList

const CHARS_PER_SEC := 960.0
const RULE_X := 720.0
const LEFT := 750.0
const WIDTH := 500.0
const TOP := 20.0
const ROW_GAP := 4
const OPEN_TIME := 0.42
const SHUT_TIME := 0.22
const SLIDE_PX := 14.0
const CELL := TerminalScreen.READ / 2.0

enum Price { OK, SHORT, DONE }

signal picked(index: int)
signal moved(index: int)

var _rule: ColorRect
var _column: VBoxContainer
var _rows: VBoxContainer
var _detail: RichTextLabel
var _slide: Tween
var _open := 0.0
var _typed := 0.0
var _warn := ""
var _items: Array[Dictionary] = []
var _sel := 0


func _init(heading := "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_rule = TerminalScreen.rule(true)
	add_child(_rule)
	_column = TerminalScreen.column()
	add_child(_column)
	_column.add_child(_inset(TerminalScreen.text(heading, Colors.TERM_DIM, TerminalScreen.READ)))
	_column.add_child(TerminalScreen.gap(CELL))
	_rows = TerminalScreen.column(ROW_GAP)
	_column.add_child(_rows)
	_column.add_child(TerminalScreen.gap(TerminalScreen.CELL.y / 2.0))
	_detail = TerminalScreen.prose(TerminalScreen.READ)
	_detail.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_column.add_child(_inset(_detail))
	resized.connect(_place)
	visible = false


func _inset(what: Control) -> MarginContainer:
	var m := TerminalScreen.inset(what)
	m.add_theme_constant_override("margin_left", int(CELL))
	m.add_theme_constant_override("margin_right", int(CELL))
	return m


func open() -> void:
	visible = true
	_to(1.0, OPEN_TIME)


func shut(then: Callable) -> void:
	_to(0.0, SHUT_TIME)
	_slide.tween_callback(func() -> void:
		visible = false
		then.call())


func drop() -> void:
	if _slide and _slide.is_valid():
		_slide.kill()
	visible = false
	_set_open(0.0)


func _to(amount: float, time: float) -> void:
	if _slide and _slide.is_valid():
		_slide.kill()
	_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_method(_set_open, _open, amount, time)


func _set_open(amount: float) -> void:
	_open = amount
	_column.modulate.a = clampf(amount * 2.0 - 1.0, 0.0, 1.0)
	_place()


func _place() -> void:
	_rule.position = Vector2(RULE_X, 0.0)
	_rule.size = Vector2(TerminalScreen.RULE, size.y * minf(1.0, _open * 1.6))
	_column.position = Vector2(LEFT - CELL + (1.0 - _column.modulate.a) * SLIDE_PX, TOP)
	_column.size = Vector2(WIDTH + CELL * 2.0, 0.0)


func show_items(items: Array[Dictionary]) -> void:
	_items = items
	_sel = clampi(_sel, 0, maxi(0, items.size() - 1))
	_draw_rows()


func select(index: int) -> void:
	_sel = clampi(index, 0, maxi(0, _items.size() - 1))
	_draw_rows()


func set_detail(text: String, warn := "") -> void:
	_warn = warn
	if _detail.text == TerminalScreen.plain(text):
		return
	_detail.text = TerminalScreen.plain(text)
	_detail.visible_characters = 0
	_typed = 0.0
	set_process(true)


func warning() -> String:
	return _warn


func _process(delta: float) -> void:
	_typed += Settings.typing(CHARS_PER_SEC) * delta
	_detail.visible_characters = int(_typed)
	if _typed >= _detail.get_total_character_count():
		_detail.visible_characters = -1
		set_process(false)


func selected() -> int:
	return _sel


func labels() -> PackedStringArray:
	var out := PackedStringArray()
	for it in _items:
		out.append(it["label"])
	return out


func row(index: int) -> Dictionary:
	return _items[index] if index >= 0 and index < _items.size() else {}


func detail() -> String:
	return ("%s  " % _warn if _warn != "" else "") + _detail.get_parsed_text()


func takes(event: InputEvent) -> bool:
	return Controls.menu_action(event) in [&"menu_up", &"menu_down", &"menu_accept"] or event.is_action_pressed(&"action")


func handle(event: InputEvent) -> bool:
	if _items.is_empty():
		return false
	match Controls.menu_action(event):
		&"menu_up", &"menu_down":
			var step := 1 if Controls.menu_action(event) == &"menu_down" else -1
			_sel = (_sel + step + _items.size()) % _items.size()
			Sfx.play("ui_move")
			_draw_rows()
			moved.emit(_sel)
			return true
		&"menu_accept":
			if not event.is_echo():
				picked.emit(_sel)
			return true
	if event.is_action_pressed(&"action"):
		picked.emit(_sel)
		return true
	return false


func _draw_rows() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in _items.size():
		var it: Dictionary = _items[i]
		var price: Price = it.get("price", Price.OK)
		_rows.add_child(TerminalScreen.row(it["label"], it["right"], i == _sel, {
			"size": TerminalScreen.READ, "dots": true, "color": Colors.TERM, "dim": price == Price.DONE, "right_dim": price == Price.SHORT}))
