extends StationGoodLook
class_name StringLights

## The string lights (StationGoods.LIGHTS): a wire strung along the top of SRV-7's three crew
## modules, sagging between hooks under the edge, hung with little bulbs in mixed colours. It
## runs between the crew pads' pedestals and never over a pad or a berth. The bulbs twinkle,
## slowly: now and then one dims for a beat.
##
## Drawn in the station's frame (SpaceStation), over the crew modules' hulls.

## The hooks the wire hangs from, along the modules' top edge (the station's frame): from the
## bunks' aft corner to the med bay's fore corner, either side of each pad's pedestal.
const HOOKS: Array[Vector2] = [
	Vector2(93, -72), Vector2(125, -72), Vector2(155, -72), Vector2(235, -72),
	Vector2(265, -72), Vector2(345, -72), Vector2(375, -72), Vector2(407, -72)]
## Which runs between hooks carry wire: each pair (HOOKS[i], HOOKS[i + 1]) for i in RUNS. The
## runs left out are the pedestals.
const RUNS: Array[int] = [0, 2, 4, 6]
## How far a run sags at its middle, per px of its length.
const SAG := 0.1
## A bulb every so many px along a run.
const BULB_EVERY := 7.0
## The wire's and the bulbs' colours: bulbs take turns through the mix.
const WIRE := Colors.MUSTARD_DARK
const BULBS: Array[Color] = [Colors.YELLOW, Colors.ORANGE, Colors.SAGE, Colors.RUST_RED, Colors.BLUE]
## How bright a bulb's glow is round it, and a dimmed bulb (one twinkling).
const GLOW := 0.18
const DIM := 0.35
## How often the twinkle moves on (s): each time one bulb, picked at random, dims.
const TWINKLE_EVERY := 0.6
## The seed of the lights' own RandomNumberGenerator (never RNG.rng: the lights are only a look).
const TWINKLE_SEED := 3540

## Every bulb's place, worked out once.
var bulbs: Array[Vector2] = []
## The bulb dimmed now (-1: none).
var dimmed := -1
var _wire: Array[PackedVector2Array] = []
var _rng := RandomNumberGenerator.new()
var _since := 0.0


func _init() -> void:
	good = StationGoods.LIGHTS
	_rng.seed = TWINKLE_SEED
	for i in RUNS:
		var a := HOOKS[i]
		var b := HOOKS[i + 1]
		var sag := a.distance_to(b) * SAG
		var line := PackedVector2Array()
		var steps := int(a.distance_to(b))
		for s in steps + 1:
			var t := float(s) / steps
			line.append((a.lerp(b, t) + Vector2(0, sin(PI * t) * sag)).round())
		_wire.append(line)
		var n := int(a.distance_to(b) / BULB_EVERY)
		for k in range(1, n):
			bulbs.append(line[roundi(float(k) / n * steps)])


func _process(delta: float) -> void:
	if not visible:
		return
	_since += delta
	if _since < TWINKLE_EVERY:
		return
	_since = 0.0
	dimmed = _rng.randi_range(-1, bulbs.size() - 1)
	queue_redraw()


func _draw() -> void:
	for line in _wire:
		for p in line:
			draw_rect(Rect2(p, Vector2.ONE), WIRE)
	for i in bulbs.size():
		var color := BULBS[i % BULBS.size()]
		var at := bulbs[i] + Vector2(0, 1)
		var a := DIM if i == dimmed else 1.0
		draw_rect(Rect2(at - Vector2(1, 0), Vector2(4, 4)), Color(color, GLOW * a))
		draw_rect(Rect2(at, Vector2(2, 2)), Color(color, a))
