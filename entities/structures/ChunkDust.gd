extends Node2D
class_name ChunkDust

## Dust coming off a chunk of a broken Gate's ring (Gate.ensure_floater) while it hangs
## beside its hole: fine grit and pale motes shed from its broken faces, drifting slowly out
## and fading, so the rock reads as freshly broken and still settling.
##
## Parented to the Gate, so it rides the Gate's orbit; it reads the chunk's outline and pose
## each time it sheds, so the dust leaves the faces wherever the slow turn has put them. Once
## the chunk is no longer lodged (the magnet took it, or it was fitted) it sheds no more, lets
## what is out fade, and frees itself.
##
## Drawn, not particles, on its own randomness - never the shared RNG. Names no Gate or
## Freight class: it reads its chunk untyped.

## Motes shed a second, how long one lasts (s), and how fast it drifts off the face (px/s).
const RATE := 7.0
const LIFE := Vector2(2.6, 4.8)
const SPEED := Vector2(3.0, 11.0)
## A share of what is shed is a soft puff, not a grain.
const PUFF_SHARE := 0.3
## The chunk's rock (ScrapArt.CHUNK_STONE, copied: this names no art class).
const STONE := Color(0.314, 0.303, 0.271)

## Each: [pos (Gate frame), vel, life, age, size, puff]
var _motes: Array = []
var _rng := RandomNumberGenerator.new()
var _chunk: Node2D
var _owed := 0.0

## Dust round `chunk`, under `gate`. Returns the one already there if `gate` has one.
static func shed(gate: Node2D, chunk: Node2D) -> ChunkDust:
	for child in gate.get_children():
		if child is ChunkDust:
			(child as ChunkDust)._chunk = chunk
			return child
	var dust := ChunkDust.new()
	dust.name = "ChunkDust"
	dust.z_index = 2
	dust._chunk = chunk
	dust._rng.randomize()
	gate.add_child(dust)
	return dust

## Still shedding: the chunk is there and still hangs where it was lodged.
func is_shedding() -> bool:
	return is_instance_valid(_chunk) and not _chunk.is_queued_for_deletion() and bool(_chunk.get("lodged"))

func mote_count() -> int:
	return _motes.size()

func _process(delta: float) -> void:
	if is_shedding():
		_owed += RATE * delta
		while _owed >= 1.0:
			_owed -= 1.0
			_shed_one()
	elif _motes.is_empty():
		queue_free()
		return
	var i := _motes.size() - 1
	while i >= 0:
		var m: Array = _motes[i]
		m[3] += delta
		if m[3] >= m[2]:
			_motes.remove_at(i)
		else:
			m[0] += m[1] * delta
			m[1] *= 1.0 - 0.25 * delta  # dust hangs
		i -= 1
	queue_redraw()

## One mote off a random point of the chunk's outline, drifting out from its middle.
func _shed_one() -> void:
	var outline: PackedVector2Array = _chunk.get("outline")
	if outline.size() < 2:
		return
	var k := _rng.randi() % outline.size()
	var on_face := outline[k].lerp(outline[(k + 1) % outline.size()], _rng.randf())
	var at := to_local(_chunk.to_global(on_face))
	var centre := to_local(_chunk.global_position)
	var out := (at - centre).normalized().rotated(_rng.randf_range(-0.6, 0.6))
	var puff := _rng.randf() < PUFF_SHARE
	_motes.append([at, out * _rng.randf_range(SPEED.x, SPEED.y), _rng.randf_range(LIFE.x, LIFE.y), 0.0,
		_rng.randf_range(3.0, 6.0) if puff else _rng.randf_range(1.5, 2.5), puff])

func _draw() -> void:
	for m: Array in _motes:
		var t: float = m[3] / m[2]
		# In quickly, out slowly
		var a := minf(t / 0.15, 1.0) * (1.0 - t)
		if m[5]:
			draw_circle(m[0], m[4] * (1.0 + t * 1.5), Color(Colors.CREAM_SOFT, 0.10 * a))
		else:
			var c := Colors.CREAM_SOFT.lerp(STONE, 0.4)
			c.a = 0.75 * a
			var s: float = m[4]
			draw_rect(Rect2(m[0] - Vector2(s, s) * 0.5, Vector2(s, s)), c)
