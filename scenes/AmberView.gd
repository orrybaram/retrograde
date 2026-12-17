extends CanvasLayer
class_name AmberView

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


func look(amount: float, light: float) -> void:
	_amount = amount
	visible = amount > 0.0
	_material.set_shader_parameter("amount", amount)
	_material.set_shader_parameter("light", light)


func turned() -> float:
	return _amount


func _on_setting(id: StringName) -> void:
	if id == &"glass":
		_material.set_shader_parameter("bend", 1.0 if Settings.choice(id) == 0 else 0.0)


func _fit() -> void:
	_material.set_shader_parameter("view_height", get_viewport().get_visible_rect().size.y)
