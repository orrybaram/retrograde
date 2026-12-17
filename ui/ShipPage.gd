extends VBoxContainer
class_name ShipPage

const HANDLING_SEGMENTS := 8
const STAT_LABEL_WIDTH := 200.0

var rows: VBoxContainer
var schematic: ShipSchematic

var _fuel_value: Label
var _handling: Control
var _handling_now := HANDLING_SEGMENTS
var _handling_then := HANDLING_SEGMENTS

func _init() -> void:
	add_theme_constant_override("separation", 0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	schematic = ShipSchematic.new()
	add_child(schematic)
	_fuel_value = _stat_row(Loc.t(&"SHIP_BOOST"))
	var handling_row := _row(Loc.t(&"SHIP_HANDLING"))
	_handling = Control.new()
	_handling.custom_minimum_size = Vector2(0, 28)
	_handling.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handling.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_handling.draw.connect(_draw_handling)
	handling_row.add_child(_handling)
	add_child(TerminalScreen.gap())
	rows = TerminalScreen.column()
	add_child(rows)

func show_ship(ship: Ship, now: PackedStringArray, then: PackedStringArray, ghost := "", leaving := "") -> void:
	schematic.show_ship(ship, now, ghost, leaving)
	if not is_instance_valid(ship):
		return
	_fuel_value.text = "%d" % roundi(ship.drive.max_fuel)
	_handling_now = _segments(ship.handling(now))
	_handling_then = _segments(ship.handling(then))
	_handling.queue_redraw()

static func _segments(handling: float) -> int:
	return clampi(roundi(handling * HANDLING_SEGMENTS), 1, HANDLING_SEGMENTS)

func _draw_handling() -> void:
	var gap := 2.0
	var w := (_handling.size.x - gap * (HANDLING_SEGMENTS - 1)) / HANDLING_SEGMENTS
	for i in HANDLING_SEGMENTS:
		var color := Colors.TERM_FAINT
		if i < mini(_handling_now, _handling_then):
			color = Colors.TERM
		elif i < _handling_now:
			color = Colors.TERM_DIM
		elif i < _handling_then:
			color = Colors.TERM_HIGH
		_handling.draw_rect(Rect2(i * (w + gap), 0, w, _handling.size.y), color)

func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_label := TerminalScreen.text(title, Colors.TERM_DIM)
	name_label.custom_minimum_size.x = STAT_LABEL_WIDTH
	row.add_child(name_label)
	add_child(TerminalScreen.inset(row))
	return row

func _stat_row(title: String) -> Label:
	var value := TerminalScreen.text("", Colors.TERM_HIGH)
	_row(title).add_child(value)
	return value
