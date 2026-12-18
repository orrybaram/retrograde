class_name CompanyMark
extends HBoxContainer

const SLOPE := "\u25E2"
const SOLID := "█"
const HATCH := "\uE000"
const HATCH_SLOPE := "\uE001"
const ROWS := 4
const GAP := 20


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", GAP)
	add_child(TerminalScreen.text(art(), Colors.TERM_HIGH, TerminalScreen.SMALL))
	var words := TerminalScreen.column()
	words.add_child(TerminalScreen.text(Names.COMPANY))
	words.add_child(TerminalScreen.text(Names.COMPANY_TRADE, Colors.TERM_DIM))
	add_child(words)


static func art() -> String:
	var lines := PackedStringArray()
	for i in ROWS:
		lines.append(" ".repeat(ROWS - 1 - i) + SLOPE + SOLID.repeat(i) + HATCH.repeat(i) + HATCH_SLOPE)
	return "\n".join(lines)
