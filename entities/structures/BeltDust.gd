extends Node2D
class_name BeltDust

const SHADER := preload("res://entities/structures/BeltDust.gdshader")
const DARK := Color(0.145, 0.132, 0.1)
const PALE := Color(0.25, 0.222, 0.165)
const MARGIN := 60.0

var _mat := ShaderMaterial.new()
var _span := Vector2.ZERO


func _init() -> void:
	top_level = true
	# Over the rocks (1), under the motes (10)
	z_index = 5
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"inner", BeltLayout.INNER)
	_mat.set_shader_parameter(&"outer", BeltLayout.OUTER)
	_mat.set_shader_parameter(&"dark", DARK)
	_mat.set_shader_parameter(&"pale", PALE)
	material = _mat


func follow(sun: Vector2, ship: Vector2, clock: float) -> void:
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	global_position = view.get_center()
	_mat.set_shader_parameter(&"centre", global_position - sun)
	_mat.set_shader_parameter(&"ship", ship - sun)
	_mat.set_shader_parameter(&"clock", clock)
	if _span != view.size:
		_span = view.size
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(_span * -0.5, _span).grow(MARGIN), Color.WHITE)
