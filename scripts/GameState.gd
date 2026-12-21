extends Node
class_name GameState

const PROLOGUE_CELL_DRAIN := 3.0

signal stores_changed

var stores: int = 0 :
	set(value):
		stores = value
		stores_changed.emit()

var scanned_planets: Dictionary = {}

var spent_ore: Dictionary = {}

# In memory until Main points it at a file, so tests never touch the real save.
var progress := Progress.new() :
	set(value):
		progress = value
		sync_cell()

var cradled := PackedStringArray()

var death_count: int = 0

var ship_log := ShipLog.new()
var mission_time := 0.0

var cell := Cell.new()

const MISSING_SECTIONS: Array[String] = [Sections.FUEL_TANK, Sections.SOLAR_ARRAY, Sections.DORSAL_ARM]

static func of(node: Node) -> GameState:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group("game_state") as GameState

func _ready() -> void:
	add_to_group("game_state")
	EventBus.section_seated.connect(_log_seated)
	EventBus.day_started.connect(_on_day_started)
	cell.level_changed.connect(_on_cell_level)
	EventBus.gear_fitted.connect(func(_id: String) -> void: sync_cell())
	sync_cell()
	EventBus.freight_clamped.connect(_on_freight_clamped)
	RobotRadio.crew_line_started.connect(_log_crew_line)
	RobotRadio.line_started.connect(_log_robot_line)

func _process(delta: float) -> void:
	mission_time += delta
	sync_cell()

func cell_capacity() -> float:
	return Cell.LENGTH * (Cell.BIG_CELL if Gear.owns(progress, Gear.CELL) else 1.0)

func sync_cell() -> void:
	cell.set_capacity(cell_capacity())

func _on_day_started(day: int) -> void:
	if progress.in_prologue():
		progress.start_day(Mornings.pick(progress, day))
	tick_ore_regrowth()
	sync_cell()
	cell.refill(cell.rest_ratio())

func progress_delivery(value: int) -> void:
	progress.record_delivery(value)

func _log_crew_line(line: RadioLine, vars: Dictionary) -> void:
	var noise := RandomNumberGenerator.new()
	ship_log.add_comm(mission_time, line.speaker_name(),
		CrewChannel.garble(line.display_text(vars), RobotRadio.crew_signal, noise), Calendar.day)
	if line.speaker_name() in CrewChannel.REGULARS and line.text != "":
		progress.mark(Progress.MET_CREW, line.speaker_name())

func _log_robot_line(line: RadioLine, conversation: RadioConversation) -> void:
	ship_log.add_comm(mission_time, line.speaker_name(),
		line.display_text(conversation.vars if conversation else {}), Calendar.day)

func _on_cell_level(level: Cell.Level) -> void:
	Sfx.play(&"cell_low" if level > cell.was else &"cell_refill")
	match level:
		Cell.Level.RESERVE:
			write_log(ShipLog.SYS, Loc.t(&"SHIPLOG_PILOT"), Loc.t(&"SHIPLOG_EXHAUSTED_REST"), ShipLog.ERR)
	EventBus.cell_level_changed.emit(level)

func write_log(source: String, name: String, value: String, status := ShipLog.INFO, cue := true) -> void:
	var entry := ship_log.add(mission_time, source, name, value, status, Calendar.day)
	EventBus.ship_log_written.emit(entry, cue)

func open_ship_log(cue := false) -> void:
	write_log(ShipLog.SYS, Loc.t(&"SHIPLOG_STATUS"), Loc.t(&"SHIPLOG_CRITICAL"), ShipLog.ERR, cue)
	_log_missing(cue)

func _on_freight_clamped(freight: Node) -> void:
	if freight.get(&"seeds") == true and progress.flag(Progress.SEEDS_FOUND):
		write_log(ShipLog.SYS, Names.HAULER_STORES, Loc.t(&"SHIPLOG_RECORDED"))

func station_logged() -> bool:
	return progress.holds(Progress.SEATED_SECTIONS, Sections.FUEL_TANK)

func sections_missing() -> int:
	return MISSING_SECTIONS.filter(func(id: String) -> bool:
		return not progress.holds(Progress.SEATED_SECTIONS, id)).size()

func find_section(id: String, how: String) -> bool:
	if not id in MISSING_SECTIONS or progress.holds(Progress.FOUND_SECTIONS, id) \
			or progress.holds(Progress.SEATED_SECTIONS, id):
		return false
	progress.mark(Progress.FOUND_SECTIONS, id)
	if station_logged():
		write_log(ShipLog.SONAR, Sections.label(id), how)
	return true

func _log_seated(id: String) -> void:
	if not station_logged():
		return
	write_log(ShipLog.MOUNT, Sections.label(id), Loc.t(&"SHIPLOG_SEATED"))
	if id in MISSING_SECTIONS:
		_log_missing()

func _log_missing(cue := true) -> void:
	var n := sections_missing()
	write_log(ShipLog.SYS, Loc.t(&"SHIPLOG_SECTIONS_MISSING"), str(n), ShipLog.WARN if n > 0 else ShipLog.INFO, cue)

func is_planet_scanned(key: String) -> bool:
	return scanned_planets.has(key)

func mark_planet_scanned(key: String) -> void:
	scanned_planets[key] = true

static func station_pieces() -> Array:
	return Sections.DATA.keys() + [Sections.SOLAR_ARRAY_2]

func station_whole() -> bool:
	for id in station_pieces():
		if not progress.holds(Progress.SEATED_SECTIONS, id):
			return false
	return true

func mark_station_whole() -> void:
	for id in station_pieces():
		progress.mark(Progress.SEATED_SECTIONS, id)

func cell_drain_rate() -> float:
	return PROLOGUE_CELL_DRAIN if progress.in_prologue() else 1.0


func reserve_seconds() -> float:
	return cell.reserve / cell_drain_rate() if cell.on_reserve() else INF


func make_station_intact() -> void:
	mark_station_whole()
	progress.flag(Progress.CORE_STARTED)

func wreck_station() -> void:
	for id in station_pieces():
		progress.unmark(Progress.SEATED_SECTIONS, id)
		progress.unmark(Progress.FOUND_SECTIONS, id)
	progress.unmark(Progress.CORE_STARTED, Progress.CORE_STARTED)

func repair_station() -> void:
	if progress.flagged(Progress.CORE_STARTED) and not station_whole():
		mark_station_whole()

func titan_influence() -> int:
	return progress.count(Progress.POWERED_GATES)

func fitted() -> PackedStringArray:
	var on := PackedStringArray()
	for id in progress.list(Progress.FITTED_COMPONENTS):
		if Components.exists(id) and not id in cradled:
			on.append(id)
	return on

func spend_ore(ore_id: String, regrow_days: int) -> void:
	spent_ore[ore_id] = maxi(regrow_days, 1)

func ore_regrow_left(ore_id: String) -> int:
	return int(spent_ore.get(ore_id, 0))

func tick_ore_regrowth(days := 1) -> void:
	for ore_id in spent_ore.keys():
		var left: int = int(spent_ore[ore_id]) - days
		if left <= 0:
			spent_ore.erase(ore_id)
		else:
			spent_ore[ore_id] = left

func reset_all_state() -> void:
	stores = 0
	scanned_planets.clear()
	spent_ore.clear()
	progress = progress.fresh()
	cradled.clear()
	death_count = 0
	ship_log = ShipLog.new()
	mission_time = 0.0
	cell.restore(cell.capacity)

	stores_changed.emit()
