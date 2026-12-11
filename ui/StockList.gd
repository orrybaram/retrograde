extends VBoxContainer
class_name StockList

## A trader's stock as a terminal program shows it: a heading, then one row a thing, its name
## and its price joined by a dotted leader, the row under the cursor filled as a conversation's
## replies are (TerminalWindow.pick_row). Under the rows, a few lines on the thing under the
## cursor (`set_detail`). A price that can't be paid yet is faded; something owned, or gone for
## the visit, reads OWNED or GONE with its name grey. Takes keys only through `handle`, which
## its owner calls: UP/DOWN move, ENTER takes the row (`picked`).

const TEXT_SIZE := TerminalWindow.TEXT_SIZE
const ROW_GAP := 4

## How a row's price reads: one that can be paid, one that can't yet, one that is done with.
enum Price { OK, SHORT, DONE }

signal picked(index: int)
## The cursor moved to `index`.
signal moved(index: int)

var _heading: Label
var _rows: VBoxContainer
var _detail: RichTextLabel
var _items: Array[Dictionary] = []
var _sel := 0


func _init(heading := "") -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_heading = TerminalWindow.label(heading, TerminalWindow.SMALL_SIZE, Colors.PRIMARY)
	_heading.visible = heading != ""
	add_child(_heading)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", ROW_GAP)
	add_child(_rows)
	add_child(TerminalWindow.rule())
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.fit_content = true
	_detail.scroll_active = false
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	_detail.add_theme_constant_override("line_separation", 6)
	add_child(_detail)


func set_heading(text: String) -> void:
	_heading.text = text
	_heading.visible = text != ""


## The rows, each {"label", "right", "price": Price}. The cursor stays where it was.
func show_items(items: Array[Dictionary]) -> void:
	_items = items
	_sel = clampi(_sel, 0, maxi(0, items.size() - 1))
	_draw_rows()


## Put the cursor on row `index`.
func select(index: int) -> void:
	_sel = clampi(index, 0, maxi(0, _items.size() - 1))
	_draw_rows()


## The lines under the rows: `warn` first in PRIMARY (a shortfall, a refusal), then `text`.
func set_detail(text: String, warn := "") -> void:
	var w := "[color=#%s]%s[/color]  " % [Colors.PRIMARY.to_html(false), warn] if warn != "" else ""
	_detail.text = "%s[color=#%s]%s[/color]" % [w, Colors.CREAM_SOFT.to_html(false), text.replace("[", "[lb]")]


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


## The detail lines as shown, without markup.
func detail() -> String:
	return _detail.get_parsed_text()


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
		var right_color := Colors.PRIMARY if price == Price.OK else (Colors.PRIMARY_DIM if price == Price.SHORT else Colors.HULL_LIGHT)
		_rows.add_child(TerminalWindow.pick_row(it["label"], it["right"], i == _sel, TEXT_SIZE,
			Colors.HULL_LIGHT if price == Price.DONE else Colors.CREAM, right_color, true))
