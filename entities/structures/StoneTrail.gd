extends Node2D
class_name StoneTrail

## The grit stone 2 (GateChunks.STONE_2) shed as it flew from its hole in the Veld Gate out to
## the boulder it is buried in (GateRock): a thin haze, thickest by the ring and thinning and
## widening as it goes. Faint on purpose (the "Dust" of the user's lab): a pilot looking at the
## hole can notice it, and follow it. Nobody speaks of it.
##
## A child of the Gate, along +X from its centre (lay_toward turns it), so it rides the orbit.
## Only for show: nothing to hit, cut, clamp or see on the scope. There from day 1 in every save,
## and it stays once the stone is fitted.
##
## The layout is fixed by SEED on its own RNG (a visual roll never touches RNG.rng), and drawn
## once: the engine keeps the drawing, and skips it whole while it is off the screen.

const SEED := 943
## Grains tried; the thinning leaves about seven in ten.
const TRIED := 520
## Where it starts (px from the Gate's centre): just past the ring's outer edge.
const FROM := 270.0
## How far either side of the line the grit drifts (px) at the ring, doubling by the boulder.
const SPREAD := 62.0
## The share of grains gone by the far end.
const THINNING := 0.6
## Half a grain's side (px), smallest and largest.
const GRAIN := Vector2(0.8, 1.9)
## The share of grains that catch the light.
const PALE_SHARE := 0.3

## Each grain: where it lies (this node's frame).
var grains := PackedVector2Array()
var _sizes := PackedFloat32Array()
var _pale: Array[bool] = []


func _init() -> void:
	# Under the ring, the boulder and anything flying through it
	z_index = -1


## Lay it from the ring to `spot` (the Gate's frame), stopping `short` px of its middle.
func lay_toward(spot: Vector2, short: float) -> void:
	rotation = spot.angle()
	var distance := spot.length()
	var end := distance - short
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	grains.clear()
	_sizes.clear()
	_pale.clear()
	for i in TRIED:
		var out := rng.randf_range(FROM, end)
		if rng.randf() > 1.0 - THINNING * out / distance:
			continue
		# Three rolls summed: most of it near the line, a little well off it
		var off := rng.randf() + rng.randf() + rng.randf() - 1.5
		grains.append(Vector2(out, off * SPREAD * (1.0 + out / distance)))
		_sizes.append(lerpf(GRAIN.x, GRAIN.y, rng.randf() * rng.randf()))
		_pale.append(rng.randf() < PALE_SHARE)
	queue_redraw()


func _draw() -> void:
	var dull := Colors.HULL_MID.lerp(Colors.HULL_LIGHT, 0.33)
	var pale := Colors.HULL_MID.lerp(Colors.HULL_LIGHT, 0.86)
	for i in grains.size():
		var half := Vector2.ONE * _sizes[i]
		draw_rect(Rect2(grains[i] - half, half * 2.0), pale if _pale[i] else dull)
