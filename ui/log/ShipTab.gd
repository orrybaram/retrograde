class_name ShipTab
extends LogTab

## The Log's opening tab: what the ship is carrying and what shape it is in.
## Ship gauges and whatever is clamped to the nose, across the full body width.

const TEXT_SIZE := TerminalWindow.TEXT_SIZE * 2
const SMALL_SIZE := TerminalWindow.SMALL_SIZE * 2
const STAT_LABEL_WIDTH := 128.0
const STAT_VALUE_WIDTH := 192.0
## Clear air between the tab's sections, so S Y S T E M S and C A R G O read as two
## blocks rather than one long column.
const SECTION_GAP := 18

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
	add_theme_constant_override("separation", 10)
	_build()


func tab_title() -> String:
	return "SHIP"


# --- Layout ------------------------------------------------------------------

func _build() -> void:
	add_child(TerminalWindow.header("S Y S T E M S"))
	var fuel := _gauge_row("BOOST")
	_fuel_gauge = fuel[0]
	_fuel_value = fuel[1]
	add_child(fuel[2])
	_flight_stats = TerminalWindow.label("", SMALL_SIZE, Colors.PRIMARY_DIM)
	add_child(_flight_stats)

	add_child(_section_gap())
	add_child(TerminalWindow.header("C A R G O"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_load_label = TerminalWindow.label("", TEXT_SIZE, Colors.PRIMARY_DIM)
	row.add_child(_load_label)
	row.add_child(TerminalWindow.spacer())
	_load_value = TerminalWindow.label("", TEXT_SIZE, Colors.PRIMARY)
	row.add_child(_load_value)
	add_child(row)


## Clear air before the next section heading.
func _section_gap() -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = SECTION_GAP
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## [gauge, value label, row]
func _gauge_row(title: String) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var name_label := TerminalWindow.label(title, TEXT_SIZE, Colors.PRIMARY)
	name_label.custom_minimum_size.x = STAT_LABEL_WIDTH
	row.add_child(name_label)
	var gauge := SegmentGauge.new()
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gauge)
	var value := TerminalWindow.label("", TEXT_SIZE, Colors.TEXT)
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
		_fuel_gauge.set_fill(0.0, _fuel_color(0.0), 20, false)
		_fuel_value.text = "NOT FITTED"
		_flight_stats.text = "THRUST %d   TURN %.1f" % [ship.thrust_power, ship.turn_speed]
		return
	var fuel_ratio := drive.fuel / drive.max_fuel if drive.max_fuel > 0 else 0.0
	_fuel_gauge.set_fill(fuel_ratio, _fuel_color(fuel_ratio), 20,
			drive.fuel > 0.0 and drive.level() != Drive.Level.OK)
	_fuel_value.text = "%d / %d" % [int(drive.fuel), int(drive.max_fuel)]

	_flight_stats.text = "THRUST %d   TURN %.1f   BOOST %.1fx   BURN %.1f/s" % [
		ship.thrust_power, ship.turn_speed, ship.boost_power_multiplier, ship.fuel_consumption_rate]


## What is clamped to the nose, and what a scrap block is worth at the port.
func _update_cargo() -> void:
	var f := ship.freight if ship.is_carrying() else null
	_load_label.text = f.label if f else "NOTHING CLAMPED"
	var worth: Variant = f.get("value") if f else null
	_load_value.text = "%d CR" % int(worth) if worth != null else ""


func _fuel_color(ratio: float) -> Color:
	if ratio <= 0.125:
		return Colors.FUEL_EIGHTH
	if ratio <= 0.25:
		return Colors.FUEL_QUARTER
	if ratio <= 0.5:
		return Colors.FUEL_HALF
	if ratio <= 0.75:
		return Colors.FUEL_THREE_QUARTERS
	return Colors.FUEL_FULL
