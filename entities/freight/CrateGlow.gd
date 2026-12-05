extends Node2D
class_name CrateGlow

## A pinged credit crate's mark (HoldCrate): the whole crate washed a faint yellow with a soft
## halo round its edge, like a highlighted pickup in a focus view. It sits outside the
## crate's lit visual, so it shows through the hold's dark. It fades in when lit, breathes
## slowly while it stays lit, and fades out when put out (the crate opened).

## How long it takes to come up or go down (s).
const FADE := 0.45
## A slow breath: its period (s) and how far it dips (share of full).
const BREATH := 2.6
const BREATH_DIP := 0.25
## The wash over the crate's face, the rim on its edge, and the halo outside it at full.
const FILL_ALPHA := 0.16
const RIM_ALPHA := 0.55
const HALO_ALPHA := 0.32
## The halo: this many rings, this far apart (px).
const HALO_RINGS := 6
const HALO_STEP := 1.5
const COLOUR := Colors.MUSTARD

## The crate's size, px, centred on this node.
var size := Vector2(41, 41)
var _lit := false
var _amount := 0.0
var _t := 0.0

func _ready() -> void:
	set_process(false)

## Fade in (true) or out (false).
func set_lit(value: bool) -> void:
	if value == _lit:
		return
	_lit = value
	set_process(true)

func is_lit() -> bool:
	return _lit

## How strongly it shows now, 0 to 1 (before the breath).
func amount() -> float:
	return _amount

func _process(delta: float) -> void:
	_t += delta
	_amount = move_toward(_amount, 1.0 if _lit else 0.0, delta / FADE)
	if not _lit and _amount <= 0.0:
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
