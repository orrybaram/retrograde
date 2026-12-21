extends RigidBody2D
class_name GateRock

const DISTANCE := 2500.0
const RADIUS := 175.0
const ART := preload("res://assets/asteroids/deep_bite.tres")
const SHADER := preload("res://entities/structures/Asteroid.gdshader")
const THRESHOLD := 1.6
const PULL_TIME := 1.6
const EXPOSED := 30.0
const SUNK_TURN := deg_to_rad(28.0)
const SPIN := deg_to_rad(0.5)

var outline: PackedVector2Array = ART.outline
var chart_key := ""
var _scope_target: AsteroidMinimapTarget = null
var _seat_edge := 0.0
var _stone: ScrapBlock = null
var _stone_turn := 0.0
var _mat := ShaderMaterial.new()


func _init() -> void:
	gravity_scale = 0.0
	mass = 1000000.0
	freeze = true
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"atlas", ART.atlas)
	_mat.set_shader_parameter(&"space_color", Colors.SPACE_BG)
	_mat.set_shader_parameter(&"glow_color", HoldCrate.GLOW)
	_mat.set_shader_parameter(&"texels", float(ART.atlas.get_width()))
	material = _mat


func _ready() -> void:
	add_to_group("gate_rocks")
	var shape := CollisionPolygon2D.new()
	shape.polygon = outline
	add_child(shape)
	_register_with_minimap.call_deferred()


func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree()) if is_inside_tree() else null
	if minimap:
		_scope_target = AsteroidMinimapTarget.new(self, chart_key)
		minimap.register_target(_scope_target)


func _exit_tree() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap and _scope_target:
		minimap.unregister_target(_scope_target)
	_scope_target = null


static func home() -> Vector2:
	return Vector2.from_angle(GateChunks.mid(GateChunks.STONE_2)) * DISTANCE


func _physics_process(delta: float) -> void:
	rotation = wrapf(rotation + SPIN * delta, -PI, PI)
	if is_instance_valid(_stone) and _stone.is_buried() and _stone.lodged_in == self:
		# Aimed at the angle, not a fixed spin, so it can't drift out of its seat.
		_stone.lodged_spin = angle_difference(_stone.global_rotation, global_rotation + _stone_turn) / delta


func _process(_delta: float) -> void:
	var to_sun := VoidZone.sun_position() - global_position
	if not to_sun.is_zero_approx():
		_mat.set_shader_parameter(&"light_dir", to_sun.rotated(-global_rotation).normalized())
	_mat.set_shader_parameter(&"glow", _glow())


func _glow() -> Vector4:
	if not is_instance_valid(_stone) or not _stone.tear().is_tearing():
		return Vector4.ZERO
	var at := to_local(_stone.global_position) / ART.size + Vector2(0.5, 0.5)
	return Vector4(at.x, at.y, HoldCrate.GLOW_RADIUS / ART.size, HoldCrate.GLOW_STRENGTH * sqrt(_stone.tear().amount()))


# Where the stone sits: the rock is far from round.
func ground_radius() -> float:
	if _seat_edge <= 0.0:
		_seat_edge = ART.edge_toward(sunk_direction())
	return _seat_edge


func sunk_direction() -> Vector2:
	return (-position).normalized().rotated(SUNK_TURN)


func bury(piece: Freight) -> void:
	if piece == null:
		return
	var dir := sunk_direction()
	var half := Freight.bounds(piece.outline).size.x * 0.5
	var seat := dir * (ground_radius() + EXPOSED - half)
	# A save from when the rock was round holds an offset off this one's edge.
	var kept := piece.is_buried() and piece.lodged and piece.lodged_offset.distance_to(seat) <= Freight.PULL_RISE + 1.0
	piece.lodge_in(self, piece.lodged_offset if kept else seat)
	_stone = piece as ScrapBlock
	piece.global_position = piece.lodged_spot()
	_stone_turn = piece.lodged_offset.angle() + PI
	piece.global_rotation = global_rotation + _stone_turn
	piece.pull_time = PULL_TIME
	piece.bury_in(self, THRESHOLD)


func clear_old_plating() -> void:
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.old_plating and block.lodged:
			block.remove_from_group("freight")
			block.queue_free()


func _draw() -> void:
	draw_texture_rect(ART.atlas, Rect2(Vector2.ONE * ART.size * -0.5, Vector2.ONE * ART.size), false)
