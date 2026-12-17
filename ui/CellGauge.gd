extends Control
class_name CellGauge

const SEGMENTS := 10
const ARC := BoostGauge.ARC
const OFFSET := BoostGauge.FUEL_OFFSET
const WIDTH := BoostGauge.FUEL_WIDTH
const BLOCK_GAP := BoostGauge.BLOCK_GAP
const NAME := &"HUD_BAT"
const TAG := &"COMMON_REST"
const NAME_AT := BoostGauge.NAME_AT * Vector2(-1.0, 1.0)
const BLINK_PERIOD := 0.7
const BLINK_LIT := 0.45
const RESERVE_WIDTH := 2.0
const WARN_EMPTY_ALPHA := BoostGauge.WARN_EMPTY_ALPHA
const SPEND_MIN := 1.0
const FLASH_TIME := 1.4
const FLASH_FLICKER := 0.18
const FLASH_FLICKER_LIT := 0.1

@export var rim_center := Vector2(80, 80)
@export var rim_radius := 70.0

var ratio := 1.0
var level := Cell.Level.OK
var reserve_ratio := 1.0
var dial_scale := 1.0

var flash_from := 0.0
var flash_to := 0.0
var flash := 0.0

var countdown := -1.0
var blocks_left := SEGMENTS

var _fed := false
var _jumps := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_cell(r: float, lvl: Cell.Level, reserve_r := 1.0, jumps := 0, full := Cell.LENGTH) -> void:
	r = clampf(r, 0.0, 1.0)
	if jumps != _jumps:
		_jumps = jumps
		_fed = false
	reserve_r = clampf(reserve_r, 0.0, 1.0)
	if _fed:
		var seconds := (ratio - r) * full + (reserve_ratio - reserve_r) * Cell.RESERVE
		var top := _arc_share(ratio, reserve_ratio, level)
		var bottom := 0.0 if lvl == Cell.Level.RESERVE and level != Cell.Level.RESERVE \
				else _arc_share(r, reserve_r, lvl)
		if seconds > SPEND_MIN and top > bottom:
			flash_to = top
			flash_from = bottom
			flash = FLASH_TIME
	_fed = true
	var changed := not is_equal_approx(r, ratio) or lvl != level or not is_equal_approx(reserve_r, reserve_ratio)
	ratio = r
	level = lvl
	reserve_ratio = reserve_r
	set_process(flash > 0.0 or level != Cell.Level.OK)
	if changed:
		queue_redraw()


static func _arc_share(r: float, reserve_r: float, lvl: Cell.Level) -> float:
	return reserve_r if lvl == Cell.Level.RESERVE else r


static func color_for(lvl: Cell.Level) -> Color:
	return Colors.GAUGE_BATTERY if lvl == Cell.Level.OK else Colors.DANGER


static func lit_blocks(r: float) -> int:
	return clampi(ceili(r * SEGMENTS - 0.001), 0, SEGMENTS)


static func block_fill(r: float, i: int) -> float:
	return clampf(r * SEGMENTS - i, 0.0, 1.0)


static func tag_lit(t: float) -> bool:
	return fmod(t, BLINK_PERIOD) < BLINK_LIT


static func angle_at(share: float) -> float:
	return PI - ARC + ARC * 2.0 * share


static func clock(seconds: float) -> String:
	var s := ceili(maxf(seconds, 0.0))
	return "%d:%02d" % [s / 60, s % 60]


func tag() -> String:
	if level != Cell.Level.RESERVE:
		return Loc.t(NAME)
	return clock(countdown) if countdown >= 0.0 else Loc.t(TAG)


func shows_rest() -> bool:
	return level == Cell.Level.RESERVE


func _process(delta: float) -> void:
	flash = maxf(flash - delta, 0.0)
	if flash <= 0.0 and level == Cell.Level.OK:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var r := rim_radius + OFFSET
	var span := ARC * 2.0 / SEGMENTS
	var gap := BLOCK_GAP / r
	var on_reserve := level == Cell.Level.RESERVE
	var color := color_for(level)
	var empty := Colors.HUD_EMPTY if level == Cell.Level.OK else Color(Colors.DANGER, WARN_EMPTY_ALPHA)
	for i in blocks_left:
		var bottom := angle_at(float(i) / SEGMENTS) + gap / 2.0
		var top := bottom + span - gap
		_arc(r, bottom, top, empty, WIDTH)
		var fill := 0.0 if on_reserve else block_fill(ratio, i)
		if fill > 0.0:
			_arc(r, bottom, lerpf(bottom, top, fill), color, WIDTH)
	if on_reserve and reserve_ratio > 0.0:
		var line := Color(Colors.DANGER, 0.9 if tag_lit(t) else 0.45)
		_arc(r, angle_at(0.0), angle_at(reserve_ratio), line, RESERVE_WIDTH)
	if flash > 0.0 and flash_to > flash_from:
		var lit := fmod(t, FLASH_FLICKER) < FLASH_FLICKER_LIT
		var bite := Color(Colors.DANGER, flash / FLASH_TIME * (1.0 if lit else 0.55))
		_arc(r, angle_at(flash_from), angle_at(flash_to), bite, WIDTH + 1.0)
	var ink := Colors.HUD_NAME
	if level != Cell.Level.OK:
		ink = color if tag_lit(t) or tag() != Loc.t(TAG) and on_reserve else Color(color, BoostGauge.BLINK_DIM)
	BoostGauge.draw_name(self, rim_center + NAME_AT, tag(), ink, true, dial_scale)


func _arc(r: float, from: float, to: float, color: Color, width: float) -> void:
	var points := maxi(2, ceili(absf(to - from) / deg_to_rad(4.0)) + 1)
	draw_arc(rim_center, r, from, to, points, color, width, true)
