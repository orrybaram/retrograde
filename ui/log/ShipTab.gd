class_name ShipTab
extends LogTab

## The Log's opening tab: what the ship is carrying and what shape it is in.
## Ship gauges and whatever is clamped to the nose, across the full body width.

const STAT_LABEL_WIDTH := TerminalScreen.CELL.x * 8.0
const STAT_VALUE_WIDTH := TerminalScreen.CELL.x * 12.0

var ship: Ship = null
var gs: GameState = null

var _fuel_gauge: SegmentGauge
var _fuel_value: Label
var _flight_stats: Label
var _load_label: Label
var _load_value: Label


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func tab_title() -> String:
	return "SHIP"


# --- Layout ------------------------------------------------------------------

func _build() -> void:
	add_child(TerminalScreen.gap(TerminalScreen.CELL.y / 2.0))
	var fuel := _gauge_row("BOOST")
	_fuel_gauge = fuel[0]
	_fuel_value = fuel[1]
	add_child(TerminalScreen.inset(fuel[2], 0.0, 40.0))
	_flight_stats = TerminalScreen.text("")
	add_child(TerminalScreen.inset(_flight_stats, 0.0, 80.0))

	add_child(TerminalScreen.inset(TerminalScreen.text("CARGO", Colors.TERM_DIM)))
	var row := HBoxContainer.new()
	_load_label = TerminalScreen.text("")
	row.add_child(_load_label)
	row.add_child(TerminalWindow.spacer())
	_load_value = TerminalScreen.text("", Colors.TERM_HIGH)
	row.add_child(_load_value)
	add_child(TerminalScreen.inset(row))


## [gauge, value label, row]
func _gauge_row(title: String) -> Array:
	var row := HBoxContainer.new()
	var name_label := TerminalScreen.text(title, Colors.TERM_DIM)
	name_label.custom_minimum_size.x = STAT_LABEL_WIDTH
	row.add_child(name_label)
	var gauge := SegmentGauge.new()
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gauge)
	var value := TerminalScreen.text("", Colors.TERM_HIGH)
	value.custom_minimum_size.x = STAT_VALUE_WIDTH
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	return [gauge, value, row]


# --- Content -----------------------------------------------------------------

func refresh() -> void:
	# The ship respawns on death, so re-resolve it every time.
	ship = get_tree().get_first_node_in_group("ship") as Ship
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	if not is_instance_valid(ship) or not gs:
		return
	_update_systems()
	_update_cargo()


func _update_systems() -> void:
	var drive := ship.drive
	if not ship.has_boost():
		# The boost is still shut: say what the manual's controls page says (Manual), not why
		_fuel_gauge.set_fill(0.0, Colors.TERM, 20)
		_fuel_value.text = "NOT FITTED"
		_flight_stats.text = "THRUST %d   TURN %.1f" % [ship.thrust_power, ship.turn_speed]
		return
	var fuel_ratio := drive.fuel / drive.max_fuel if drive.max_fuel > 0 else 0.0
	_fuel_gauge.set_fill(fuel_ratio, Colors.TERM, 20,
			drive.fuel > 0.0 and drive.level() != Drive.Level.OK)
	_fuel_value.text = "%d / %d" % [int(drive.fuel), int(drive.max_fuel)]

	_flight_stats.text = "THRUST %d   TURN %.1f   BOOST %.1fX   BURN %.1f/S" % [
		ship.thrust_power, ship.turn_speed, ship.boost_power_multiplier, ship.fuel_consumption_rate]


## What is clamped to the nose, and what a scrap block is worth at the port.
func _update_cargo() -> void:
	var f := ship.freight if ship.is_carrying() else null
	_load_label.text = f.label if f else "NOTHING CLAMPED"
	_load_label.add_theme_color_override("font_color", Colors.TERM_HIGH if f else Colors.TERM)
	var worth: Variant = f.get("value") if f else null
	_load_value.text = "%d CR" % int(worth) if worth != null else ""

