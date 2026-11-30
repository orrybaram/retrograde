extends RefCounted
class_name SonarReveal

## What a derelict's dark (Interior) shows of the Sweep: a coarse grid over the interior, one
## cell every CELL px, holding the moment the ring's front last passed through each cell while
## still carrying at least MIN_AMP. The lamp shader (InteriorLamp.gdshader) reads it as a
## texture (`texture()`), lit full at that moment and fading out over the shader's
## `reveal_fade`, so the ring lights what it sweeps and the dark closes in behind it. A ring
## stops lighting where it dies into a wall, MARGIN px in, so the wall's face shows; what lies
## in a wall's shadow stays dark unless the ring bends round to it.
##
## Each ring is stamped only from where its front was last time to where it is now
## (stamp), so a cell is lit when the front passes, not for the whole life of the ring.
##
## Everything is in the interior's space, which is the global space shifted (an Interior is
## never rotated or scaled).

const CELL := 8.0
## The least amplitude a ring has to carry to light a cell.
const MIN_AMP := 0.15
## How far into a wall (px) the light reaches past where the ring died, so its face shows.
const MARGIN := 10.0
## Never lit: further back than any fade.
const NEVER := -1000.0

var size := Vector2i.ZERO
## Seconds (the caller's clock) each cell was last lit, row by row.
var lit_at := PackedFloat32Array()
## Ring instance id -> how far (px) each of its rays has been stamped.
var _stamped := {}
var _dirty := true
var _image: Image = null
var _texture: ImageTexture = null

## A grid covering `area` px (from the interior's origin), every cell dark.
func _init(area: Vector2) -> void:
	size = Vector2i(maxi(1, ceili(area.x / CELL)), maxi(1, ceili(area.y / CELL)))
	lit_at.resize(size.x * size.y)
	lit_at.fill(NEVER)

## The cell holding `local`, or (-1, -1) off the grid.
func cell_of(local: Vector2) -> Vector2i:
	var c := Vector2i(floori(local.x / CELL), floori(local.y / CELL))
	if c.x < 0 or c.y < 0 or c.x >= size.x or c.y >= size.y:
		return Vector2i(-1, -1)
	return c

## When the cell at `local` was last lit (NEVER if it hasn't been, or off the grid).
func lit_time(local: Vector2) -> float:
	var c := cell_of(local)
	return NEVER if c.x < 0 else lit_at[c.y * size.x + c.x]

## Light what `rings` have swept since the last stamp, at time `now`. `offset` turns a
## ring's global origin into the interior's space (minus the interior's global position).
## Rings no longer in the list are forgotten.
func stamp(rings: Array, now: float, offset := Vector2.ZERO) -> void:
	var seen := {}
	for r in rings:
		var ring := r as SonarRing
		if ring == null:
			continue
		var id := ring.get_instance_id()
		seen[id] = true
		var done: PackedFloat32Array = _stamped.get(id, PackedFloat32Array())
		if done.is_empty():
			done.resize(SonarRing.RAYS)
			done.fill(0.0)
		var from := ring.origin - offset
		for i in SonarRing.RAYS:
			var to := minf(ring.front_dist(i), ring.lit_reach(i, MIN_AMP) + MARGIN)
			if to <= done[i]:
				continue
			_light_ray(from, SonarRing.ray_dir(i), done[i], to, now)
			done[i] = to
		_stamped[id] = done
	for id in _stamped.keys():
		if not seen.has(id):
			_stamped.erase(id)

func _light_ray(from: Vector2, dir: Vector2, d0: float, d1: float, now: float) -> void:
	var step := CELL * 0.5
	var d := d0
	while d <= d1:
		var c := cell_of(from + dir * d)
		if c.x >= 0:
			lit_at[c.y * size.x + c.x] = now
			_dirty = true
		d += step

## The grid as a one-channel float texture (seconds lit), brought up to date.
func texture() -> ImageTexture:
	if _dirty or _texture == null:
		_dirty = false
		_image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, lit_at.to_byte_array())
		if _texture == null or _texture.get_size() != Vector2(size):
			_texture = ImageTexture.create_from_image(_image)
		else:
			_texture.update(_image)
	return _texture
