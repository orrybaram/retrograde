extends Control
class_name BoostGauge

## The boost gauge wrapped around the minimap's right rim. Fuel only ever pays for the
## boost, so the tank reads as blocks climbing the rim (one per FUEL_PER_BLOCK, the same
## unit as the hull bar), and a bar outside their lower half shows what the engine is
## putting out right now: 1x on ordinary thrust, the boost multiplier on a burn. Ordinary
## thrust runs on aux power, so a low-fuel cough only drops the bar back to 1x. Its name, BST,
## sits under the arc's foot and goes red with it when the tank runs low.
##
## The cruise notch sits at the Aux cell's ceiling (Cell.aux_ceiling): 1x while the cell is
## fine, sliding down toward FLOOR as it runs low, with a dim ghost tick left at 1x. It takes
## the cell's colour once the cell warns (CellGauge.color_for). HUD feeds it through set_cell.
##
## Until its regulator is off (Ship.has_boost) a stock ship has no Burn: the tank's blocks, the
## bar past 1x and the name are drawn greyed out (OFF), there but dead; only the stretch up to 1x
## and its cruise notch work.
##
## Shares the minimap's centre and sits outside its clip mask, so the arcs can draw past
## the scope's edge. HUD feeds it the tank through set_fuel; it reads the ship's wants
## itself for the engine bar.

const FUEL_PER_BLOCK := 10.0
## Half-sweep of the fuel arc either side of 3 o'clock. y is down, so +ARC is the bottom.
const ARC := deg_to_rad(62.0)
## Radial distances outside the minimap rim, px, and stroke widths.
const FUEL_OFFSET := 8.0
const FUEL_WIDTH := 4.0
const BLOCK_GAP := 3.5
const ENGINE_OFFSET := 17.0
const ENGINE_WIDTH := 3.0
## The engine bar runs from the bottom of the fuel arc to 3 o'clock, 0x to this.
## The boost multiplier sits just under it, so the rust band at the top is short.
const ENGINE_SCALE := 3.0
## How fast the bar chases the engine, per second, rising and falling.
const ENGINE_RISE := 10.0
const ENGINE_FALL := 4.0
## How far the bar flutters on a burn, in multiplier units.
const FLUTTER := 0.15
## The notch where ordinary thrust tops out. It cuts across the bar and stands off its
## outer edge, so it still reads with the fill running through it.
const CRUISE_NOTCH_WIDTH := 2.0
const CRUISE_NOTCH_LENGTH := 5.0  # past the bar's outer edge
## Where 1x was, while the notch has slid below it.
const GHOST_NOTCH_WIDTH := 1.0
const GHOST_NOTCH_LENGTH := 3.0
## The gauge's name, level under the foot of the arc: where it starts, from the centre.
const NAME := "BST"
const NAME_AT := Vector2(40.0, 78.0)
const NAME_OUTLINE := 4
## Alpha the fuel blocks drop to on the dim half of a low-fuel blink.
const BLINK_DIM := 0.35
## The empty blocks of a tank (or cell) running low: its red, this faint.
const WARN_EMPTY_ALPHA := 0.3
## The tank, the Burn's stretch and the name while the boost is still shut: grey, not lit.
const OFF := Color(Colors.HULL_MID, 0.8)
const OFF_NAME := Color(Colors.HULL_LIGHT, 0.6)

@export var rim_center := Vector2(80, 80)
@export var rim_radius := 70.0

var ship: Ship = null
## The scale the dial is drawn at (HUD), undone for its lettering (draw_name).
var dial_scale := 1.0
var fuel := 0.0
var max_fuel := 100.0
var engine := 0.0  # shown multiplier, eased toward engine_output()
## The Aux ceiling (the notch's multiplier) and the notch's colour, from the cell.
var aux_ceiling := 1.0
## The ship's boost is open: the tank and the Burn's stretch of the bar are drawn.
var _rig := true
var notch_color := Colors.GAUGE_BATTERY

var _burning := false
var _flutter := 0.0
var _rng := RandomNumberGenerator.new()  # VFX: never RNG.rng, it would shift gameplay rolls

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_fuel(current: float, max_val: float) -> void:
	fuel = current
	max_fuel = max_val
	queue_redraw()

## The cell's Aux `ceiling` (0..1) and the notch's `color`.
func set_cell(ceiling: float, color: Color) -> void:
	if is_equal_approx(ceiling, aux_ceiling) and color == notch_color:
		return
	aux_ceiling = clampf(ceiling, 0.0, 1.0)
	notch_color = color
	queue_redraw()

## The tank is running low, so the gauge and its name go red.
static func is_low(current: float, max_val: float) -> bool:
	return Drive.level_for(current, max_val) != Drive.Level.OK

static func fuel_color(current: float, max_val: float) -> Color:
	return Colors.DANGER if is_low(current, max_val) else Colors.GAUGE_BOOST

static func block_count(max_val: float) -> int:
	return ceili(max_val / FUEL_PER_BLOCK)

## How full block `i` (0 = bottom) is, 0..1.
static func block_fill(current: float, i: int) -> float:
	return clampf(current / FUEL_PER_BLOCK - i, 0.0, 1.0)

## The thrust multiplier the engine is putting out. The boost only multiplies thrust,
## so boosting without thrusting is still nothing.
static func engine_output(thrusting: bool, boosting: bool, boost_multiplier: float) -> float:
	if not thrusting:
		return 0.0
	return boost_multiplier if boosting else 1.0

## Whether the blink is on its dim half at time `t`. Low fuel blinks, critical blinks
## faster. A dry tank holds still: a gauge flashing from
## the first frame is noise.
static func blink_dim(current: float, max_val: float, t: float) -> bool:
	var level := Drive.level_for(current, max_val)
	if current <= 0.0 or level == Drive.Level.OK:
		return false
	var period := 0.5 if level == Drive.Level.CRITICAL else 1.0
	return fmod(t, period) > period * 0.6

