extends Control
class_name CellGauge

## The ship's Aux cell (Cell) wrapped around the minimap's left rim: the fuel arc's mirror.
## Ten blocks climbing from the bottom, the top lit one filling part-way like the fuel's:
## blue while the cell is OK, orange LOW, rust on the reserve; empty blocks a dim blue. A
## lightning bolt stands outside the arc's foot, dim blue when OK and in the cell's colour
## once it warns.
##
## On the reserve the blocks go dark rust, a thin rust line inside the arc counts the reserve
## down, and the bolt gives way to a blinking `REST` lettered round the rim like BoostGauge's
## AUX (tops toward the dial, so on this side it reads downward).
##
## A spend that takes cell at once (a ping, a repair) flashes the stretch it took in rust,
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
## The bolt, px: its foot level with the foot of the arc's outer edge, its right edge
## BOLT_GAP clear of that edge at the bolt's top (where the arc comes closest).
const BOLT_SIZE := Vector2(11.0, 17.0)
const BOLT_GAP := 3.0
## The bolt's outline on a 6 x 9 grid, scaled to BOLT_SIZE.
const BOLT_POINTS := [Vector2(3.6, 0.0), Vector2(0.4, 5.0), Vector2(2.6, 5.0), Vector2(1.8, 9.0),
		Vector2(5.6, 3.6), Vector2(3.4, 3.6)]
const BOLT_GRID := Vector2(6.0, 9.0)
## `REST` outside the arc, one letter at each fraction of the sweep up from the bottom, read
## downward; letter centres LABEL_OFFSET px outside the arc's outer edge (where the old hull bar's HP sat).
const TAG := "REST"
const TAG_AT := [0.24, 0.17, 0.10, 0.03]
const TAG_SIZE := 8
const LABEL_OFFSET := 7.0
## REST blinks: lit this much of each period, in seconds. The reserve line breathes with it.
const BLINK_PERIOD := 0.7
const BLINK_LIT := 0.45
## The reserve line's stroke, and the dark rust of the spent blocks behind it.
const RESERVE_WIDTH := 2.0
const RESERVE_EMPTY_ALPHA := 0.3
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

## The last spend: the stretch of the arc it took (fractions of the sweep from the bottom,
## low..high) and the seconds of flash left.
var flash_from := 0.0
var flash_to := 0.0
var flash := 0.0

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
	set_process(flash > 0.0 or level == Cell.Level.RESERVE)
	if changed:
		queue_redraw()


## How far up the sweep the cell's light reaches: the blocks' share, or on the reserve the
## reserve line's.
static func _arc_share(r: float, reserve_r: float, lvl: Cell.Level) -> float:
	return reserve_r if lvl == Cell.Level.RESERVE else r


## The blocks' colour at `lvl`.
static func color_for(lvl: Cell.Level) -> Color:
	match lvl:
		Cell.Level.LOW:
			return Colors.ORANGE
		Cell.Level.RESERVE:
			return Colors.DANGER
	return Colors.CELL


## The bolt's colour at `lvl`: dim blue while the cell is fine, the cell's colour once it warns.
static func bolt_color(lvl: Cell.Level) -> Color:
	return Colors.CELL_DIM if lvl == Cell.Level.OK else color_for(lvl)


## How many of the blocks show light at `r` of a full cell: any cell left lights one.
static func lit_blocks(r: float) -> int:
	return clampi(ceili(r * SEGMENTS - 0.001), 0, SEGMENTS)


## How full block `i` (0 = bottom) is at `r` of a full cell, 0..1.
static func block_fill(r: float, i: int) -> float:
	return clampf(r * SEGMENTS - i, 0.0, 1.0)


## Whether REST is on the lit half of its blink at time `t` (s).
static func tag_lit(t: float) -> bool:
	return fmod(t, BLINK_PERIOD) < BLINK_LIT


## The radius of the arc's outer edge for a rim of `radius`.
static func outer_radius(radius: float) -> float:
	return radius + OFFSET + WIDTH / 2.0


## Where the bolt sits for a rim at `center`, `radius`: outside the arc, its foot level with
## the foot of the arc's outer edge, its right edge BOLT_GAP clear of that edge at its top.
static func bolt_rect(center: Vector2, radius: float) -> Rect2:
	var r := outer_radius(radius)
	var foot := center.y + sin(PI - ARC) * r
	var top := foot - BOLT_SIZE.y
	var right := center.x - sqrt(r * r - pow(top - center.y, 2.0)) - BOLT_GAP
	return Rect2(Vector2(right - BOLT_SIZE.x, top), BOLT_SIZE)


## The angle of `share` of the sweep up from the bottom. 9 o'clock is PI; y is down, so
## PI - ARC is the bottom and the angle climbs upward.
static func angle_at(share: float) -> float:
	return PI - ARC + ARC * 2.0 * share


## Whether REST is showing (a playtest reads it).
func shows_rest() -> bool:
	return level == Cell.Level.RESERVE


func _process(delta: float) -> void:
	flash = maxf(flash - delta, 0.0)
	if flash <= 0.0 and level != Cell.Level.RESERVE:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var r := rim_radius + OFFSET
	var span := ARC * 2.0 / SEGMENTS
	var gap := BLOCK_GAP / r
	var on_reserve := level == Cell.Level.RESERVE
	var color := color_for(level)
	var empty := Color(Colors.DANGER, RESERVE_EMPTY_ALPHA) if on_reserve else Colors.CELL_DIM
	for i in SEGMENTS:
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
	if on_reserve:
		if tag_lit(t):
			_draw_tag(outer_radius(rim_radius) + LABEL_OFFSET)
	else:
		_draw_bolt()


func _draw_bolt() -> void:
	var rect := bolt_rect(rim_center, rim_radius)
	var points := PackedVector2Array()
	for p: Vector2 in BOLT_POINTS:
		points.append(rect.position + p / BOLT_GRID * rect.size)
	draw_colored_polygon(points, bolt_color(level))


func _draw_tag(radius: float) -> void:
	var font := get_theme_default_font()
	for i in TAG.length():
		var letter := TAG[i]
		var angle := angle_at(TAG_AT[i])
		var glyph := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE)
		draw_set_transform(rim_center + Vector2.from_angle(angle) * radius, angle - PI / 2.0)
		draw_string(font, Vector2(-glyph.x / 2.0, font.get_ascent(TAG_SIZE) - glyph.y / 2.0), letter,
				HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, Colors.DANGER)
	draw_set_transform(Vector2.ZERO)


func _arc(r: float, from: float, to: float, color: Color, width: float) -> void:
	var points := maxi(2, ceili(absf(to - from) / deg_to_rad(4.0)) + 1)
	draw_arc(rim_center, r, from, to, points, color, width, false)
