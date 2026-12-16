class_name LogTab
extends VBoxContainer

## One tab of the Log. A subclass owns its title, its line of keys, its
## contents and whatever keys it wants; LogUI owns the screen, the tabs in its bar and the
## cycling. Adding a tab is one subclass plus one entry in `LogUI.TABS`.
##
## The Log is the player's own instrument, read alone — no Automaton speaks from
## inside a tab.

## What message() or hint() says is different now, with nothing pressed (RecordsTab, once its
## page is laid out).
signal foot_changed

## How fast a held scroll key moves a page, px a second.
const SCROLL_SPEED := 900.0

## Moves `scroll` while PAGE UP or PAGE DOWN (the right stick on a pad) is held. Returns whether
## it did.
static func glide(scroll: ScrollContainer, delta: float) -> bool:
	var push := Input.get_axis(&"menu_page_up", &"menu_page_down")
	if is_zero_approx(push):
		return false
	var from := scroll.scroll_vertical
	scroll.scroll_vertical += roundi(push * SCROLL_SPEED * delta)
	return scroll.scroll_vertical != from


## The glide's keys, for a tab's hint.
static func glide_keys() -> String:
	return "RS" if Controls.using_pad else "%s/%s" % [
		Controls.label(&"menu_page_up"), Controls.label(&"menu_page_down")]


## Keys the shell always offers, whichever tab is up, named for the device in use.
static func shell_keys() -> String:
	return "%s SWITCH   %s/%s CLOSE" % [
		Controls.label(&"menu_tab_next"), Controls.label(&"open_log"), Controls.label(&"menu_back")]


## A thin gold bar in place of the engine's grey one.
static func style_scroll(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 6.0
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(part, TerminalScreen.fill(Colors.TERM_DIM))
	bar.add_theme_stylebox_override("scroll", TerminalScreen.fill(Colors.TERM_FAINT))


## This tab's word in the title bar, e.g. "SHIP".
func tab_title() -> String:
	return ""


## What the machine says over the keys while this tab is up; nothing for most.
func message() -> String:
	return ""


## The colour it says it in.
func message_color() -> Color:
	return Colors.TERM


## The keys at the foot of the screen while this tab is up. Own keys go before shell_keys().
func hint() -> String:
	return shell_keys()


## Redraw from current game state. Called on open, on switch, and whenever the
## ship, the hold, the bank or a Body's survey changes while the Log is open.
func refresh() -> void:
	pass


## Handle a menu action (`Controls.menu_action`) the shell did not claim. Return true to
## swallow it. The directions arrive here; only the Map tab claims LEFT / RIGHT, to drive its mark.
func handle_action(_action: StringName) -> bool:
	return false


## Whether a window of the tab's own is up and takes every key but the Log's own (ServiceLock):
## BACK and the tab keys go to the tab while it does.
func holds_keys() -> bool:
	return false


## The Log has just come up, on whichever tab.
func on_opened() -> void:
	pass


func on_shown() -> void:
	pass


func on_hidden() -> void:
	pass
