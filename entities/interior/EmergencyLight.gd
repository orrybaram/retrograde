extends Node2D
class_name EmergencyLight

## A dying emergency light on a derelict's wall: a small red bar, and the pool of light it
## throws on the dark art round it (Interior hands it to InteriorLamp.gdshader). It breathes
## slowly and now and then drops out. Place it in the interior's scene.

@export var radius := 130.0
## How bright its pool is at its heart.
@export var strength := 1.4

var _t := 0.0

func _ready() -> void:
	add_to_group("emergency_lights")
	# Out of step with the others by where it hangs, not by a roll
	_t = fmod(absf(position.x) * 0.37 + absf(position.y) * 0.11, 20.0)

func _process(delta: float) -> void:
	_t += delta
	Sfx.hold_at(&"emergency_buzz", self)
	queue_redraw()

## 0 to 1.
func brightness() -> float:
	var b := 0.75 + 0.25 * sin(_t * 1.1)
	if sin(_t * 5.9) > 0.96 and sin(_t * 0.7) > 0.0:
		b *= 0.3
	return b

func _draw() -> void:
	draw_rect(Rect2(-6, -2, 12, 4), Color(Colors.RUST_RED, 0.35 + 0.65 * brightness()))
