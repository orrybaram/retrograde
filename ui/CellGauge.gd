extends Control
class_name CellGauge

## The ship's Aux cell (Cell) wrapped around the minimap's left rim: the fuel arc's mirror.
## Ten blocks climbing from the bottom, the top lit one filling part-way like the fuel's:
## green while the cell is OK, red once it is LOW. Its name, BAT, sits under the arc's foot,
## dim until the cell warns and then blinking red with it.
##
## On the reserve the blocks go dark red, a thin red line inside the arc counts the reserve
## down, and the name gives way to a blinking REST. Over the last minute REST becomes a clock
## (`countdown`), and once the power goes the blocks drop out from the top (`blocks_left`).
##
## A spend that takes cell at once (a ping, a repair) flashes the stretch it took in red,
## fading over FLASH_TIME. It is told apart from the flight drain by size: a frame's drain is
## a fraction of a second, a spend is more than SPEND_MIN.
##
## Shares the minimap's centre and sits outside its clip mask, like BoostGauge. HUD feeds it
## every frame through set_cell. Names no class but Cell's (and BoostGauge's constants).

const SEGMENTS := 10
## BoostGauge's fuel arc, mirrored: half-sweep either side of 9 o'clock, radial offset
## outside the rim, stroke width, gap between blocks.
const ARC := BoostGauge.ARC
const OFFSET := BoostGauge.FUEL_OFFSET
const WIDTH := BoostGauge.FUEL_WIDTH
const BLOCK_GAP := BoostGauge.BLOCK_GAP
const NAME := "BAT"
const TAG := "REST"
## Where the name ends, from the minimap's centre (BoostGauge's starts as far the other side).
const NAME_AT := BoostGauge.NAME_AT * Vector2(-1.0, 1.0)
## REST and the name blink: lit this much of each period, in seconds. The reserve line
## breathes with it.
const BLINK_PERIOD := 0.7
const BLINK_LIT := 0.45
## The reserve line's stroke, and the dark red of the spent blocks behind it.
const RESERVE_WIDTH := 2.0
const WARN_EMPTY_ALPHA := BoostGauge.WARN_EMPTY_ALPHA
## A drop of more than this many seconds of cell between two feeds is a spend, and flashes.
const SPEND_MIN := 1.0
## Seconds a spend's flash takes to fade, and its flicker (period, lit share of it).
const FLASH_TIME := 1.4
const FLASH_FLICKER := 0.18
const FLASH_FLICKER_LIT := 0.1

@export var rim_center := Vector2(80, 80)
@export var rim_radius := 70.0

## How much of the cell is left, 0..1 (0 on reserve); its level; how much reserve is left.
var ratio := 1.0
var level := Cell.Level.OK
var reserve_ratio := 1.0
## The scale the dial is drawn at (HUD), undone for its lettering (BoostGauge.draw_name).
var dial_scale := 1.0

## The last spend: the stretch of the arc it took (fractions of the sweep from the bottom,
## low..high) and the seconds of flash left.
var flash_from := 0.0
var flash_to := 0.0
var flash := 0.0

## Seconds of flight left, shown as a clock in place of REST; below 0 there is none.
var countdown := -1.0
## How many blocks are still drawn, from the bottom: the power going takes them one by one.
var blocks_left := SEGMENTS

var _fed := false
var _jumps := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The cell now: `r` of it left (0..1), at `lvl`, with `reserve_r` of the reserve left. A drop
## bigger than SPEND_MIN seconds (of a `full`-second cell) since the last feed flashes. The
## first feed only sets it.
func set_cell(r: float, lvl: Cell.Level, reserve_r := 1.0, jumps := 0, full := Cell.LENGTH) -> void:
	r = clampf(r, 0.0, 1.0)
	# A load or the dev panel set the cell outright: nothing was spent
	if jumps != _jumps:
		_jumps = jumps
		_fed = false
	reserve_r = clampf(reserve_r, 0.0, 1.0)
	if _fed:
		var seconds := (ratio - r) * full + (reserve_ratio - reserve_r) * Cell.RESERVE
		var top := _arc_share(ratio, reserve_ratio, level)
		# A spend that runs the cell onto its reserve flashes the blocks it emptied.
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


## How far up the sweep the cell's light reaches: the blocks' share, or on the reserve the
## reserve line's.
static func _arc_share(r: float, reserve_r: float, lvl: Cell.Level) -> float:
	return reserve_r if lvl == Cell.Level.RESERVE else r


## The blocks' colour at `lvl`: the battery's green, or red once the cell warns.
static func color_for(lvl: Cell.Level) -> Color:
	return Colors.GAUGE_BATTERY if lvl == Cell.Level.OK else Colors.DANGER


## How many of the blocks show light at `r` of a full cell: any cell left lights one.
static func lit_blocks(r: float) -> int:
	return clampi(ceili(r * SEGMENTS - 0.001), 0, SEGMENTS)


## How full block `i` (0 = bottom) is at `r` of a full cell, 0..1.
static func block_fill(r: float, i: int) -> float:
	return clampf(r * SEGMENTS - i, 0.0, 1.0)


## Whether REST is on the lit half of its blink at time `t` (s).
static func tag_lit(t: float) -> bool:
	return fmod(t, BLINK_PERIOD) < BLINK_LIT


## The angle of `share` of the sweep up from the bottom. 9 o'clock is PI; y is down, so
## PI - ARC is the bottom and the angle climbs upward.
static func angle_at(share: float) -> float:
	return PI - ARC + ARC * 2.0 * share


## `seconds` as the clock shows it: "0:42", a part-second still counted.
static func clock(seconds: float) -> String:
	var s := ceili(maxf(seconds, 0.0))
	return "%d:%02d" % [s / 60, s % 60]


## What sits under the arc's foot: BAT, REST on the reserve, the clock at the end of it.
func tag() -> String:
	if level != Cell.Level.RESERVE:
		return NAME
	return clock(countdown) if countdown >= 0.0 else TAG


## Whether REST is showing (a playtest reads it).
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
		ink = color if tag_lit(t) or tag() != TAG and on_reserve else Color(color, BoostGauge.BLINK_DIM)
	BoostGauge.draw_name(self, rim_center + NAME_AT, tag(), ink, true, dial_scale)


func _arc(r: float, from: float, to: float, color: Color, width: float) -> void:
	var points := maxi(2, ceili(absf(to - from) / deg_to_rad(4.0)) + 1)
	draw_arc(rim_center, r, from, to, points, color, width, true)
