extends Control
class_name HarvestMeter

## Terminal-style harvest meter drawn just under the ship. HARVEST over a row of cells:
## the HarvestTiming sweep's sweet zone, its PERFECT slice and the moving marker. It comes
## up with the first press and stays between cuts until the scrap breaks. A landed cut
## shows on the bar, never as words: a PERFECT throws a sparkle from where it was let go.
## Added to the HUD at runtime.
##
## It follows whatever is being worked - a scrap node in the cone, or an ore seam under
## a landed ship. Both answer `harvest_timing()`, `is_harvesting()` and `harvest_spent()`,
## and a scrap also `harvest_engaged()`; that is all the meter needs, so `_source` is left
## untyped.

const BAR_SIZE := Vector2(180, 6)
const OFFSET_Y := 62.0
const FONT_SIZE := TerminalScreen.SMALL
## The words' baseline over the bar.
const TEXT_RISE := Vector2(0, -8)
const OUTLINE := 4
const LABEL := "HARVEST"
## The bar is a row of cells that light as the sweep passes.
const CELLS := 30
const CELL_GAP := 2.0
## How much taller the cell under the marker stands, px.
const HEAD_RISE := 6.0
## How long a landed cut shows on the bar (the sparkle, the tint), s.
const FLASH_TIME := 0.7
## The sparkle a PERFECT cut throws: rays from the marker, and the ring.
const SPARK_RAYS := 8
const SPARK_STAR := 26.0
const SPARK_REACH := 44.0
const SPARK_RING := 36.0

var _source = null  # the ScrapNode or OreDeposit being worked
var _ship: Node2D = null
var _alpha := 0.0
var _anchor := Vector2.ZERO  # last bar position, kept while the meter fades
var _flash_grade := HarvestTiming.Grade.NONE
var _flash_at := 0.0  # where on the bar (0..1) the cut was let go
var _flash_time := 0.0  # counts down from FLASH_TIME

func _ready() -> void:
	add_to_group("ship_meters")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.harvest_began.connect(_on_harvest_began)
	EventBus.harvest_hit.connect(_on_harvest_hit)

func _on_harvest_began(scrap: ScrapNode) -> void:
	_source = scrap

## The cut's grade shows on the bar itself, never as words: the label stays HARVEST.
## The meter keeps following the scrap between cuts; only the last one lets it go.
func _on_harvest_hit(node: Node, grade: HarvestTiming.Grade, _gem_ids: Array[String], final: bool) -> void:
	var timing: HarvestTiming = node.harvest_timing() if node and node.has_method("harvest_timing") else null
	_flash_at = timing.progress if timing else 0.0
	_flash_grade = grade
	_flash_time = FLASH_TIME
	if final:
		_source = null

## Whether the bar or its sparkle is still on screen: the prompt shares its place and
## waits (IndicatorManager).
func is_showing() -> bool:
	return _alpha > 0.0

## A seam never announces a beginning (it has no in-range phase), so the meter picks it
## up the moment the ship under it starts sweeping.
func _find_source() -> void:
	if _source != null and is_instance_valid(_source):
		return
	for node in get_tree().get_nodes_in_group("ore_deposits"):
		var seam := node as OreDeposit
		if seam and seam.is_harvesting():
			_source = seam
			return

## Up from the first press until the scrap breaks or the ship can no longer cut it, so
## the prompt and the meter don't take turns between cuts.
func _active() -> bool:
	if _source == null or not is_instance_valid(_source):
		return false
	var timing: HarvestTiming = _source.harvest_timing()
	if timing == null or _source.harvest_spent():
		return false
	if _source.has_method("harvest_engaged"):
		return _source.harvest_engaged()
	return _source.is_harvesting() or timing.progress > 0.0

func _process(delta: float) -> void:
	_flash_time = maxf(_flash_time - delta, 0.0)
	if _source == null:
		_find_source()
	var target := 1.0 if _active() or _flash_time > 0.0 else 0.0
	var prev := _alpha
	_alpha = move_toward(_alpha, target, delta * (10.0 if target > _alpha else 4.0))
	# Redraw on the frame alpha reaches 0 too, or the last faint frame stays on screen.
	if _alpha > 0.0 or prev > 0.0:
		queue_redraw()

func _draw() -> void:
	if _alpha <= 0.0:
		return
	if not _ship or not is_instance_valid(_ship):
		_ship = get_tree().get_first_node_in_group("ship") as Node2D
	if _ship:
		var screen := get_global_transform_with_canvas().affine_inverse() * _ship.get_global_transform_with_canvas().origin
		_anchor = screen + Vector2(-BAR_SIZE.x / 2.0, OFFSET_Y)

	var rect := Rect2(_anchor, BAR_SIZE)
	var a := _alpha
	draw_words(self, get_theme_default_font(), _anchor, LABEL, _c(Colors.HUD_LABEL, a))
	var timing: HarvestTiming = _source.harvest_timing() if _active() else null
	draw_cells(self, rect, timing, a, _flash_grade, _flash_time / FLASH_TIME)
	if _flash_grade == HarvestTiming.Grade.PERFECT and _flash_time > 0.0:
		var at := Vector2(rect.position.x + rect.size.x * _flash_at, rect.get_center().y)
		draw_sparkle(self, at, 1.0 - _flash_time / FLASH_TIME)

