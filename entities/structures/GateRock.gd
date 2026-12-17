extends RigidBody2D
class_name GateRock

const DISTANCE := 2500.0
const RADIUS := 175.0
const LUMP := 0.09
const SIDES := 28
const SHAPE_SEED := 4207
const THRESHOLD := 1.6
const PULL_TIME := 1.6
const ANSWER_RANGE := 700.0
const EXPOSED := 30.0
const SUNK_TURN := deg_to_rad(28.0)

var outline := PackedVector2Array()
var _craters: Array = []


func _init() -> void:
	gravity_scale = 0.0
	mass = 1000000.0
	freeze = true
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	z_index = 1
	_shape()


func _ready() -> void:
	add_to_group("gate_rocks")
	var shape := CollisionPolygon2D.new()
	shape.polygon = outline
	add_child(shape)


static func home() -> Vector2:
	return Vector2.from_angle(GateChunks.mid(GateChunks.STONE_2)) * DISTANCE


func ground_radius() -> float:
	return RADIUS


func sunk_direction() -> Vector2:
	return (-position).normalized().rotated(SUNK_TURN)


func bury(piece: Freight) -> void:
	if piece == null:
		return
	var dir := sunk_direction()
	var half := Freight.bounds(piece.outline).size.x * 0.5
	if not piece.is_buried() or not piece.lodged:
		piece.lodge_in(self, dir * (RADIUS + EXPOSED - half))
	else:
		piece.lodge_in(self, piece.lodged_offset)
	piece.global_position = piece.lodged_spot()
	piece.global_rotation = global_rotation + piece.lodged_offset.angle() + PI
	piece.pull_time = PULL_TIME
	piece.answer_range = ANSWER_RANGE
	piece.bury_in(self, THRESHOLD)


func clear_old_plating() -> void:
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.old_plating and block.lodged:
			block.remove_from_group("freight")
			block.queue_free()


func _shape() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SHAPE_SEED
	outline.clear()
	for i in SIDES:
		var a := TAU * i / SIDES
		outline.append(Vector2.from_angle(a) * RADIUS * (1.0 + rng.randf_range(-LUMP, LUMP)))
	_craters.clear()
	for i in 9:
		var at := Vector2.from_angle(rng.randf() * TAU) * RADIUS * sqrt(rng.randf()) * 0.72
		_craters.append([at, rng.randf_range(7.0, 20.0)])


func _draw() -> void:
	draw_colored_polygon(outline, Colors.HULL_DARK)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var lit := (a + b).normalized().dot(Vector2(-0.7, -0.7)) > 0.2
		draw_line(a, b, Colors.HULL_LIGHT if lit else Colors.HULL_MID, 4.0)
	for c in _craters:
		draw_circle(c[0], c[1], Colors.HULL_MID)
		draw_arc(c[0], c[1], PI * 0.75, PI * 1.75, 10, Colors.SPACE, 2.0)