func _process(delta: float) -> void:
	# Boost still shut: only the stretch up to 1x is drawn (Ship.has_boost)
	var rig := ship == null or not is_instance_valid(ship) or ship.has_boost()
	if rig != _rig:
		_rig = rig
		queue_redraw()
	var target := 0.0
	_burning = false
	if ship and is_instance_valid(ship) and not ship.is_locked_to_planet() and not ship.is_landed_on_planet():
		var thrusting := ship.want_thrust or ship.want_reverse_thrust
		_burning = ship.drive.is_lit()
		# The cell derates every thrust (Ship.effective_thrust), so the bar tops out at its notch
		target = engine_output(thrusting, _burning, ship.boost_power_multiplier) * aux_ceiling
	var rate := ENGINE_RISE if target > engine else ENGINE_FALL
	engine += (target - engine) * minf(1.0, delta * rate)
	_flutter = _rng.randf_range(-FLUTTER, FLUTTER) * 0.5 if _burning else 0.0
	queue_redraw()

func _draw() -> void:
	_draw_fuel()
	_draw_engine()

func _draw_fuel() -> void:
	var total := block_count(max_fuel)
	if total <= 0:
		return
	var r := rim_radius + FUEL_OFFSET
	var span := ARC * 2.0 / total
	var gap := BLOCK_GAP / r
	if not _rig:
		draw_name(self, rim_center + NAME_AT, NAME, OFF_NAME, false, dial_scale)
		for i in total:
			var bottom := ARC - i * span - gap / 2.0
			_arc(r, bottom, bottom - span + gap, OFF, FUEL_WIDTH)
		return
	var color := fuel_color(fuel, max_fuel)
	var low := is_low(fuel, max_fuel)
	var empty := Color(Colors.DANGER, WARN_EMPTY_ALPHA) if low else Colors.HUD_EMPTY
	if blink_dim(fuel, max_fuel, Time.get_ticks_msec() / 1000.0):
		color.a = BLINK_DIM
	draw_name(self, rim_center + NAME_AT, NAME, color if low else Colors.HUD_NAME, false, dial_scale)
	for i in total:
		var bottom := ARC - i * span - gap / 2.0
		var top := bottom - span + gap
		_arc(r, bottom, top, empty, FUEL_WIDTH)
		var fill := block_fill(fuel, i)
		if fill > 0.0:
			_arc(r, bottom, lerpf(bottom, top, fill), color, FUEL_WIDTH)

func _draw_engine() -> void:
	var r := rim_radius + ENGINE_OFFSET
	var boost := ship.boost_power_multiplier if ship and is_instance_valid(ship) else 2.667
	var top := ENGINE_SCALE if _rig else 1.0
	_arc(r, _engine_angle(0.0), _engine_angle(top), Colors.HUD_EMPTY, ENGINE_WIDTH)
	if _rig:
		_arc(r, _engine_angle(boost), _engine_angle(ENGINE_SCALE), Color(Colors.DANGER, 0.6), ENGINE_WIDTH)
	else:
		_arc(r, _engine_angle(1.0), _engine_angle(ENGINE_SCALE), OFF, ENGINE_WIDTH)
	var shown := clampf(engine + _flutter, 0.0, top)
	if shown > 0.03:
		_arc(r, _engine_angle(0.0), _engine_angle(shown), Colors.GAUGE_ENGINE, ENGINE_WIDTH)
	var outer := r + ENGINE_WIDTH / 2.0
	if aux_ceiling < 0.999:
		_notch(1.0, r, outer + GHOST_NOTCH_LENGTH, Colors.HUD_NAME, GHOST_NOTCH_WIDTH)
	_notch(aux_ceiling, r, outer + CRUISE_NOTCH_LENGTH, notch_color, CRUISE_NOTCH_WIDTH)

## A tick across the engine bar (radius `r`) at `multiplier`, out to `to` px from the centre.
func _notch(multiplier: float, r: float, to: float, color: Color, width: float) -> void:
	var at := Vector2.from_angle(_engine_angle(multiplier))
	draw_line(rim_center + at * (r - ENGINE_WIDTH / 2.0 - 1.0), rim_center + at * to, color, width, true)

## A gauge's name in the terminal's font, its top at `at` and starting there, or ending there
## if `ends`. The dial is drawn scaled up by `dial`; undone here, so the letters keep the font's size.
static func draw_name(canvas: CanvasItem, at: Vector2, words: String, color: Color, ends: bool, dial: float) -> void:
	var font := TerminalScreen.FONT
	var text_size := TerminalScreen.SMALL
	canvas.draw_set_transform(at, 0.0, Vector2.ONE / dial)
	var from := Vector2(0.0, font.get_ascent(text_size))
	if ends:
		from.x = -font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	canvas.draw_string_outline(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, NAME_OUTLINE, Colors.HUD_RIM)
	canvas.draw_string(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, color)
	canvas.draw_set_transform(Vector2.ZERO)

## 0x sits at the bottom of the fuel arc, ENGINE_SCALE at 3 o'clock.
func _engine_angle(multiplier: float) -> float:
	return engine_angle(multiplier)

static func engine_angle(multiplier: float) -> float:
	return lerpf(ARC, 0.0, multiplier / ENGINE_SCALE)

## The angle the cruise notch is drawn at.
func cruise_notch_angle() -> float:
	return engine_angle(aux_ceiling)

func _arc(r: float, from: float, to: float, color: Color, width: float) -> void:
	var points := maxi(2, ceili(absf(to - from) / deg_to_rad(4.0)) + 1)
	draw_arc(rim_center, r, from, to, points, color, width, true)
