extends Node2D
class_name CutTorch

## The cutting torch: a thin flame from a ship's hull to the point it is cutting, and the
## sparks it throws back. Whoever is cutting calls aim() every frame it burns; it goes out on
## its own when the calls stop, and its sparks finish where they are. The pilot's cuts and a
## crew ship's both use it. Its own generator: nothing here comes off RNG.rng.

## The hull's half-length and half-width, where the flame leaves it (the nose is Ship.NOSE).
const HULL := Vector2(10, 7)
const WIDTH := 1.3
const SPARKS_PER_SEC := 34.0

var _rng := RandomNumberGenerator.new()
var _from := Vector2.ZERO
var _tip := Vector2.ZERO
var _over := false
var _aimed_at := -10  # the process frame it was last aimed on
var _due := 0.0
var _clock := 0.0
## Sparks, in this node's space: {p, v, t, life, color}
var _sparks: Array[Dictionary] = []

func _init() -> void:
	top_level = true
	z_index = 1

## Burn from `ship` to `tip` this frame. `anchor` is the piece being cut: the sparks keep
## pace with it. `over` is a cut held too long: the flame runs red.
func aim(ship: Node2D, anchor: Vector2, tip: Vector2, over := false) -> void:
	global_transform = Transform2D(0.0, anchor)
	var to := (tip - ship.global_position).rotated(-ship.global_rotation).normalized()
	_from = ship.to_global(to * HULL) - anchor
	_tip = tip - anchor
	_over = over
	_aimed_at = Engine.get_process_frames()

## Put the sparks' space at `anchor` without burning, for a spray of their own. Sparks already
## flying stay where they are.
func aim_at_rest(anchor: Vector2) -> void:
	var moved := global_position - anchor
	for s in _sparks:
		s.p += moved
	global_transform = Transform2D(0.0, anchor)

## No flame, and no spark left.
func is_out() -> bool:
	return not is_lit() and _sparks.is_empty()

## Out at once, not a frame later.
func douse() -> void:
	_aimed_at = -10

func is_lit() -> bool:
	return Engine.get_process_frames() - _aimed_at <= 1

## Throw `count` sparks from `at` (this node's space) along `way`.
func spray(at: Vector2, way: Vector2, count: int, speed: float, spread := 0.9) -> void:
	for i in count:
		_sparks.append({
			p = at, v = way.normalized().rotated(_rng.randf_range(-spread, spread)) * speed * _rng.randf_range(0.3, 1.0),
			t = 0.0, life = _rng.randf_range(0.15, 0.45),
			color = Colors.YELLOW if _rng.randf() < 0.5 else Colors.ORANGE})

func _process(delta: float) -> void:
	_clock += delta
	if is_lit():
		_due += delta * SPARKS_PER_SEC
		while _due >= 1.0:
			_due -= 1.0
			spray(_tip, _from - _tip, 1, 90.0, 1.1)
	elif _sparks.is_empty():
		if visible:
			visible = false
		return
	visible = true
	for s in _sparks:
		s.t += delta
		s.p += s.v * delta
		s.v *= exp(-3.0 * delta)
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s.t < s.life)
	queue_redraw()

func _draw() -> void:
	if is_lit():
		var flame := Colors.RUST_RED if _over else Colors.ORANGE
		draw_line(_from, _tip, Color(flame, _rng.randf_range(0.5, 0.8)), WIDTH)
		for i in 4:
			_dot(_from.lerp(_tip, fposmod(i / 4.0 + _clock * 2.2, 1.0)), 1.4, Colors.YELLOW)
		_dot(_tip, 3.6, Color(Colors.YELLOW, _rng.randf_range(0.7, 1.0)))
		_dot(_tip, 1.8, Colors.CREAM)
	for s in _sparks:
		_dot(s.p, 1.4, s.color)

func _dot(at: Vector2, size: float, color: Color) -> void:
	draw_rect(Rect2(at - Vector2.ONE * size * 0.5, Vector2.ONE * size), color)
