extends Node2D
class_name ArtifactTear

## The artifact can answering a ping aboard (HoldCrate ARTIFACT): for TEAR seconds it tears
## like a bad signal (ArtifactTear.gdshader shoves thin bands of the screen under it
## sideways), a few nearly transparent specks and lines of static drift round it, and it gives
## off a soft purple glow (the interior's lamp: HoldCrate.glow_light, amount()). Quiet, it
## shows nothing. It rolls off its own generator (never RNG.rng).

## How long a ping's tear lasts (s), and how often it rerolls.
const TEAR := 1.3
const REROLL := 0.05
## The tear's strength (ArtifactTear.gdshader `reach`, screen px).
const REACH := 12.0
## The static: how see-through it is at its strongest, and how many specks.
const PARTICLE_ALPHA := 0.1
const PARTICLES := 60
## How far past the can the tear and the static reach (px).
const MARGIN := 10.0

## The can's size (px), long side along local x.
var size := Vector2(86, 41)

var _left := 0.0
var _since_roll := 0.0
var _rng := RandomNumberGenerator.new()
var _lines: Array[Rect2] = []
var _specks := PackedVector2Array()
var _tear: Node2D = null
var _mat: ShaderMaterial = null

func _ready() -> void:
	z_index = 2
	_rng.seed = 7041
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	# The tear reads the screen, so it is drawn after the can and the static
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://entities/freight/ArtifactTear.gdshader")
	_mat.set_shader_parameter("reach", REACH)
	_tear = Node2D.new()
	_tear.name = "Tear"
	_tear.material = _mat
	_tear.z_index = 1
	_tear.visible = false
	_tear.draw.connect(func() -> void: _tear.draw_rect(Rect2(-size * 0.5, size).grow(MARGIN), Color.WHITE))
	add_child(_tear)

func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(0.0, _left - delta)
	_since_roll += delta
	if _since_roll >= REROLL:
		_since_roll = 0.0
		_roll()
	_mat.set_shader_parameter("amount", amount())
	_tear.visible = _left > 0.0
	queue_redraw()

## A ring reached it.
func tear() -> void:
	_left = TEAR
	_since_roll = REROLL
	_tear.visible = true

## Whether it is tearing now.
func is_tearing() -> bool:
	return _left > 0.0

## How strong the tear is, 1 at the ping down to 0.
func amount() -> float:
	return pow(_left / TEAR, 2.0)

func _roll() -> void:
	_mat.set_shader_parameter("seed", _rng.randf() * 100.0)
	var reach := size.length() * 0.5 + MARGIN + 20.0
	_lines.clear()
	for i in _rng.randi_range(2, 5):
		var w := _rng.randf_range(20.0, 90.0)
		_lines.append(Rect2(Vector2(_rng.randf_range(-reach, reach - w), _rng.randf_range(-reach * 0.6, reach * 0.6)), Vector2(w, 1.0)))
	_specks.resize(0)
	for i in int(PARTICLES * amount()) + 4:
		var r := reach * sqrt(_rng.randf()) * 0.9
		var a := _rng.randf() * TAU
		_specks.append(Vector2(cos(a) * r, sin(a) * r * 0.75))

func _draw() -> void:
	if not is_tearing():
		return
	var k := amount()
	# Level with the screen, whichever way the can lies
	draw_set_transform(Vector2.ZERO, -global_rotation)
	for line in _lines:
		draw_rect(line, Color(Colors.CREAM, PARTICLE_ALPHA * 0.6 * k))
	for i in _specks.size():
		draw_rect(Rect2(_specks[i].floor(), Vector2(2.0 if i % 4 == 0 else 1.0, 1.0)), Color(Colors.CREAM_SOFT, PARTICLE_ALPHA * k))
	draw_set_transform(Vector2.ZERO)
