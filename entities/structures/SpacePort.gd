extends StaticBody2D
class_name SpacePort

signal ship_landed(ship: Ship)
signal ship_took_off(ship: Ship)

@export var needs_core := false

@export var landing_pad_size: Vector2 = Vector2(100, 20)
@export var light_blink_rate: float = 1.0
@export var landing_lock_distance: float = 60.0
@export var dock_offset := Vector2.ZERO

var _landing_area: Area2D = null
var _ship_on_pad: Ship = null
var _left_light: Polygon2D = null
var _right_light: Polygon2D = null
var _lit := false
var _clock := 0.0
var _glow := 0.0
var _glow_view: Node2D = null

const RIGHT_PERIOD := 1.23
const BLINK_DIM := 0.3
const GLOW_FAR := 520.0
const GLOW_NEAR := 180.0
const GLOW_FADE := 0.8
const GLOW_RADIUS := 85.0
const GLOW_ALPHA := 0.2

static var _glow_texture: GradientTexture2D = null
const UNLIT := Colors.HULL_MID

func _ready() -> void:
	add_to_group("space_ports")
	add_to_group("dockable")

	_landing_area = get_node_or_null("LandingArea") as Area2D
	_left_light = get_node_or_null("LeftLight") as Polygon2D
	_right_light = get_node_or_null("RightLight") as Polygon2D

	if _landing_area:
		_landing_area.body_entered.connect(_on_body_entered)
		_landing_area.body_exited.connect(_on_body_exited)

	_lit = _left_light != null and _right_light != null
	_clock = randf() * 100.0
	if _lit:
		_build_glow()

func _on_body_entered(body: Node2D) -> void:
	if body is Ship:
		var ship = body as Ship
		_check_landing(ship)

func _on_body_exited(body: Node2D) -> void:
	if body is Ship:
		if body == _ship_on_pad:
			var ship = body as Ship
			_ship_on_pad = null
			ship_took_off.emit(ship)

func _check_landing(ship: Ship) -> void:
	if _ship_on_pad:
		return

	var state_machine = ship.get_node_or_null("StateMachine") as StateMachine
	var is_landed = false

	if state_machine:
		var current_state_name = state_machine.get_current_state_name()
		if current_state_name == "LandedState":
			is_landed = true

	var velocity = ship.linear_velocity.length()
	var is_slow = velocity < 50.0

	if is_landed or is_slow:
		_ship_on_pad = ship
		ship_landed.emit(ship)

static func lamp_level(clock: float, period: float) -> float:
	return lerpf(BLINK_DIM, 1.0, 0.5 + 0.5 * cos(clock * TAU / maxf(period, 0.01)))

static func glow_at(distance: float) -> float:
	return 1.0 - smoothstep(GLOW_NEAR, GLOW_FAR, distance)

func glow_target() -> float:
	if not _lit:
		return 0.0
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or ship.is_gone() or ship.docked_port() == self:
		return 0.0
	return glow_at(ship.global_position.distance_to(get_dock_position()))

func _process(delta: float) -> void:
	if _left_light == null or _right_light == null:
		return
	_clock += delta
	if _lit:
		_left_light.modulate.a = lamp_level(_clock, light_blink_rate)
		_right_light.modulate.a = lamp_level(_clock, light_blink_rate * RIGHT_PERIOD)
	var was := _glow
	_glow = move_toward(_glow, glow_target(), delta / GLOW_FADE)
	_glow_view.visible = _glow > 0.0
	if _glow > 0.0 or was > 0.0:
		_glow_view.queue_redraw()

func _build_glow() -> void:
	if _glow_texture == null:
		_glow_texture = GradientTexture2D.new()
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
		_glow_texture.gradient = Gradient.new()
		_glow_texture.gradient.set_color(0, Color.WHITE)
		_glow_texture.gradient.set_color(1, Color(1, 1, 1, 0))
		_glow_texture.gradient.add_point(0.4, Color(1, 1, 1, 0.3))
	_glow_view = Node2D.new()
	_glow_view.name = "Glow"
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow_view.material = additive
	_glow_view.visible = false
	_glow_view.draw.connect(_draw_glow)
	add_child(_glow_view)

func _draw_glow() -> void:
	for lamp: Polygon2D in [_left_light, _right_light]:
		var mid := (lamp.polygon[0] + lamp.polygon[2]) * 0.5
		var box := Rect2(mid - Vector2.ONE * GLOW_RADIUS, Vector2.ONE * GLOW_RADIUS * 2.0)
		var level := lerpf(0.6, 1.0, lamp.modulate.a)
		_glow_view.draw_texture_rect(_glow_texture, box, false, Color(lamp.color, GLOW_ALPHA * level * _glow))

func is_lit() -> bool:
	return _lit

func set_lit(on: bool) -> void:
	if not _left_light or not _right_light:
		return
	_lit = on
	if on:
		_left_light.modulate = Color.WHITE
		_right_light.modulate = Color.WHITE
		return
	_left_light.modulate = UNLIT
	_right_light.modulate = UNLIT

func is_open() -> bool:
	if not needs_core:
		return true
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs != null and gs.progress.flagged(Progress.CORE_STARTED)

func accepts_docking() -> bool:
	return true

func get_dock_position() -> Vector2:
	return to_global(dock_offset)

func get_dock_rotation() -> float:
	return global_rotation

func get_dock_distance() -> float:
	return landing_lock_distance

func get_dock_velocity() -> Vector2:
	var node := get_parent()
	while node and not node is RigidBody2D:
		node = node.get_parent()
	var body := node as RigidBody2D
	if body == null:
		return Vector2.ZERO
	var r := get_dock_position() - body.global_position
	return body.linear_velocity + body.angular_velocity * Vector2(-r.y, r.x)
