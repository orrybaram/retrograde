extends CanvasLayer
class_name AmberView

## The world as the dock's terminal shows it: drained to the phosphor's amber, bent to the
## glass and turned down to a ghost behind the text. Sits over the PixelPass and under the UI,
## whose own shader lets it through (UIGlow.look_through). SpacePortDialogue works it
## (`look`) as the pilot comes aboard and leaves; at 0 it draws nothing.

var _amount := 0.0

@onready var _material: ShaderMaterial = $Pass.material


func _ready() -> void:
	add_to_group("amber_view")
	_material.set_shader_parameter("phosphor", Vector3(Colors.TERM.r, Colors.TERM.g, Colors.TERM.b))
	_on_setting(&"glass")
	Settings.changed.connect(_on_setting)
	get_viewport().size_changed.connect(_fit)
	_fit()
	look(0.0, 1.0)


## `amount`, 0..1: how far the view has turned into the terminal. `light`: how bright it still is.
func look(amount: float, light: float) -> void:
	_amount = amount
	visible = amount > 0.0
	_material.set_shader_parameter("amount", amount)
	_material.set_shader_parameter("light", light)


## How far the view has turned, 0..1.
func turned() -> float:
	return _amount


func _on_setting(id: StringName) -> void:
	if id == &"glass":
		_material.set_shader_parameter("bend", 1.0 if Settings.choice(id) == 0 else 0.0)


func _fit() -> void:
	_material.set_shader_parameter("view_height", get_viewport().get_visible_rect().size.y)
