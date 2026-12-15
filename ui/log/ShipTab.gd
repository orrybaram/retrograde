class_name ShipTab
extends LogTab

## The Log's SHIP tab: the ship drawn from above (ShipFigure) and its numbers beside it. UP/DOWN
## picks a part, and that part's number is boxed where it stands.

const READINGS_WIDTH := 340.0
const READINGS_INSET := 20.0
## The ship's guess at what its haul will fetch is out by up to this share, over or under.
const WORTH_DRIFT := 0.05

var ship: Ship = null
var gs: GameState = null

var _picked := ShipFigure.DRIVE
var _figure: ShipFigure
var _readings: Control


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 0)
	add_child(columns)
	_figure = ShipFigure.new()
	_figure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_figure)
	columns.add_child(TerminalScreen.rule(true))
	_readings = Control.new()
	_readings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readings.custom_minimum_size.x = READINGS_WIDTH
	_readings.draw.connect(_draw_readings)
	columns.add_child(_readings)


func tab_title() -> String:
	return "SHIP"


func hint() -> String:
	return "%s/%s PART   %s" % [Controls.label(&"menu_up"), Controls.label(&"menu_down"), shell_keys()]


## What there is to say about the part picked.
func message() -> String:
	if not is_instance_valid(ship):
		return ""
	match _picked:
		ShipFigure.BOOST:
			if not ship.has_boost():
				return "REGULATED, SEE MANUAL %s" % Manual.REGULATOR
			var left := "CELL %d PERCENT" % roundi(_fuel_ratio() * 100.0)
			return left if ship.drive.level() == Drive.Level.OK else left + ", LOW"
		ShipFigure.CARGO:
			var on := ship.load_count()
			return "NOTHING CLAMPED" if on == 0 else "1 LOAD CLAMPED" if on == 1 else "%d LOADS CLAMPED" % on
		ShipFigure.JETS:
			return "SIDE JETS OK"
	return "DRIVE OK"


func refresh() -> void:
	# The ship respawns on death, so re-resolve it every time.
	ship = get_tree().get_first_node_in_group("ship") as Ship
	gs = get_tree().get_first_node_in_group("game_state") as GameState
	_redraw()


func handle_action(action: StringName) -> bool:
	if action != &"menu_up" and action != &"menu_down":
		return false
	_picked = posmod(_picked + (1 if action == &"menu_down" else -1), ShipFigure.PARTS.size())
	Sfx.play("ui_move")
	_redraw()
	return true


func _redraw() -> void:
	if not is_instance_valid(ship):
		return
	_figure.show_ship(_picked, _fuel_ratio() if ship.has_boost() else -1.0, ship.load_count(),
			ship.has_boost() and ship.drive.fuel > 0.0 and ship.drive.level() != Drive.Level.OK)
	_readings.queue_redraw()


func _fuel_ratio() -> float:
	return ship.drive.fuel / ship.drive.max_fuel if ship.drive.max_fuel > 0.0 else 0.0


func _draw_readings() -> void:
	if is_instance_valid(ship):
		TerminalDrawing.readings(_readings, Vector2(READINGS_INSET, READINGS_INSET), READINGS_WIDTH - READINGS_INSET * 2.0, readings())


## The ship's numbers, one for each of ShipFigure.PARTS in order and then the rest, the picked
## part's boxed (TerminalDrawing.readings).
func readings() -> Array[Array]:
	var rows: Array[Array] = [["THRUST", "%d" % ship.thrust_power], ["TURN RATE", "%.1f" % ship.turn_speed]]
	if ship.has_boost():
		rows.append(["BOOST CELL", "%d / %d" % [int(ship.drive.fuel), int(ship.drive.max_fuel)]])
	else:
		# Shut by its regulator's pin (Regulator), as the manual's controls page says (Manual)
		rows.append(["BOOST CELL", "REGULATED"])
	var f := ship.freight if ship.is_carrying() else null
	rows.append(["CARGO", f.label if f else "NONE"])
	rows[_picked].append_array([Colors.TERM_HIGH, true])
	var values := _load_values()
	if not values.is_empty():
		rows.append(["EST. WORTH", "~%d CR" % estimate(values)])
	if gs:
		rows.append(["BATTERY", battery_text(gs.cell)])
	if ship.has_boost():
		rows.append(["BOOST  BURN", "%.1fX  %.1f/S" % [ship.boost_power_multiplier, ship.fuel_consumption_rate]])
	return rows


## What each load clamped on would fetch, nose outward. Freight that is never sold has no value
## and is left out.
func _load_values() -> Array[int]:
	var out: Array[int] = []
	if not ship.is_carrying():
		return out
	for f: Freight in [ship.freight] + ship.stack:
		var value: Variant = f.get("value") if is_instance_valid(f) else null
		if value != null:
			out.append(int(value))
	return out


## The whole haul's worth, out by up to WORTH_DRIFT. The error comes from the loads themselves,
## so one haul always reads the same and only changes when a load goes on or off.
static func estimate(values: Array[int]) -> int:
	var total := 0
	for value in values:
		total += value
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(values)
	return roundi(total * (1.0 + rng.randf_range(-WORTH_DRIFT, WORTH_DRIFT)))


## The battery's charge and condition: `82%  OK`, `24%  LOW`, then the reserve and nothing.
static func battery_text(cell: Cell) -> String:
	if cell.is_depleted():
		return "SPENT"
	if cell.on_reserve():
		return "ON RESERVE"
	return "%d%%  %s" % [ceili(cell.ratio() * 100.0), "LOW" if cell.level() == Cell.Level.LOW else "OK"]
