extends Node2D
class_name EmergencyLight

## A light in a derelict: by default a dying emergency light on the wall, a small red bar
## that breathes slowly, now and then drops out and buzzes (Sfx emergency_buzz), and the pool of light it throws on the
## dark art round it (Interior hands it to InteriorLamp.gdshader). A work light is the same
## with its own colour, steady, and no bar. Place it in the interior's scene.

@export var radius := 190.0
## How bright its pool is at its heart.
@export var strength := 1.4
@export var color := Colors.RUST_RED
## Breathes and drops out now and then; off, it holds steady.
@export var flicker := true
## Draws its red bar on the wall.
@export var bar := true

var _t := 0.0

func _ready() -> void:
	add_to_group("emergency_lights")
	# Out of step with the others by where it hangs, not by a roll
	_t = fmod(absf(position.x) * 0.37 + absf(position.y) * 0.11, 20.0)

func _process(delta: float) -> void:
	_t += delta
	# The dying wall light buzzes; a work light is steady and quiet
	if bar:
		Sfx.hold_at(&"emergency_buzz", self)
		queue_redraw()

## 0 to 1.
func brightness() -> float:
	if not flicker:
		return 1.0
	var b := 0.75 + 0.25 * sin(_t * 1.1)
	if sin(_t * 5.9) > 0.96 and sin(_t * 0.7) > 0.0:
		b *= 0.3
	return b

func _draw() -> void:
	if not bar:
		return
	draw_rect(Rect2(-6, -2, 12, 4), Color(Colors.RUST_RED, 0.35 + 0.65 * brightness()))
