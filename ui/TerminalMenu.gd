extends VBoxContainer
class_name TerminalMenu

## A terminal's list of things to do: one row each (TerminalScreen.row), and a cursor that goes
## round them. UP/DOWN move it, ENTER takes the row under it, ESC is for the owner (`back`). It
## makes the menu sounds. Takes keys only through `handle`, which its owner calls with the menu
## action; a terminal that lets another key pick passes it on as `menu_accept`.
##
## A row is a Dictionary: "label" and "action" (a Callable), and it may have
##   "right"             what stands at its right
##   "enabled"           false: it can't be taken, and is faded
##   "separator_before"  set apart from the row above by a rule: the way out
##   "gap_before"        set apart the same, with no rule
##   "quiet"             taking it makes no sound here: what it does has its own
## Anything else in it is the owner's, to read back off `selected_item`.

## The gap above a row set apart.
const APART_GAP := 20.0

## The keys moved the cursor.
signal moved
## ESC.
signal back

## Whether the cursor stops on a row that can't be taken, so what it says can be read. Taking
## one there is refused out loud. Off, the cursor passes over them.
var rests_on_disabled := false
## Whether the right side is faded even on a row that can be taken.
var right_dim := false
## Whether a click takes a row.
var clickable := false

var _items: Array[Dictionary] = []
var _sel := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)


## The rows. The cursor stays where it was as far as it can; `clear` first to start at the top.
func show_items(items: Array[Dictionary]) -> void:
	_items = items
	_sel = clampi(_sel, 0, maxi(0, items.size() - 1))
	for _step in items.size():
		if _can_rest(_sel):
			break
		_sel = (_sel + 1) % items.size()
	_draw_rows()


## No rows, and the cursor back at the top.
func clear() -> void:
	_items = []
	_sel = 0
	_draw_rows()


## The rows, as given to show_items.
func items() -> Array[Dictionary]:
	return _items


## The row under the cursor ({} with none).
func selected_item() -> Dictionary:
	return _items[_sel] if _sel < _items.size() else {}


## Its label ("" with none).
func selected_label() -> String:
	return selected_item().get("label", "")


## Puts the cursor on the row labelled `label` and takes it, if the cursor can go there.
func choose(label: String) -> void:
	for i in _items.size():
		if _items[i]["label"] == label:
			_pick(i)
			return


## Takes a menu action (Controls.menu_action); `echo`: the key is held. Returns whether it was
## one of the menu's. A held ENTER picks nothing: it has been down since before the rows were up.
func handle(action: StringName, echo := false) -> bool:
	match action:
		&"menu_up", &"menu_down":
			_move(1 if action == &"menu_down" else -1)
			Sfx.play("ui_move")
		&"menu_accept":
			if not echo:
				_take()
		&"menu_back":
			Sfx.play("ui_back")
			back.emit()
		_:
			return false
	return true


func _move(step: int) -> void:
	var n := _items.size()
	for i in range(1, n + 1):
		var to := posmod(_sel + step * i, n)
		if _can_rest(to):
			_sel = to
			break
	_draw_rows()
	moved.emit()


func _pick(index: int) -> void:
	if _can_rest(index):
		_sel = index
		_draw_rows()
		_take()


func _take() -> void:
	var item := selected_item()
	if item.is_empty():
		return
	if not _enabled(item):
		if rests_on_disabled:
			Sfx.play("ui_deny")
		return
	if not item.get("quiet", false):
		Sfx.play("ui_select")
	(item["action"] as Callable).call()


func _enabled(item: Dictionary) -> bool:
	return item.get("enabled", true)


func _can_rest(index: int) -> bool:
	return rests_on_disabled or _enabled(_items[index])


func _draw_rows() -> void:
	TerminalScreen.empty(self)
	for i in _items.size():
		var item := _items[i]
		var ruled: bool = item.get("separator_before", false)
		if ruled or item.get("gap_before", false):
			add_child(TerminalScreen.gap(APART_GAP, ruled))
		var row := TerminalScreen.row(item["label"], item.get("right", ""), i == _sel and _can_rest(i),
			{"dim": not _enabled(item), "right_dim": right_dim})
		add_child(TerminalScreen.clickable(row, _pick.bind(i)) if clickable else row)
