extends VBoxContainer
class_name TerminalMenu

const APART_GAP := 20.0

signal moved
signal back

var rests_on_disabled := false
var right_dim := false
var clickable := false

var _items: Array[Dictionary] = []
var _sel := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)


func show_items(items: Array[Dictionary]) -> void:
	_items = items
	_sel = clampi(_sel, 0, maxi(0, items.size() - 1))
	for _step in items.size():
		if _can_rest(_sel):
			break
		_sel = (_sel + 1) % items.size()
	_draw_rows()


func clear() -> void:
	_items = []
	_sel = 0
	_draw_rows()


func items() -> Array[Dictionary]:
	return _items


func selected_item() -> Dictionary:
	return _items[_sel] if _sel < _items.size() else {}


func selected_label() -> String:
	return selected_item().get("label", "")


func choose(label: String) -> void:
	for i in _items.size():
		if _items[i]["label"] == label:
			_pick(i)
			return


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
