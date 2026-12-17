class_name PagedTab
extends LogTab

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


func page_scroll() -> ScrollContainer:
	return _page


func can_scroll() -> bool:
	var bar := page_scroll().get_v_scroll_bar()
	return bar.max_value > bar.page


func message() -> String:
	if not can_scroll():
		return ""
	var bar := _page.get_v_scroll_bar()
	return Loc.t(&"COMMON_MORE") if _page.scroll_vertical < int(bar.max_value - bar.page) else Loc.t(&"LOG_END_OF") % page_word()


func hint() -> String:
	var scroll := Loc.t(&"LOG_SCROLL") % LogTab.glide_keys() + "   " if can_scroll() else ""
	return Loc.t(&"LOG_SELECT") % [Controls.nav_label(), scroll, shell_keys()]


func page_word() -> String:
	return Loc.t(&"LOG_PAGE")


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.free()
