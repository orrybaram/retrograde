extends HBoxContainer
class_name StorePage

## STORE: the dock's page for buying things (DockStore). The items are on the left (`rows`,
## which SpacePortDialogue runs); on the right, the one under the cursor is drawn large with
## what it does, the credits left, and under that what came of the last purchase.

const CARD_WIDTH := 230.0
const ART_SIZE := Vector2(CARD_WIDTH, 120.0)
const PIXEL := 5.0

var rows: VBoxContainer
var _credits: Label
var _art: Control
var _deco: BerthDecoration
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
	_art = Control.new()
	_art.custom_minimum_size = ART_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	card.add_child(_art)
	_deco = BerthDecoration.make_sample()
	_art.add_child(_deco)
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


## The item `id` in the card ("" for none: BACK), with `credits` left.
func show_item(id: String, credits: int) -> void:
	_id = id
	_credits.text = "%d CR" % credits
	var it := DockStore.item(id)
	_name.text = it.get("label", "")
	_text.text = it.get("text", "")
	_deco.show_sample(id)
	_deco.position = ART_SIZE * 0.5 - BerthDecoration.anchor(id)
	_art.queue_redraw()


## What came of a purchase: `who` in their colour, or nobody.
func say(who: String, text: String) -> void:
	_note.text = text if who == "" else "[color=#%s]%s[/color]  %s" % [
		Colors.hex(CrewChannel.callsign_color(who)), who, text]


func note() -> String:
	return _note.get_parsed_text()


func shown_text() -> String:
	return _text.text


func _draw_art() -> void:
	var at := ART_SIZE * 0.5
	if _id == DockStore.FUEL:
		_block(at, Colors.ORANGE, -5, -6, 11, 13)
		_block(at, Colors.RUST_RED, -3, -8, 4, 2)
		_block(at, Colors.CREAM, -3, -1, 7, 3)
	elif _id == DockStore.CELL:
		_block(at, Colors.BLUE_DARK, -5, -6, 11, 13)
		_block(at, Colors.BLUE, -3, -4, 7, 9)
		_block(at, Colors.HULL_LIGHT, -2, -8, 5, 2)


func _block(at: Vector2, c: Color, x: float, y: float, w: float, h: float) -> void:
	_art.draw_rect(Rect2(at + Vector2(x, y) * PIXEL, Vector2(w, h) * PIXEL), c)
