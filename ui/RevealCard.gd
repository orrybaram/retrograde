extends Control
class_name RevealCard

## The words over a discovery reveal (DiscoveryReveal): the body's kind, its name big and
## letter-spaced, and ADDED TO CHART over its key (KeyPrompt) under it, across the top third
## of the screen, and under that the key that sends it away, once it is waiting for one.
## A dumb view: the reveal says what each line reads and how opaque the card is,
## every frame. The HUD adds it.

const KIND_SIZE := TerminalScreen.SMALL
const NAME_SIZE := TerminalScreen.DOUBLE
const OUTLINE := 6
## The name's middle sits this far down the screen.
const HEIGHT := 0.24
const GAP := 6
## From the card's lines down to the key that sends it away.
const CONTINUE_GAP := 28

var _kind: Label
var _name: Label
var _chart: KeyPrompt
var _continue: KeyPrompt
var _box: VBoxContainer
## Any of the line under the name has typed.
var _chart_up := false


func _ready() -> void:
	name = "RevealCard"
	add_to_group("reveal_card")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = TerminalScreen.terminal_theme()
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", GAP)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_box)
	_kind = _label(KIND_SIZE, Colors.TERM)
	_name = _label(NAME_SIZE, Colors.TERM_HIGH)
	_chart = KeyPrompt.new()
	_box.add_child(_chart)
	# Outside the box: coming up, it doesn't move the lines above
	_continue = KeyPrompt.new()
	add_child(_continue)
	visible = false


func _label(font_size: int, color: Color) -> Label:
	var l := TerminalScreen.text("", color, font_size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Colors.HUD_RIM)
	l.add_theme_constant_override("outline_size", OUTLINE)
	_box.add_child(l)
	return l


## Shows the card with these lines: `chart` is the line under the name, its first `typed`
## characters up so far. `dismiss` is the prompt for the key that sends the card away, if any.
func show_card(kind: String, title: String, chart: String, typed: int, alpha: float, dismiss := "") -> void:
	_kind.text = kind
	_name.text = title
	_chart.set_text(chart)
	_chart.type(typed)
	_chart_up = typed > 0
	_continue.set_text(dismiss)
	modulate.a = alpha
	visible = true
	_place()


func hide_card() -> void:
	visible = false


func is_showing() -> bool:
	return visible


## Every line on the card as it reads now (for scenarios), blank when it is down.
func text() -> String:
	if not visible:
		return ""
	var lines := "%s\n%s\n%s" % [_kind.text, _name.text, _chart.text() if _chart_up else ""]
	return lines if _continue.text() == "" else "%s\n%s" % [lines, _continue.text()]


func _place() -> void:
	var area := get_parent_area_size()
	_box.size = Vector2(area.x, 0.0)
	_box.reset_size()
	_box.size.x = area.x
	_box.position = Vector2(0.0, area.y * HEIGHT - _box.size.y * 0.5)
	_continue.size = Vector2(area.x, 0.0)
	_continue.position = Vector2(0.0, _box.position.y + _box.size.y + CONTINUE_GAP)
