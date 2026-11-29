extends Control
class_name ShiftGauge

## The pilot's shift (ShiftClock) on the dashboard: `SHFT` and ten blocks in a row over
## the minimap dial's right half, where the fuel arc is. Mustard while there is plenty, orange
## below ShiftClock.LOW_RATIO, and at empty the bar is rust and a `REST` tag blinks beside
## it until the pilot sleeps. Built like the rim gauges: the same block stroke and gap, the
## same 8px lettering, dim mustard for empty blocks.
##
## HUD feeds it every frame through set_shift. Names no class but ShiftClock's.

const SEGMENTS := 10
const LABEL := "SHFT"
const TAG := "REST"
const TEXT_SIZE := 8
## The row's height, and the blocks' stroke (BoostGauge's fuel arc is as thick).
const HEIGHT := 12.0
const BLOCK_HEIGHT := BoostGauge.FUEL_WIDTH
const BLOCK_GAP := BoostGauge.BLOCK_GAP
## The blocks run over the fuel arc: from above the dial's centre out to the arc's outer
## edge (BoostGauge: rim centre x 96, radius 70, the arc 8..14 px outside it), px in the dial.
## SHFT is set to their left and REST to their right, TAG_GAP from them.
const BAR_LEFT := 92.0
const BAR_RIGHT := 96.0 + 70.0 + BoostGauge.FUEL_OFFSET + BoostGauge.FUEL_WIDTH
const TAG_GAP := 5.0
## REST blinks: lit this much of each period, in seconds.
const BLINK_PERIOD := 0.7
const BLINK_LIT := 0.45

var ratio := 1.0
var level := ShiftClock.Level.OK


func _init() -> void:
	name = "ShiftGauge"
	custom_minimum_size = Vector2(0.0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_shift(r: float, lvl: ShiftClock.Level) -> void:
	var changed := not is_equal_approx(r, ratio) or lvl != level
	ratio = clampf(r, 0.0, 1.0)
	level = lvl
	if changed or level == ShiftClock.Level.EMPTY:
		queue_redraw()


## The bar's colour at `lvl`.
static func color_for(lvl: ShiftClock.Level) -> Color:
	match lvl:
		ShiftClock.Level.LOW:
			return Colors.ORANGE
		ShiftClock.Level.EMPTY:
			return Colors.DANGER
	return Colors.PRIMARY


## How many of the blocks are lit at `r` of a full shift: any shift left lights one.
static func lit_blocks(r: float) -> int:
	return clampi(ceili(r * SEGMENTS - 0.001), 0, SEGMENTS)


## Whether the REST tag is on the lit half of its blink at time `t` (s).
static func tag_lit(t: float) -> bool:
	return fmod(t, BLINK_PERIOD) < BLINK_LIT


## Whether REST is showing right now (a playtest reads it).
func shows_rest() -> bool:
	return level == ShiftClock.Level.EMPTY


func _draw() -> void:
	var font := get_theme_default_font()
	var color := color_for(level)
	var baseline := (HEIGHT + font.get_ascent(TEXT_SIZE) - font.get_descent(TEXT_SIZE)) / 2.0
	var label_w := font.get_string_size(LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	draw_string(font, Vector2(BAR_LEFT - TAG_GAP - label_w, baseline), LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE,
		Colors.PRIMARY if level == ShiftClock.Level.OK else color)
	var lit := lit_blocks(ratio)
	var w := (BAR_RIGHT - BAR_LEFT - BLOCK_GAP * (SEGMENTS - 1)) / SEGMENTS
	var top := (HEIGHT - BLOCK_HEIGHT) / 2.0
	var empty_edge := Colors.DANGER if level == ShiftClock.Level.EMPTY else Colors.PRIMARY_DIM
	for i in SEGMENTS:
		var rect := Rect2(floorf(BAR_LEFT + i * (w + BLOCK_GAP)), top, maxf(floorf(w), 1.0), BLOCK_HEIGHT)
		if i < lit:
			draw_rect(rect, color)
		else:
			draw_rect(rect.grow(-0.5), empty_edge, false, 1.0)
	if shows_rest() and tag_lit(Time.get_ticks_msec() / 1000.0):
		draw_string(font, Vector2(BAR_RIGHT + TAG_GAP, baseline), TAG, HORIZONTAL_ALIGNMENT_LEFT, -1,
			TEXT_SIZE, Colors.DANGER)
