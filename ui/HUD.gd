extends Control

const POWER_TIME := 0.5
const POWER_STAGGER := 0.28
const POWER_ROLL := 0.04
const POWER_TEAR := 6.0
const POWER_FLARE := 0.08
const POWER_FLARE_GAIN := 1.6

@onready var dashboard: MarginContainer = $"DashboardAnchor"
@onready var boost_gauge: BoostGauge = $"DashboardAnchor/HBox/LeftColumn/MinimapDial/BoostGauge"
@onready var cell_gauge: CellGauge = %CellGauge
@onready var stores_label: Label = $Corner/StoresLabel
@onready var save_indicator_label: Label = $"SaveIndicatorLabel"
@onready var dashboard_pieces: Array[Control] = [
	$"DashboardAnchor/HBox/LeftColumn/MinimapDial",
	$Corner/StoresLabel,
]
@onready var corner: Control = $Corner
@onready var day_label: Label = $Corner/DayLabel
const DAY_BEAT := preload("res://ui/DayBeat.gd")
var boot_log: BootLog = null
var aboard := false
var _tracking: Control = null
const DEFAULT_DASHBOARD_SCALE := 1.35
const DIAL_REACH := 26.0
var dashboard_scale := DEFAULT_DASHBOARD_SCALE:
	set(value):
		dashboard_scale = value
		_apply_dashboard_scale()
var _power_t := -1.0
var _power_roll := 0.0
var _power_home := {}
var _power_rng := RandomNumberGenerator.new()

var power_fail: HudPowerFail = null

var gs: Node = null
var ship: Ship = null
var credit_chips: CreditChips = null

func _ready() -> void:
	add_to_group("hud")
	theme = TerminalScreen.terminal_theme()
	gs = get_tree().get_first_node_in_group("game_state")
	ship = get_tree().get_first_node_in_group("ship") as Ship

	if boost_gauge:
		boost_gauge.ship = ship
	add_child(HarvestMeter.new())
	add_child(ResonanceMeter.new())
	add_child(PlacardPanel.new())
	var radio := RadioPanel.new()
	var crew_log := CrewLog.new()
	var tracking := TrackingIndicator.new()
	_tracking = tracking
	boot_log = BootLog.new()
	boot_log.dashboard = dashboard
	tracking.blockers = [dashboard, radio, crew_log, boot_log]
	add_child(tracking)
	add_child(crew_log)
	add_child(radio)
	add_child(boot_log)
	var cue := LogCue.new()
	cue.radio = radio
	cue.crew_log = crew_log
	cue.dashboard = dashboard
	tracking.blockers.append(cue)
	add_child(cue)
	var chart_cue := ChartCue.new()
	chart_cue.radio = radio
	chart_cue.crew_log = crew_log
	chart_cue.log_cue = cue
	chart_cue.dashboard = dashboard
	tracking.blockers.append(chart_cue)
	add_child(chart_cue)
	add_child(RevealCard.new())
	add_child(ReadoutLock.new())
	# Added last: it must process after _update_labels.
	var glitch := HudGlitch.new()
	glitch.name = "HudGlitch"
	add_child(glitch)
	_fit_dashboard.call_deferred()
	credit_chips = CreditChips.new()
	credit_chips.label = stores_label
	add_child(credit_chips)
	power_fail = HudPowerFail.new()
	power_fail.hud = self
	power_fail.aids = [tracking, cue, chart_cue]
	add_child(power_fail)
	_update_labels()
	if ship:
		ship.drive.changed.connect(_update_labels)
	EventBus.credits_gained.connect(credit_chips.launch)

func lights_out() -> void:
	power_fail.lights_out()

func show_saving_indicator() -> void:
	if save_indicator_label:
		save_indicator_label.text = Loc.t(&"HUD_SAVING")
		save_indicator_label.visible = true

func hide_saving_indicator() -> void:
	if save_indicator_label:
		save_indicator_label.visible = false

func _fit_dashboard() -> void:
	if not dashboard:
		return
	var min_size = dashboard.get_combined_minimum_size()
	dashboard.offset_top = -min_size.y
	dashboard.offset_right = dashboard.offset_left + min_size.x
	_apply_dashboard_scale()