## Words over a bar whose top left is `at`, in the terminal's font with a thin dark rim.
static func draw_words(canvas: CanvasItem, font: Font, at: Vector2, text: String, color: Color) -> void:
	canvas.draw_string_outline(font, at + TEXT_RISE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE, _c(Colors.HUD_RIM, color.a))
	canvas.draw_string(font, at + TEXT_RISE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)

## The bar inside `rect` as a row of cells: the sweet zone, its PERFECT slice, the cells
## the sweep has passed, and the marker as the cell it is in, standing taller. With no
## timing (between the last cut and the fade) the row is empty. `flash` (1 -> 0) reddens
## the row after a botched cut (`grade` LATE or OVERLOAD).
static func draw_cells(canvas: CanvasItem, rect: Rect2, t: HarvestTiming, a: float, grade := HarvestTiming.Grade.NONE, flash := 0.0) -> void:
	var cell_w := (rect.size.x - CELL_GAP * (CELLS - 1)) / CELLS
	var pulse := 0.0
	if t and t.in_zone():
		pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 90.0)
	var botched := grade == HarvestTiming.Grade.LATE or grade == HarvestTiming.Grade.OVERLOAD
	var zone := Colors.HUD_ZONE.lerp(Colors.HUD_ZONE_BEST, pulse * 0.4)
	var best := Colors.HUD_ZONE_BEST.lerp(Colors.HUD_TEXT, pulse)
	for i in CELLS:
		var from := float(i) / CELLS
		var to := float(i + 1) / CELLS
		var color := Colors.HUD_EMPTY
		var height := rect.size.y
		if t:
			var mid := (from + to) / 2.0
			var in_zone := mid >= t.zone_start and mid <= t.zone_end
			if in_zone:
				var perfect := mid >= t.perfect_start() and mid <= t.perfect_end() \
					or (t.perfect_start() >= from and t.perfect_start() < to)
				color = best if perfect else zone
			elif to <= t.progress:
				color = Colors.DANGER.darkened(0.4) if t.progress > t.zone_end else Colors.HUD_FRAME
			if t.progress > from and t.progress <= to or (i == 0 and t.progress <= 0.0):
				color = Colors.DANGER if t.progress > t.zone_end else Colors.HUD_TEXT
				height += HEAD_RISE
		if botched and flash > 0.0:
			color = color.lerp(Colors.DANGER, flash * 0.8)
		var x := rect.position.x + i * (cell_w + CELL_GAP)
		canvas.draw_rect(Rect2(x, rect.get_center().y - height / 2.0, cell_w, height), _c(color, a))

## A PERFECT cut's sparkle at `at`, `k` running 0 -> 1 over its life: a four-point star
## with a smaller one turned across it, popping and shrinking, a diamond ring opening round it, and small diamonds flung out
## along eight rays, the long ones and the short ones taking turns.
static func draw_sparkle(canvas: CanvasItem, at: Vector2, k: float) -> void:
	var fade := 1.0 - k
	# The star: overshoots in, holds, then shrinks away
	var grow := minf(k / 0.12, 1.0)
	var pop := (1.0 + 0.3 * sin(grow * PI)) * grow * (1.0 - smoothstep(0.45, 1.0, k))
	if pop > 0.02:
		canvas.draw_colored_polygon(_star(at, SPARK_STAR * pop, 6.0 * pop, 0.0), _c(Colors.HUD_TEXT, 1.0))
		canvas.draw_colored_polygon(_star(at, SPARK_STAR * 0.55 * pop, 4.0 * pop, PI / 4.0), _c(Colors.HUD_ZONE_BEST, 1.0))
	# The ring: a diamond outline opening out
	var ease_out := 1.0 - pow(1.0 - k, 3.0)
	var r := 4.0 + SPARK_RING * ease_out
	var ring := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0), at + Vector2(0, -r)])
	canvas.draw_polyline(ring, _c(Colors.HUD_ZONE_BEST, fade * 0.9), 1.5)
	# The rays: small diamonds flying out, spinning as they go
	for i in SPARK_RAYS:
		var angle := TAU * i / SPARK_RAYS + PI / SPARK_RAYS
		var reach := SPARK_REACH * (1.0 if i % 2 == 0 else 0.65) * ease_out
		var p := at + Vector2.from_angle(angle) * (6.0 + reach)
		var size := (4.0 if i % 2 == 0 else 2.5) * (1.0 - k * 0.6)
		var spin := Vector2.from_angle(k * PI)
		var bit := PackedVector2Array([p + spin * size, p + spin.orthogonal() * size, p - spin * size, p - spin.orthogonal() * size])
		canvas.draw_colored_polygon(bit, _c(Colors.HUD_TEXT if i % 2 == 0 else Colors.HUD_ZONE_BEST, fade))

## A four-point star round `at`: arms `arm` long, `waist` wide at the middle, turned by `turn`.
static func _star(at: Vector2, arm: float, waist: float, turn: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 4:
		var angle := turn + TAU * i / 4.0
		pts.append(at + Vector2.from_angle(angle) * arm)
		pts.append(at + Vector2.from_angle(angle + PI / 4.0) * waist)
	return pts

static func _c(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * clampf(a, 0.0, 1.0))
