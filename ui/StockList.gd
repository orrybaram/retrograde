extends VBoxContainer
class_name StockList

## A trader's stock as a terminal program shows it: the credits (`set_purse`) and the price of
## the thing under the cursor, big and boxed; one row a thing, its name and price joined by a
## dotted leader (TerminalScreen.row); then a couple of lines on the thing under the cursor
## (`set_detail`), typed out fast. A price that can't be paid yet is faded; something owned, or
## gone for the visit, reads OWNED or GONE, the whole row faded. What stands in the way of buying
## (`warning`) is for its owner to show. Takes keys only through `handle`, which its owner
## calls: UP/DOWN move, ENTER takes the row (`picked`).

const CHARS_PER_SEC := 960.0
## The box round a live value.
const BOX := 4

## How a row's price reads: one that can be paid, one that can't yet, one that is done with.
enum Price { OK, SHORT, DONE }

signal picked(index: int)
## The cursor moved to `index`.
signal moved(index: int)

var _purse: Label
var _price: Label
var _rows: VBoxContainer
var _detail: RichTextLabel
var _typed := 0.0
var _warn := ""
var _items: Array[Dictionary] = []
var _sel := 0


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", int(TerminalScreen.CELL.x))
	_purse = _value(top, "CREDITS")
	var between := Control.new()
	between.custom_minimum_size.x = TerminalScreen.CELL.x * 4.0
	top.add_child(between)
	_price = _value(top, "PRICE")
	add_child(TerminalScreen.inset(top, 16.0, 16.0))
	_rows = TerminalScreen.column()
	add_child(_rows)
	add_child(TerminalScreen.gap(TerminalScreen.CELL.y / 2.0))
	_detail = TerminalScreen.prose(TerminalScreen.READ)
	_detail.custom_minimum_size.x = TerminalScreen.READ_WIDTH
	_detail.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_detail.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	add_child(TerminalScreen.inset(_detail))


## `title` and after it, boxed and double height, a value that changes.
func _value(into: Control, title: String) -> Label:
	into.add_child(TerminalScreen.text(title, Colors.TERM_DIM))
	var value := TerminalScreen.text("", Colors.TERM_HIGH, TerminalScreen.DOUBLE)
	var box := TerminalScreen.fill(Color.TRANSPARENT)
	box.border_color = Colors.TERM
	box.set_border_width_all(BOX)
	box.content_margin_left = TerminalScreen.CELL.x - BOX
	box.content_margin_right = TerminalScreen.CELL.x - BOX
	value.add_theme_stylebox_override("normal", box)
	into.add_child(value)
	return value


## The credits at the top.
func set_purse(credits: String) -> void:
	_purse.text = credits


## The rows, each {"label", "right", "price": Price}. The cursor stays where it was.
func show_items(items: Array[Dictionary]) -> void:
	_items = items
	_sel = clampi(_sel, 0, maxi(0, items.size() - 1))
	_draw_rows()


## Put the cursor on row `index`.
func select(index: int) -> void:
	_sel = clampi(index, 0, maxi(0, _items.size() - 1))
	_draw_rows()


## The lines under the rows, and what stands in the way of buying, if anything.
func set_detail(text: String, warn := "") -> void:
	_warn = warn
	if _detail.text == TerminalScreen.plain(text):
		return
	_detail.text = TerminalScreen.plain(text)
	_detail.visible_characters = 0
	_typed = 0.0
	set_process(true)


## A shortfall, a refusal, or "".
func warning() -> String:
	return _warn


func _process(delta: float) -> void:
	_typed += Settings.typing(CHARS_PER_SEC) * delta
	_detail.visible_characters = int(_typed)
	if _typed >= _detail.get_total_character_count():
		_detail.visible_characters = -1
		set_process(false)


## The row under the cursor.
func selected() -> int:
	return _sel


## The rows' labels, in order.
func labels() -> PackedStringArray:
	var out := PackedStringArray()
	for it in _items:
		out.append(it["label"])
	return out


## Row `index` as given to show_items ({} past the end).
func row(index: int) -> Dictionary:
	return _items[index] if index >= 0 and index < _items.size() else {}


## The warning and the detail lines, without markup.
func detail() -> String:
	return ("%s  " % _warn if _warn != "" else "") + _detail.get_parsed_text()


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
			if not event.is_echo():  # one press, one thing bought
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
	_price.text = _items[_sel]["right"] if _sel < _items.size() else ""
	for i in _items.size():
		var it: Dictionary = _items[i]
		var price: Price = it.get("price", Price.OK)
		_rows.add_child(TerminalScreen.row(it["label"], it["right"], i == _sel, {
			"dots": true, "color": Colors.TERM, "dim": price == Price.DONE, "right_dim": price == Price.SHORT}))
