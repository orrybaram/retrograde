class_name LogTab
extends VBoxContainer

signal foot_changed

const SCROLL_SPEED := 900.0

static func glide(scroll: ScrollContainer, delta: float) -> bool:
	var push := Input.get_axis(&"menu_page_up", &"menu_page_down")
	if is_zero_approx(push):
		return false
	var from := scroll.scroll_vertical
	scroll.scroll_vertical += roundi(push * SCROLL_SPEED * delta)
	return scroll.scroll_vertical != from


static func glide_keys() -> String:
	return "RS" if Controls.using_pad else "%s/%s" % [
		Controls.label(&"menu_page_up"), Controls.label(&"menu_page_down")]


static func shell_keys() -> String:
	return Loc.t(&"LOG_SWITCH_CLOSE") % [
		Controls.label(&"menu_tab_next"), Controls.label(&"open_log"), Controls.label(&"menu_back")]


static func style_scroll(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 6.0
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(part, TerminalScreen.fill(Colors.TERM_DIM))
	bar.add_theme_stylebox_override("scroll", TerminalScreen.fill(Colors.TERM_FAINT))


func tab_title() -> String:
	return ""


func message() -> String:
	return ""


func message_color() -> Color:
	return Colors.TERM


func hint() -> String:
	return shell_keys()


func refresh() -> void:
	pass


func handle_action(_action: StringName) -> bool:
	return false


func holds_keys() -> bool:
	return false


func on_opened() -> void:
	pass


func on_shown() -> void:
	pass


func on_hidden() -> void:
	pass
