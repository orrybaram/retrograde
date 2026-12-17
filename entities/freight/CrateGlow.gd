extends Node2D
class_name CrateGlow

const RISE := 0.45
const FADE := 4.0
const PUT_OUT := 0.45
const BREATH := 2.6
const BREATH_DIP := 0.25
const FILL_ALPHA := 0.16
const RIM_ALPHA := 0.55
const HALO_ALPHA := 0.32
const HALO_RINGS := 6
const HALO_STEP := 1.5
const COLOUR := Colors.MUSTARD

var size := Vector2(41, 41)
var _rising := false
var _fall := FADE
var _amount := 0.0
var _t := 0.0

func _ready() -> void:
	set_process(false)

func flash() -> void:
	_rising = true
	_fall = FADE
	set_process(true)

func put_out() -> void:
	_rising = false
	_fall = PUT_OUT
	set_process(_amount > 0.0)

func is_lit() -> bool:
	return _rising or _amount > 0.0

func amount() -> float:
	return _amount

func _process(delta: float) -> void:
	_t += delta
	if _rising:
		_amount = move_toward(_amount, 1.0, delta / RISE)
		_rising = _amount < 1.0
	else:
		_amount = move_toward(_amount, 0.0, delta / _fall)
		if _amount <= 0.0:
			set_process(false)
	queue_redraw()

func _draw() -> void:
	if _amount <= 0.0:
		return
	var breath := 1.0 - BREATH_DIP * (0.5 - 0.5 * cos(TAU * _t / BREATH))
	var k := _amount * _amount * (3.0 - 2.0 * _amount) * breath
	var h := size * 0.5
	draw_rect(Rect2(-h, size), Color(COLOUR, FILL_ALPHA * k))
	draw_rect(Rect2(-h, size), Color(COLOUR, RIM_ALPHA * k), false, 1.0)
	for i in HALO_RINGS:
		var out := HALO_STEP * (i + 1)
		var fall := 1.0 - float(i) / HALO_RINGS
		draw_rect(Rect2(-h - Vector2.ONE * out, size + Vector2.ONE * out * 2.0),
				Color(COLOUR, HALO_ALPHA * k * fall * fall), false, HALO_STEP)
