extends Node2D
class_name SeedSpecks

## A puff of green specks off the CALLOW's seed drawer as it rattles (ScrapBlock.knocked):
## chaff out of the seams, no seed lost. Left in the world where it happened, drifting on with
## the ship as it was, and gone in LIFETIME. Rolled on its own generator, never RNG.rng.

const COUNT := 16
const LIFETIME := 1.1
## How fast a speck flies off the drawer (px/s), and how quickly it slows (per second).
const SPEED := Vector2(45.0, 130.0)
const DRAG := 2.0
const COLORS := [Colors.SAGE, Colors.SIGNAL_GREEN, Colors.SAGE, Colors.SIGNAL_GREEN, Colors.CREAM]

var _drift := Vector2.ZERO
var _age := 0.0
## Each speck: {at, v, size, color}, in this node's space.
var _specks: Array[Dictionary] = []


## A puff off a drawer `size` px long and high, lying as `pose` (global) does, into `world`,
## drifting at `velocity`.
static func puff(world: Node, pose: Transform2D, size: Vector2, velocity := Vector2.ZERO) -> SeedSpecks:
	var fx := SeedSpecks.new()
	fx.add_to_group("seed_specks")
	fx.z_index = 3
	fx._drift = velocity
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in COUNT:
		# Out of its long seams, top and bottom by turns
		var side := -1.0 if i % 2 == 0 else 1.0
		var from := Vector2(rng.randf_range(-0.5, 0.5) * size.x, side * size.y * 0.5)
		var out := Vector2(rng.randf_range(-0.8, 0.8), side).normalized()
		fx._specks.append({
			"at": pose.basis_xform(from), "v": pose.basis_xform(out) * rng.randf_range(SPEED.x, SPEED.y),
			"size": 3.0 if rng.randf() < 0.5 else 4.0, "color": COLORS[i % COLORS.size()],
		})
	world.add_child(fx)
	fx.global_position = pose.origin
	return fx


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	global_position += _drift * delta
	var slow := exp(-DRAG * delta)
	for speck in _specks:
		speck.at += speck.v * delta
		speck.v *= slow
	queue_redraw()


func _draw() -> void:
	var alpha := minf(1.0, 2.0 * (1.0 - _age / LIFETIME))
	for speck in _specks:
		var size: float = speck.size
		draw_rect(Rect2(speck.at - Vector2.ONE * size * 0.5, Vector2.ONE * size), Color(speck.color, alpha))
