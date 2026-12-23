extends RigidBody2D
class_name BeltRock

const SHADER := preload("res://entities/structures/Asteroid.gdshader")

static var _shapes := {}

var art: AsteroidArt
var key := Vector3i.ZERO
var _mat := ShaderMaterial.new()
var _scope_target: BeltRockMinimapTarget = null


static func make(of: AsteroidArt) -> BeltRock:
	var rock := BeltRock.new()
	rock.art = of
	return rock


# Shared by every rock with the same art: cutting an outline into convex pieces is slow
static func shapes_of(of: AsteroidArt) -> Array:
	if not _shapes.has(of):
		var cut: Array = []
		for points in Geometry2D.decompose_polygon_in_convex(of.outline):
			var shape := ConvexPolygonShape2D.new()
			shape.points = points
			cut.append(shape)
		_shapes[of] = cut
	return _shapes[of]


func _init() -> void:
	gravity_scale = 0.0
	mass = 1000000.0
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	freeze = true
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	add_to_group("belt_rocks")
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"atlas", art.atlas)
	_mat.set_shader_parameter(&"space_color", Colors.SPACE_BG)
	_mat.set_shader_parameter(&"texels", float(art.atlas.get_width()))
	material = _mat
	for shape: ConvexPolygonShape2D in shapes_of(art):
		var node := CollisionShape2D.new()
		node.shape = shape
		add_child(node)
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		_scope_target = BeltRockMinimapTarget.new(self)
		minimap.register_target(_scope_target)


func _exit_tree() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap and _scope_target:
		minimap.unregister_target(_scope_target)
	_scope_target = null


func come_loose() -> void:
	freeze = false
	can_sleep = false
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE


func light(sun: Vector2) -> void:
	_mat.set_shader_parameter(&"light_dir", (sun - global_position).rotated(-global_rotation).normalized())


func _draw() -> void:
	draw_texture_rect(art.atlas, Rect2(Vector2.ONE * art.size * -0.5, Vector2.ONE * art.size), false)
