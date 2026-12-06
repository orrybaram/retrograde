extends HBoxContainer
class_name StorePage

## STORE: the dock's page for buying things (DockStore). The items are on the left (`rows`,
## which SpacePortDialogue runs); on the right, the one under the cursor is drawn large with
## what it does, the credits left, and under that what came of the last purchase. Each piece of
## gear has a small drawing of its own (GearArt), in the dock's palette.

const CARD_WIDTH := 230.0
const ART_SIZE := Vector2(CARD_WIDTH, 120.0)

var rows: VBoxContainer
var _credits: Label
var _art: GearArt
var _name: Label
var _text: Label
var _note: RichTextLabel
var _id := ""


func _init() -> void:
	add_theme_constant_override("separation", 18)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(rows)
	add_child(TerminalWindow.rule(true))

	var card := VBoxContainer.new()
	card.custom_minimum_size.x = CARD_WIDTH
	card.add_theme_constant_override("separation", 8)
	add_child(card)
	_credits = TerminalWindow.label("", TerminalWindow.TEXT_SIZE, Colors.PRIMARY)
	_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	card.add_child(_credits)
	_art = GearArt.new()
	_art.custom_minimum_size = ART_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_art)
	_name = TerminalWindow.label("", TerminalWindow.TEXT_SIZE, Colors.PRIMARY)
	card.add_child(_name)
	_text = TerminalWindow.label("", TerminalWindow.SMALL_SIZE, Colors.CREAM_SOFT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(_text)
	_note = RichTextLabel.new()
	_note.bbcode_enabled = true
	_note.fit_content = true
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_theme_font_size_override("normal_font_size", TerminalWindow.SMALL_SIZE)
	_note.add_theme_color_override("default_color", Colors.CREAM_SOFT)
	_note.add_theme_constant_override("line_separation", 4)
	card.add_child(_note)


## The item `id` in the card ("" for none: BACK), with `credits` left. `owned` marks the name.
func show_item(id: String, credits: int, owned := false) -> void:
	_id = id
	_credits.text = "%d CR" % credits
	var it := DockStore.item(id)
	_name.text = it.get("label", "") + ("  - OWNED" if owned and not it.is_empty() else "")
	_text.text = with_keys(it.get("text", ""))
	_art.show_gear(id, owned)


## `text` with each `{key:<action>}` filled with that action's key (Controls.label).
static func with_keys(text: String) -> String:
	var regex := RegEx.create_from_string("\\{key:([a-z_]+)\\}")
	var out := text
	for m in regex.search_all(text):
		out = out.replace(m.get_string(), Controls.label(m.get_string(1)))
	return out


## Which gear the card is drawing ("" for none).
func shown_art() -> String:
	return _art.gear


## What came of a purchase: `who` in their colour, or nobody.
func say(who: String, text: String) -> void:
	_note.text = text if who == "" else "[color=#%s]%s[/color]  %s" % [
		Colors.hex(CrewChannel.callsign_color(who)), who, text]


func note() -> String:
	return _note.get_parsed_text()


func shown_text() -> String:
	return _text.text


## The card's drawing of one piece of gear: the BOOST rig a nozzle with its flame, the big
## CELL a battery with its charge bars. Nothing for anything else.
class GearArt extends Control:
	var gear := ""
	var owned := false

	func show_gear(id: String, is_owned: bool) -> void:
		gear = id
		owned = is_owned
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		match gear:
			Gear.BOOST:
				_draw_boost(c)
			Gear.CELL:
				_draw_cell(c)

	## A bell nozzle on its mount, pointing left, a flame out of it.
	func _draw_boost(c: Vector2) -> void:
		var mount := Rect2(c + Vector2(18, -16), Vector2(34, 32))
		draw_rect(mount, Colors.HULL_MID)
		draw_rect(mount, Colors.HULL_LIGHT, false, 2.0)
		for i in 3:
			draw_line(mount.position + Vector2(8 + i * 9, 6), mount.position + Vector2(8 + i * 9, 26), Colors.HULL_DARK, 2.0)
		var bell := PackedVector2Array([
			c + Vector2(18, -10), c + Vector2(18, 10), c + Vector2(-14, 22), c + Vector2(-14, -22)])
		draw_colored_polygon(bell, Colors.HULL_LIGHT)
		draw_polyline(bell + PackedVector2Array([bell[0]]), Colors.CREAM, 2.0)
		draw_line(c + Vector2(2, -15), c + Vector2(2, 15), Colors.HULL_MID, 2.0)
		var outer := PackedVector2Array([
			c + Vector2(-14, -18), c + Vector2(-36, -12), c + Vector2(-60, 0), c + Vector2(-36, 12), c + Vector2(-14, 18)])
		var inner := PackedVector2Array([
			c + Vector2(-14, -9), c + Vector2(-30, -5), c + Vector2(-44, 0), c + Vector2(-30, 5), c + Vector2(-14, 9)])
		draw_colored_polygon(outer, Colors.ORANGE if owned else Colors.MUSTARD)
		draw_colored_polygon(inner, Colors.CREAM)

	## A cell on its side: the terminal nub, the case, and five charge bars, one of them new.
	func _draw_cell(c: Vector2) -> void:
		var body := Rect2(c - Vector2(46, 22), Vector2(86, 44))
		draw_rect(body, Colors.HULL_DARK)
		draw_rect(body, Colors.HULL_LIGHT, false, 2.0)
		draw_rect(Rect2(body.end.x, c.y - 9, 8, 18), Colors.HULL_LIGHT)
		var bars := 5
		var gap := 4.0
		var w := (body.size.x - gap * (bars + 1)) / bars
		for i in bars:
			var bar := Rect2(body.position + Vector2(gap + i * (w + gap), gap + 2), Vector2(w, body.size.y - gap * 2 - 4))
			# The fifth bar is the one the big cell adds
			draw_rect(bar, Colors.SIGNAL_GREEN if i < bars - 1 else Colors.MUSTARD)
		draw_line(c + Vector2(-46, 30), c + Vector2(48, 30), Colors.CREAM if owned else Colors.MUSTARD_DARK, 2.0)
