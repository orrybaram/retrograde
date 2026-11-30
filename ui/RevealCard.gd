extends Control
class_name RevealCard

## The words over a discovery reveal (DiscoveryReveal): the body's kind, its name big and
## letter-spaced, and `> ADDED TO CHART  [M]` under it, across the top third of the
## screen. A dumb view: the reveal says what each line reads and how opaque the card is,
## every frame. The HUD adds it.

const KIND_SIZE := 14
const NAME_SIZE := 52
const CHART_SIZE := 14
const OUTLINE := 6
## The name's middle sits this far down the screen.
const HEIGHT := 0.24
const GAP := 6

var _kind: Label
var _name: Label
var _chart: RichTextLabel
var _box: VBoxContainer


func _ready() -> void:
	name = "RevealCard"
	add_to_group("reveal_card")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", GAP)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_box)
	_kind = _label(KIND_SIZE, Colors.PRIMARY_DIM)
	_name = _label(NAME_SIZE, Colors.PRIMARY)
	_chart = RichTextLabel.new()
	_chart.bbcode_enabled = true
	_chart.fit_content = true
	_chart.scroll_active = false
	_chart.autowrap_mode = TextServer.AUTOWRAP_OFF
	_chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chart.add_theme_font_size_override("normal_font_size", CHART_SIZE)
	_chart.add_theme_color_override("font_outline_color", Colors.SPACE_BG)
	_chart.add_theme_constant_override("outline_size", OUTLINE)
	_chart.custom_minimum_size.y = CHART_SIZE + 6
	_box.add_child(_chart)
	visible = false


func _label(font_size: int, color: Color) -> Label:
	var l := TerminalWindow.label("", font_size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Colors.SPACE_BG)
	l.add_theme_constant_override("outline_size", OUTLINE)
	_box.add_child(l)
	return l


## Shows the card with these lines: `chart` is the chart line typed so far, the first
## `chart_bright` characters of it bright and the rest (the key) dim, like LogCue.
func show_card(kind: String, title: String, chart: String, chart_bright: int, alpha: float) -> void:
	_kind.text = kind
	_name.text = title
	_chart.text = "[center][color=#%s]%s[/color][color=#%s]%s[/color][/center]" % [
		Colors.hex(Colors.PRIMARY), chart.left(chart_bright).replace("[", "[lb]"),
		Colors.hex(Colors.PRIMARY_DIM), chart.substr(chart_bright).replace("[", "[lb]")]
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
	return "%s\n%s\n%s" % [_kind.text, _name.text, _chart.get_parsed_text()]


func _place() -> void:
	var area := get_parent_area_size()
	_box.size = Vector2(area.x, 0.0)
	_box.reset_size()
	_box.size.x = area.x
	_chart.custom_minimum_size.x = area.x
	_box.position = Vector2(0.0, area.y * HEIGHT - _box.size.y * 0.5)
