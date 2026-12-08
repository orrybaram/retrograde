extends HBoxContainer
class_name TraderPage

## TRADER: MOSS's page aboard his carrier (TraderStock), laid out as MOSS talking beside his
## list. Down the left runs his talk, a short log: his greeting for the visit, dim, then in
## bright text his word on the item under the cursor (`show_item`), or what he said back to
## the last buy (`say`) until the cursor moves. The gear's own text, what it does, sits under
## his word in small type. On the right are the stock's rows (`rows`, which SpacePortDialogue
## runs) and the credits at the bottom.

## The left column's width: MOSS's talk.
const TALK_WIDTH := 250.0

var rows: VBoxContainer
var _greeting: Label
var _remark: Label
var _text: Label
var _credits: Label
var _id := ""
## MOSS's answer to the last buy, shown in place of his remark ("" for none).
var _reply := ""


func _init() -> void:
	add_theme_constant_override("separation", 14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var talk := VBoxContainer.new()
	talk.custom_minimum_size.x = TALK_WIDTH
	talk.add_theme_constant_override("separation", 8)
	add_child(talk)
	talk.add_child(TerminalWindow.label(MossCarrier.CALLSIGN, TerminalWindow.TEXT_SIZE,
		CrewChannel.callsign_color(MossCarrier.CALLSIGN)))
	_greeting = _talk_label(TerminalWindow.SMALL_SIZE, Colors.HULL_LIGHT)
	talk.add_child(_greeting)
	_remark = _talk_label(TerminalWindow.TEXT_SIZE, Colors.CREAM)
	talk.add_child(_remark)
	_text = _talk_label(TerminalWindow.SMALL_SIZE, Colors.CREAM_SOFT)
	talk.add_child(_text)

	add_child(TerminalWindow.rule(true))

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	add_child(list)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	list.add_child(rows)
	list.add_child(TerminalWindow.filler())
	var foot := HBoxContainer.new()
	list.add_child(foot)
	foot.add_child(TerminalWindow.label("CREDITS", TerminalWindow.TEXT_SIZE, Colors.PRIMARY_DIM))
	foot.add_child(TerminalWindow.spacer())
	_credits = TerminalWindow.label("", TerminalWindow.TEXT_SIZE, Colors.PRIMARY)
	foot.add_child(_credits)


## A wrapping label for MOSS's column.
static func _talk_label(font_size: int, color: Color) -> Label:
	var l := TerminalWindow.label("", font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = TALK_WIDTH
	return l


## MOSS's greeting for visit `visit` (MossCarrier.visit): CrewLines.MOSS_TRADER_GREETING.
func greet(visit: int) -> void:
	var lines: Array = CrewLines.MOSS_TRADER_GREETING[clampi(visit, 0, CrewLines.MOSS_TRADER_GREETING.size() - 1)]
	_greeting.text = "\n".join(PackedStringArray(lines))


## The item `id` under the cursor ("" for none: BACK), with `credits` left: MOSS's remark on it
## and what it does, unless he is answering a buy.
func show_item(id: String, credits: int) -> void:
	_id = id
	_credits.text = "%s CR" % thousands(credits)
	var it := TraderStock.item(id)
	_remark.text = _reply if _reply != "" else it.get("remark", "")
	_text.text = "" if _reply != "" else with_keys(it.get("text", ""))
	_text.visible = _text.text != ""


## MOSS answers a buy with `text` (a purchase's line or a refusal); "" goes back to his remark.
func say(text: String) -> void:
	_reply = text
	_remark.text = text if text != "" else TraderStock.item(_id).get("remark", "")
	_text.text = "" if text != "" else with_keys(TraderStock.item(_id).get("text", ""))
	_text.visible = _text.text != ""


## What MOSS is saying in bright text now: his remark on the item, or his answer to a buy.
func remark() -> String:
	return _remark.text


## His greeting, as shown.
func greeting() -> String:
	return _greeting.text


## The small line under his word: what a piece of gear does.
func shown_text() -> String:
	return _text.text


## `text` with each `{key:<action>}` filled with that action's key (Controls.label).
static func with_keys(text: String) -> String:
	var regex := RegEx.create_from_string("\\{key:([a-z_]+)\\}")
	var out := text
	for m in regex.search_all(text):
		out = out.replace(m.get_string(), Controls.label(m.get_string(1)))
	return out


## `n` with commas between its thousands: 99999 -> "99,999".
static func thousands(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out
