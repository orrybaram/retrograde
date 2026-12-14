extends HBoxContainer
class_name KeyPrompt

## What a key does, and the key: the action in large bright text over the key on a block with
## a lip along its bottom, so it reads as a key to press. Several sit side by side. Every
## prompt in flight is one: the ship's (IndicatorManager), the corner cues (LogCue, ChartCue)
## and the reveal card's line (RevealCard).
##
## It takes the text EventBus builds: "DOCK\n[SPACE]", several joined by a blank line
## (EventBus.prompt_row). A line with no key ("TOO FAST TO LAND") shows the words alone.

const ACTION_SIZE := 26
const KEY_SIZE := 20
const OUTLINE := 4
## Between the action and its key, and between one prompt and the next.
const KEY_GAP := 4
const COLUMN_GAP := 28
## The key's block: the room either side of its name, and the lip's height.
const KEY_PAD := 7
const KEY_LIP := 4

## How each action and key line up: centred under the ship, at the end in the right corner.
var align := Control.SIZE_SHRINK_CENTER
var _text := ""
## Each prompt's {action: Label, key: the key's block or null}.
var _columns: Array[Dictionary] = []


func _init(at := Control.SIZE_SHRINK_CENTER) -> void:
	align = at
	theme = TerminalScreen.terminal_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", COLUMN_GAP)


## Each prompt in `message` as [action, key], the key "" when it names none.
static func parse(message: String) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	if message == "":
		return out
	for prompt in message.split("\n\n"):
		var lines := prompt.split("\n")
		var key := lines[1] if lines.size() > 1 else ""
		out.append(PackedStringArray([lines[0], key.trim_prefix("[").trim_suffix("]")]))
	return out


func text() -> String:
	return _text


func set_text(message: String) -> void:
	if message == _text:
		return
	_text = message
	for c in get_children():
		c.free()
	_columns.clear()
	for prompt in parse(message):
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", KEY_GAP)
		var action := TerminalScreen.text(prompt[0], Colors.TERM_HIGH, ACTION_SIZE)
		action.size_flags_horizontal = align
		action.add_theme_color_override("font_outline_color", Colors.SPACE_BG)
		action.add_theme_constant_override("outline_size", OUTLINE)
		column.add_child(action)
		var key: Control = null
		if prompt[1] != "":
			key = _key(prompt[1])
			key.size_flags_horizontal = align
			column.add_child(key)
		_columns.append({"action": action, "key": key})
		add_child(column)
	reset_size()


## Shows the first `shown` characters, as a line types in. The keys come up whole once every
## action is spelled out; the prompt keeps its full size throughout.
func type(shown: int) -> void:
	for c in _columns:
		var action: Label = c["action"]
		action.visible_characters = clampi(shown, 0, action.text.length())
		shown -= action.text.length()
	for c in _columns:
		if c["key"]:
			(c["key"] as Control).modulate.a = 1.0 if shown > 0 else 0.0


## How many characters `type` counts to the end of `message`: its actions, then the keys.
static func length_of(message: String) -> int:
	var total := 1
	for prompt in parse(message):
		total += prompt[0].length()
	return total


func _key(key_name: String) -> Control:
	var block := PanelContainer.new()
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap := StyleBoxFlat.new()
	cap.bg_color = Colors.TERM_FAINT
	cap.border_color = Colors.TERM_DIM
	cap.border_width_bottom = KEY_LIP
	cap.content_margin_left = KEY_PAD
	cap.content_margin_right = KEY_PAD
	cap.content_margin_top = 1
	cap.content_margin_bottom = KEY_LIP + 1
	block.add_theme_stylebox_override("panel", cap)
	block.add_child(TerminalScreen.text(key_name, Colors.TERM, KEY_SIZE))
	return block
