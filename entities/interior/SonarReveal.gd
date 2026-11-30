extends RefCounted
class_name SonarReveal

## What a derelict's dark (Interior) shows of the Sweep: a coarse grid over the interior, one
## cell every CELL px, holding the moment the ring's front last passed through each cell while
## still carrying at least MIN_AMP. The lamp shader (InteriorLamp.gdshader) reads it as a
## texture (`texture()`), lit full at that moment and fading out over the shader's
## `reveal_fade`, so the ring lights the deck it sweeps and the dark closes in behind it (the
## walls are drawn without it, and stay dark). A ring is stamped MARGIN px past where it dies
## into a wall, so the wall's face is seen (`seen`) for the chart; what lies in a wall's shadow
## stays unseen unless the ring bends round to it.
##
## Each ring is stamped only from where its front was last time to where it is now
## (stamp), so a cell is lit when the front passes, not for the whole life of the ring.
##
## It also remembers every cell a ring has ever lit (`seen`), the map of what the Sweep has
## found: the interior's minimap chart is drawn from it. Cells seen for the first time since
## the last take_fresh() are queued there, so the chart only redraws what is new.
##
## Everything is in the interior's space, which is the global space shifted (an Interior is
## never rotated or scaled).

const CELL := 8.0
## The least amplitude a ring has to carry to light a cell.
const MIN_AMP := 0.15
## How far into a wall (px) a ring is stamped past where it died, so its face is seen.
const MARGIN := 16.0
## Never lit: further back than any fade.
const NEVER := -1000.0

var size := Vector2i.ZERO
## Seconds (the caller's clock) each cell was last lit, row by row.
var lit_at := PackedFloat32Array()
## 1 for every cell ever lit, row by row.
var seen := PackedByteArray()
## Cell indices first seen since the last take_fresh().
var _fresh := PackedInt32Array()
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
	seen.resize(size.x * size.y)
	seen.fill(0)

## Take on `earlier` (a `seen` from an earlier visit, the same size), queueing all of it.
func remember(earlier: PackedByteArray) -> void:
	if earlier.size() != seen.size():
		return
	seen = earlier.duplicate()
	for k in seen.size():
		if seen[k] == 1:
			_fresh.append(k)

## Whether the cell at `local` has ever been lit.
func is_seen(local: Vector2) -> bool:
	var c := cell_of(local)
	return c.x >= 0 and seen[c.y * size.x + c.x] == 1

## The cells first seen since the last call (indices, row by row), and forget them.
func take_fresh() -> PackedInt32Array:
	var out := _fresh
	_fresh = PackedInt32Array()
	return out

## The centre (interior space) of cell index `k`.
func cell_center(k: int) -> Vector2:
	return (Vector2(k % size.x, k / size.x) + Vector2(0.5, 0.5)) * CELL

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
			var k := c.y * size.x + c.x
			lit_at[k] = now
			if seen[k] == 0:
				seen[k] = 1
				_fresh.append(k)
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
