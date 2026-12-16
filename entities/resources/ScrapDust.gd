extends Node2D
class_name ScrapDust

## The loose bits thrown off scrap as it is cut up and stacked (ScrapCutFx): chips, a perfect
## cut's gold, and the torch with its sparks. While the piece is being cut they keep pace with
## it. let_go() leaves them in the world, drifting as the piece was: nothing here is ever part
## of the block, which is towed off and leaves them behind. Its own generator, never RNG.rng.

## How long gold waits for a block that never comes for it, once loose (s).
const GOLD_LIFE := 5.0

var torch := CutTorch.new()

var _rng := RandomNumberGenerator.new()
## {p, v, r, spin, size, color, t, life}, in this node's space. Gold has no end to its life.
var _chips: Array[Dictionary] = []
var _loose := false
var _drift := Vector2.ZERO

func _init() -> void:
	add_child(torch)

## Throw `count` chips from `at` (this node's space) along `way`.
func chip(at: Vector2, way: Vector2, count: int, speed := 46.0) -> void:
	var tones := [Colors.CREAM_SOFT, Colors.HULL_LIGHT, Colors.HULL_MID]
	for i in count:
		_chips.append({p = at, v = way.rotated(_rng.randf_range(-1.1, 1.1)) * speed * _rng.randf_range(0.35, 1.0),
			r = _rng.randf() * TAU, spin = _rng.randf_range(-7.0, 7.0), size = _rng.randf_range(1.2, 2.8),
			color = tones[i % tones.size()], t = 0.0, life = _rng.randf_range(1.4, 3.0)})

## A perfect cut's gold, `count` of it: it hangs about until draw_in() and spend_gold().
func gold(at: Vector2, count: int) -> void:
	for i in count:
		_chips.append({p = at, v = Vector2.from_angle(_rng.randf() * TAU) * 26.0, r = 0.0, spin = 0.0,
			size = 2.4, color = Colors.PRIMARY, t = 0.0, life = INF})

## Throw `count` sparks from `at` (global) along `way`.
func spark(at: Vector2, way: Vector2, count: int, speed: float) -> void:
	torch.aim_at_rest(at)
	torch.spray(Vector2.ZERO, way, count, speed)

## The piece is a block now: stay in `world`, drifting at `velocity`, until the last bit fades.
func let_go(world: Node, velocity: Vector2) -> void:
	reparent(world)
	z_index = 2  # over the block (Freight's 1), as it was over the piece
	_drift = velocity
	for c in _chips:
		if c.life == INF:
			c.t = 0.0
	_loose = true

## The gold flies to `to` (global), `k` (0..1) of the way there from where it hung.
func draw_in(to: Vector2, k: float) -> void:
	for c in _chips:
		if c.life != INF:
			continue
		if not c.has("from"):
			c.from = c.p
			c.v = Vector2.ZERO
		c.p = c.from.lerp(to_local(to), k)

func spend_gold() -> void:
	_chips = _chips.filter(func(c: Dictionary) -> bool: return c.life != INF)

func _process(delta: float) -> void:
	position += _drift * delta
	for c in _chips:
		c.t += delta
		c.p += c.v * delta
		c.r += c.spin * delta
		c.v *= exp(-1.9 * delta)
		# The block was lost before its gold got there
		if _loose and c.life == INF and c.t > GOLD_LIFE:
			c.life = c.t
	_chips = _chips.filter(func(c: Dictionary) -> bool: return c.t < c.life)
	if _loose and _chips.is_empty() and torch.is_out():
		queue_free()
	queue_redraw()

func _draw() -> void:
	for c in _chips:
		var s: float = c.size
		if c.life == INF:
			draw_colored_polygon(PackedVector2Array([c.p + Vector2(0, -s), c.p + Vector2(s, 0), c.p + Vector2(0, s), c.p + Vector2(-s, 0)]), c.color)
			continue
		var fade := clampf((c.life - c.t) / (c.life * 0.4), 0.0, 1.0)
		draw_colored_polygon(Transform2D(c.r, c.p) * PackedVector2Array([Vector2(0, -s), Vector2(s, s * 0.6), Vector2(-s * 0.8, s * 0.7)]), Color(c.color, fade))
