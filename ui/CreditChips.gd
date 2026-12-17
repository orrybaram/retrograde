class_name CreditChips
extends Control

const MIN_CHIPS := 3
const MAX_CHIPS := 14
const CHIPS_PER_ROOT := 0.9
const STAGGER := 0.045
const FLIGHT_TIME := 0.45
const FLIGHT_PER_PX := 1.0 / 1600.0
const FLIGHT_SPREAD := 0.18
const BURST_MIN := 30.0
const BURST_MAX := 70.0
const BURST_LEAN := 0.12
const LAND_JITTER := 10.0
const CHIP_SIZE := 6.0
const LAND_PUNCH := 1.07
const DONE_PUNCH := 1.22
const FLARE_GAIN := 1.6
const FLARE_TIME := 0.45
const TAG_SIZE := TerminalScreen.SMALL
const TAG_GAP := 12.0
const TAG_FADE := 0.6
const TAG_DRIFT := 22.0

var label: Label = null

var _chips: Array[Dictionary] = []
var _batch := 0
var _landed := 0
var _landed_sum := 0
var _flare := 0.0
var _tag: Label = null
var _tag_fade := -1.0
var _punch: Tween = null
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "CreditChips"
	# Must run before the HUD, which counts what landed this frame.
	process_priority = -1
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	if label:
		_build_tag()

func _build_tag() -> void:
	_tag = Label.new()
	_tag.name = "CreditTag"
	_tag.mouse_filter = MOUSE_FILTER_IGNORE
	_tag.add_theme_font_size_override("font_size", TAG_SIZE)
	_tag.add_theme_color_override("font_color", Colors.HUD_CREDITS)
	_tag.add_theme_color_override("font_outline_color", Colors.HUD_RIM)
	_tag.add_theme_constant_override("outline_size", 4)
	_tag.visible = false
	label.add_child(_tag)

func unlanded() -> int:
	var sum := 0
	for c in _chips:
		sum += int(c.val)
	return sum

static func chip_count(amount: int) -> int:
	return mini(clampi(roundi(sqrt(float(amount)) * CHIPS_PER_ROOT), MIN_CHIPS, MAX_CHIPS), amount)

func launch(amount: int, screen_from: Vector2) -> void:
	if amount <= 0 or label == null or not label.is_visible_in_tree():
		return
	if _chips.is_empty():
		_batch = 0
		_landed = 0
		_landed_sum = 0
	var count := chip_count(amount)
	var from := _local(screen_from)
	var to := _readout()
	var lean := (to - from) * BURST_LEAN
	var left := amount
	for i in count:
		var val := left if i == count - 1 else floori(float(amount) / count)
		left -= val
		var ctrl := from + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(BURST_MIN, BURST_MAX) + lean
		_chips.append({
			val = val, t = -i * STAGGER, pos = from, from = from, ctrl = ctrl,
			dur = FLIGHT_TIME + from.distance_to(to) * FLIGHT_PER_PX + _rng.randf() * FLIGHT_SPREAD,
			jitter = Vector2(_rng.randf_range(-LAND_JITTER, LAND_JITTER), 0.0),
		})
	_batch += count
	Sfx.play(&"credit_burst")

func clear() -> void:
	_chips.clear()
	queue_redraw()

func _process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	var to := _readout()
	var still: Array[Dictionary] = []
	for c in _chips:
		c.t += dt
		if c.t < 0.0:
			still.append(c)
			continue
		var u := minf(1.0, c.t / c.dur)
		var e := u * u * (3.0 - 2.0 * u) * 0.4 + u * u * 0.6
		var end: Vector2 = to + c.jitter
		c.pos = (1.0 - e) * (1.0 - e) * c.from + 2.0 * (1.0 - e) * e * c.ctrl + e * e * end
		c.u = u
		if u >= 1.0:
			_land(c)
		else:
			still.append(c)
	_chips = still
	if _landed > 0 and _chips.is_empty() and _tag_fade < 0.0:
		_done()
	_cool(dt)
	queue_redraw()

func _land(c: Dictionary) -> void:
	_landed += 1
	_landed_sum += int(c.val)
	_bump(LAND_PUNCH)
	if _tag:
		_tag.text = "+%d" % _landed_sum
		_tag.visible = true
		_tag.modulate.a = 1.0
		_tag.position = _tag_home()
	_tag_fade = -1.0
	Sfx.play(&"credit_land", float(_landed) / maxf(_batch, 1))

func _done() -> void:
	_flare = 1.0
	_bump(DONE_PUNCH)
	Sfx.play(&"credit_done")
	_tag_fade = 0.0
	_landed = 0

func _cool(dt: float) -> void:
	_flare = maxf(0.0, _flare - dt / FLARE_TIME)
	if label:
		var g := lerpf(1.0, FLARE_GAIN, _flare)
		label.self_modulate = Color(g, g, g, 1.0)
	if _tag and _tag_fade >= 0.0:
		_tag_fade += dt
		_tag.modulate.a = maxf(0.0, 1.0 - _tag_fade / TAG_FADE)
		_tag.position = _tag_home() + Vector2(TAG_DRIFT * _tag_fade, 0.0)
		if _tag_fade >= TAG_FADE:
			_tag.visible = false

func _tag_home() -> Vector2:
	return Vector2(label.size.x + TAG_GAP, 0.0)

func _bump(peak: float) -> void:
	if label == null or not label.is_inside_tree():
		return
	if _punch:
		_punch.kill()
	label.pivot_offset = label.size / 2.0
	_punch = label.create_tween()
	_punch.tween_property(label, "scale", Vector2.ONE * peak, 0.05)
	_punch.tween_property(label, "scale", Vector2.ONE, 0.12)

func _draw() -> void:
	for c in _chips:
		if c.t < 0.0:
			continue
		var u: float = c.get("u", 0.0)
		var s := roundf(CHIP_SIZE * (1.4 - 0.6 * u))
		draw_rect(Rect2(c.pos - Vector2.ONE * (s * 0.5 + 1.0), Vector2.ONE * (s + 2.0)), Colors.SPACE_BG)
		draw_rect(Rect2(c.pos - Vector2.ONE * s * 0.5, Vector2.ONE * s), Colors.HUD_CREDITS)
		draw_rect(Rect2(c.pos - Vector2.ONE * s * 0.25, Vector2.ONE * s * 0.5), Colors.HUD_TEXT)

func _local(canvas_point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * canvas_point

func _readout() -> Vector2:
	if label == null or not label.is_inside_tree():
		return Vector2.ZERO
	var numeral := label.size * Vector2(0.35, 0.5)
	return _local(label.get_global_transform_with_canvas() * numeral)
