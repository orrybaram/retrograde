extends Control
class_name HarvestMeter

const BAR_SIZE := Vector2(180, 6)
const OFFSET_Y := 62.0
const FONT_SIZE := TerminalScreen.SMALL
const TEXT_RISE := Vector2(0, -8)
const OUTLINE := 4
const LABEL := &"HUD_HARVEST"
const CELLS := 30
const CELL_GAP := 2.0
const HEAD_RISE := 6.0
const FLASH_TIME := 0.7
const SPARK_TIME := 0.45
const SPARK_BITS := 8
const SPARK_REACH := 44.0
const SPARK_RING := 36.0
const SPARK_SOLID := 13.0

var _source = null
var _ship: Node2D = null
var _alpha := 0.0
var _anchor := Vector2.ZERO
var _flash_grade := HarvestTiming.Grade.NONE
var _flash_at := 0.0
var _flash_time := 0.0
var _bits: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	add_to_group("ship_meters")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.harvest_began.connect(_on_harvest_began)
	EventBus.harvest_hit.connect(_on_harvest_hit)

func _on_harvest_began(scrap: ScrapNode) -> void:
	_source = scrap

func _on_harvest_hit(node: Node, grade: HarvestTiming.Grade, _gem_ids: Array[String], final: bool) -> void:
	var timing: HarvestTiming = node.harvest_timing() if node and node.has_method("harvest_timing") else null
	_flash_at = timing.progress if timing else 0.0
	_flash_grade = grade
	_flash_time = FLASH_TIME
	if grade == HarvestTiming.Grade.PERFECT:
		_bits = throw_bits(_rng)
	if final:
		_source = null

func is_showing() -> bool:
	return _alpha > 0.0

func _find_source() -> void:
	if _source != null and is_instance_valid(_source):
		return
	for node in get_tree().get_nodes_in_group("ore_deposits"):
		var seam := node as OreDeposit
		if seam and seam.is_harvesting():
			_source = seam
			return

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
	draw_words(self, get_theme_default_font(), _anchor, Loc.t(LABEL), _c(Colors.HUD_LABEL, a))
	var timing: HarvestTiming = _source.harvest_timing() if _active() else null
	draw_cells(self, rect, timing, a, _flash_grade, _flash_time / FLASH_TIME)
	var age := FLASH_TIME - _flash_time
	if _flash_grade == HarvestTiming.Grade.PERFECT and age < SPARK_TIME:
		var at := Vector2(rect.position.x + rect.size.x * _flash_at, rect.get_center().y)
		draw_sparkle(self, at, age / SPARK_TIME, _bits)

static func draw_words(canvas: CanvasItem, font: Font, at: Vector2, text: String, color: Color) -> void:
	canvas.draw_string_outline(font, at + TEXT_RISE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE, _c(Colors.HUD_RIM, color.a))
	canvas.draw_string(font, at + TEXT_RISE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)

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

static func throw_bits(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in SPARK_BITS:
		var angle := TAU * (i + 0.5) / SPARK_BITS + rng.randf_range(-0.375, 0.375)
		out.append({way = Vector2.from_angle(angle), reach = SPARK_REACH * rng.randf_range(0.45, 1.3),
			size = rng.randf_range(1.8, 4.4)})
	return out

static func draw_sparkle(canvas: CanvasItem, at: Vector2, k: float, bits: Array[Dictionary]) -> void:
	var fade := 1.0 - k
	var ease_out := 1.0 - pow(1.0 - k, 3.0)
	var tone := Colors.CREAM.lerp(Colors.HUD_ZONE_BEST, smoothstep(0.09, 0.45, k))
	var outer := maxf(4.0 + SPARK_RING * ease_out, SPARK_SOLID)
	var hole := minf(outer * smoothstep(0.05, 0.5, k), outer - 1.5)
	var color := _c(tone, fade * 1.25)
	if hole < 0.5:
		canvas.draw_colored_polygon(_square(at, outer), color)
	else:
		var rim := _square(at, outer)
		var lip := _square(at, hole)
		for i in 4:
			var n := (i + 1) % 4
			canvas.draw_colored_polygon(PackedVector2Array([rim[i], rim[n], lip[n], lip[i]]), color)
	for bit in bits:
		var p: Vector2 = at + bit.way * (3.0 + bit.reach * ease_out)
		canvas.draw_colored_polygon(_square(p, bit.size * (1.0 - k * 0.6), k * PI), _c(tone, fade))

static func _square(at: Vector2, reach: float, turn := 0.0) -> PackedVector2Array:
	var arm := Vector2.from_angle(turn) * reach
	return PackedVector2Array([at + arm, at + arm.orthogonal(), at - arm, at - arm.orthogonal()])

static func _c(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * clampf(a, 0.0, 1.0))