func _apply_dashboard_scale() -> void:
	if not dashboard:
		return
	dashboard.pivot_offset = Vector2(0.0, dashboard.size.y)
	dashboard.scale = Vector2.ONE * dashboard_scale
	boost_gauge.dial_scale = dashboard_scale
	cell_gauge.dial_scale = dashboard_scale

func _process(dt: float) -> void:
	_cede_corner()
	_power_up_step(dt)
	_update_labels()
	_place_scope_glow()

func _place_scope_glow() -> void:
	var at := boost_gauge.get_global_transform()
	var reach := (boost_gauge.rim_radius + DIAL_REACH) * at.get_scale().x if boost_gauge.is_visible_in_tree() else 0.0
	get_tree().call_group("ui_glow", "set_scope", at * boost_gauge.rim_center, reach)

func _cede_corner() -> void:
	var held := boot_log != null and boot_log.holds_corner()
	if held:
		if _power_t >= 0.0:
			_settle_pieces()
		dashboard.visible = false
	elif not dashboard.visible:
		dashboard.visible = true
		if boot_log and boot_log.handed_over:
			boot_log.handed_over = false
			_power_up()
		else:
			_settle_pieces()

func set_aboard(on: bool) -> void:
	aboard = on
	if _tracking:
		_tracking.visible = not on
	_cede_corner()

func _power_up() -> void:
	Sfx.play("powerup")
	_settle_pieces()
	for piece in dashboard_pieces:
		piece.modulate.a = 0.0
	_power_t = 0.0
	_power_roll = 0.0

func _power_up_step(dt: float) -> void:
	if _power_t < 0.0:
		return
	_power_t += dt
	_power_roll -= dt
	var reroll := _power_roll <= 0.0
	if reroll:
		_power_roll = POWER_ROLL
	var done := true
	for i in dashboard_pieces.size():
		var piece := dashboard_pieces[i]
		var local := _power_t - i * POWER_STAGGER
		if local < 0.0:
			done = false
			piece.modulate.a = 0.0
			continue
		if not _power_home.has(piece):
			_power_home[piece] = piece.position
		var home: Vector2 = _power_home[piece]
		if local < POWER_TIME:
			done = false
			if reroll:
				var warm := local / POWER_TIME
				var lit := _power_rng.randf() < 0.25 + 0.65 * warm
				piece.modulate = Color(Color.WHITE, _power_rng.randf_range(0.55, 1.0) if lit else _power_rng.randf_range(0.0, 0.12))
				var tear := _power_rng.randf_range(-1.0, 1.0) * POWER_TEAR * (1.0 - warm) if _power_rng.randf() < 0.4 else 0.0
				piece.position = home + Vector2(tear, 0.0)
		elif local < POWER_TIME + POWER_FLARE:
			done = false
			piece.position = home
			piece.modulate = Color.WHITE * POWER_FLARE_GAIN
		else:
			piece.position = home
			piece.modulate = Color.WHITE
	if done:
		_settle_pieces()

func _settle_pieces() -> void:
	for piece in dashboard_pieces:
		piece.modulate = Color.WHITE
		if _power_home.has(piece):
			piece.position = _power_home[piece]
	_power_home.clear()
	_power_t = -1.0

func dashboard_settled() -> bool:
	if not dashboard.visible or _power_t >= 0.0:
		return false
	for piece in dashboard_pieces:
		if piece.modulate != Color.WHITE:
			return false
	return true

func _update_labels() -> void:
	if gs == null: return
	var cell: Cell = gs.cell
	cell_gauge.set_cell(cell.ratio(), cell.level(), cell.reserve_ratio(), cell.jumps, cell.capacity)
	boost_gauge.set_cell(cell.aux_ceiling(),
			CellGauge.color_for(cell.level()))
	day_label.text = DAY_BEAT.day_text(Calendar.day)
	corner.visible = dashboard.visible
	stores_label.text = Loc.t(&"COMMON_CREDITS") % maxi(0, gs.stores - credit_chips.unlanded() - ScrapIntake.owed_in(get_tree()))
	stores_label.reset_size()

	if boost_gauge:
		if ship and is_instance_valid(ship):
			boost_gauge.set_fuel(ship.drive.fuel, ship.drive.max_fuel)
		else:
			boost_gauge.set_fuel(0.0, 100.0)
