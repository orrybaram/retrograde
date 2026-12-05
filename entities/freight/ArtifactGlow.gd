extends Node2D
class_name ArtifactGlow

## The light leaking out of the artifact can aboard (HoldCrate ARTIFACT), drawn over the dark at
## full strength: a slit of `color` at each of its seams down both long sides (the rib joints
## and the ends), each spilling a short fan of light onto the deck, breathing slowly. The can's
## pool on the floor is the interior's lamp (HoldCrate.glow_light, light_factor()).
##
## A ring reaching it sets off burst(): for BURST seconds the dark round it breaks up into
## static, torn scanlines and snow, screen-level like the radio's, and the seams stutter. It
## draws off its own generator (never RNG.rng).

## How long a ping's static lasts (s), and how often it rerolls.
const BURST := 1.3
const REROLL := 0.05
## How far the light spills off a side (px).
const SPILL := 28.0

## The can's size (px), long side along local x.
var size := Vector2(86, 41)
## How many rib panels it has along its length (ScrapArt.draw_can).
var ribs := 4
var color := Colors.PURPLE

var _t := 0.0
## Seconds left of the static, 0 when quiet.
var _burst := 0.0
var _since_roll := 0.0
var _flick := 1.0
var _rng := RandomNumberGenerator.new()
var _tears: Array[Rect2] = []
var _snow: PackedVector2Array = PackedVector2Array()

func _ready() -> void:
	z_index = 2
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	_rng.seed = 7041

func _process(delta: float) -> void:
	_t += delta
	if _burst > 0.0:
		_burst = maxf(0.0, _burst - delta)
		_since_roll += delta
		if _since_roll >= REROLL:
			_since_roll = 0.0
			_roll()
	queue_redraw()

## A ring reached it: static for BURST seconds.
func burst() -> void:
	_burst = BURST
	_since_roll = REROLL

## Whether the static is running.
func is_bursting() -> bool:
	return _burst > 0.0

## How strong the static is now, 1 at the ping down to 0.
func burst_amount() -> float:
	return pow(_burst / BURST, 2.0)

## The slow breath, times the stutter while the static runs: what its seams and its pool
## on the floor are lit at.
func light_factor() -> float:
	var breath := 0.82 + 0.18 * sin(_t * 1.7)
	return breath * (lerpf(1.0, _flick, burst_amount()) if is_bursting() else 1.0)

func _roll() -> void:
	var k := burst_amount()
	_flick = 1.7 if _rng.randf() < 0.45 else 0.15
	_tears.clear()
	var reach := size.length() * 0.5 + 30.0
	for i in _rng.randi_range(2, 3 + int(5 * k)):
		var w := _rng.randf_range(20.0, 110.0)
		var at := Vector2(_rng.randf_range(-reach, reach - w), _rng.randf_range(-reach * 0.6, reach * 0.6))
		_tears.append(Rect2(at, Vector2(w, 1.0 if _rng.randf() < 0.6 else 2.0)))
	# Now and then a band rolls through it, as a picture loses hold
	if _rng.randf() < 0.35 * k + 0.1:
		_tears.append(Rect2(Vector2(-reach, _rng.randf_range(-reach * 0.5, reach * 0.5)), Vector2(reach * 2.0, 5.0)))
	_snow.resize(0)
	for i in int(140 * k) + 10:
		# Thickest at the can, thinning out
		var r := reach * sqrt(_rng.randf()) * 0.9
		var a := _rng.randf() * TAU
		_snow.append(Vector2(cos(a) * r, sin(a) * r * 0.75))

func _draw() -> void:
	var f := light_factor()
	var h := size * 0.5
	var seams: Array[float] = [-h.x + 3.0, h.x - 3.0]
	for k in range(1, ribs):
		seams.append(-h.x + size.x * k / ribs)
	for side: float in [-1.0, 1.0]:
		# A faint line where the walls meet the frame
		draw_line(Vector2(-h.x + 4, side * (h.y - 4)), Vector2(h.x - 4, side * (h.y - 4)), Color(color, 0.18 * f), 1.0)
		for x in seams:
			var edge := side * h.y
			# The joint itself, lit along the face, brightest where it meets the side
			draw_line(Vector2(x, edge - side * (h.y - 4.0)), Vector2(x, edge), Color(color, 0.16 * f), 1.0)
			draw_line(Vector2(x, edge - side * 5.0), Vector2(x, edge), Color(color, minf(1.0, 0.8 * f)), 1.5)
			# What leaks out onto the deck: a soft fan, layered so it has no hard edge
			for layer in 3:
				var spread := 4.0 + layer * 5.0
				var reach := SPILL * (1.0 - layer * 0.22)
				var fan := PackedVector2Array([Vector2(x - 1.5, edge), Vector2(x + 1.5, edge),
					Vector2(x + spread, edge + side * reach), Vector2(x - spread, edge + side * reach)])
				var lit := Color(color, (0.16 - layer * 0.035) * f)
				var gone := Color(color, 0.0)
				draw_polygon(fan, PackedColorArray([lit, lit, gone, gone]))
	if not is_bursting():
		return
	# The static: level with the screen, whichever way the can lies
	var k := burst_amount()
	draw_set_transform(Vector2.ZERO, -global_rotation)
	for i in _tears.size():
		var c := Colors.CREAM if i % 2 == 0 else color
		var band := _tears[i].size.y > 3.0
		draw_rect(_tears[i], Color(color if band else c, (0.22 if band else 0.9) * k))
	for i in _snow.size():
		var c := Colors.CREAM_SOFT if i % 3 else color
		draw_rect(Rect2(_snow[i].floor(), Vector2(2.0 if i % 4 == 0 else 1.0, 1.0 if i % 5 else 2.0)), Color(c, minf(1.0, 1.1 * k)))
	draw_set_transform(Vector2.ZERO)
