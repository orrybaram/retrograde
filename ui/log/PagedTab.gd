class_name PagedTab
extends LogTab

## A tab of the Log with a list down the left and, beside it, the page of the row the cursor is
## on (RecordsTab, ManualTab). A page longer than the screen scrolls: the glide keys
## (LogTab.glide) or the wheel. The subclass fills `_list` and `_detail`.

## The list, at half size so it can grow without scrolling.
const LIST_WIDTH := 350.0
const MARGIN := 20.0

var _columns: HBoxContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _page: ScrollContainer
var _detail: VBoxContainer


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_columns = HBoxContainer.new()
	_columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 0)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.x = LIST_WIDTH
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	LogTab.style_scroll(_scroll)
	_list = TerminalScreen.column()
	_scroll.add_child(_list)
	_columns.add_child(_scroll)
	_columns.add_child(TerminalScreen.rule(true))
	_page = ScrollContainer.new()
	_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	LogTab.style_scroll(_page)
	_detail = TerminalScreen.column(int(MARGIN))
	_page.add_child(TerminalScreen.inset(_detail, MARGIN, MARGIN))
	_columns.add_child(_page)
	_page.get_v_scroll_bar().changed.connect(foot_changed.emit)
	_page.get_v_scroll_bar().value_changed.connect(func(_at: float) -> void: foot_changed.emit())
	add_child(_columns)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		LogTab.glide(_page, delta)


## What scrolls the page that is up.
func page_scroll() -> ScrollContainer:
	return _page


## Whether the page runs past the foot of the screen.
func can_scroll() -> bool:
	var bar := page_scroll().get_v_scroll_bar()
	return bar.max_value > bar.page


func message() -> String:
	if not can_scroll():
		return ""
	var bar := _page.get_v_scroll_bar()
	return "MORE" if _page.scroll_vertical < int(bar.max_value - bar.page) else "END OF %s" % page_word()


func hint() -> String:
	var scroll := "%s SCROLL   " % LogTab.glide_keys() if can_scroll() else ""
	return "%s SELECT   %s%s" % [Controls.nav_label(), scroll, shell_keys()]


## What one page of this tab is called at its end.
func page_word() -> String:
	return "PAGE"


## Rows are rebuilt on every cursor move, so they leave the tree at once.
func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.free()
