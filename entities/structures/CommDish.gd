extends Node2D
class_name CommDish

signal settled

const LIMP_ANGLE := deg_to_rad(115.0)
const SWAY := deg_to_rad(4.0)
const SWAY_PERIOD := 5.0
const SWING_RATE := 2.5
const WAKE_SWING_SPEED := deg_to_rad(120.0)
const WAKE_SWING_MAX_TIME := PI / WAKE_SWING_SPEED
const SETTLE_ANGLE := deg_to_rad(1.5)
const PING_STRENGTH := 12.0
const PING_ALPHA := 0.3
const PING_WIDTH := 2.5
const PING_GLOW_TIME := 0.9
const PING_COOLDOWN := 2.5
const DISH_ANSWER_DELAY := 2.0

var limp := false:
	set(on):
		if limp and not on:
			_waking = true
		limp = on
var _clock := 0.0
var _settled := false
var _waking := false
var _pulse: SonarPulse
var _cooldown := 0.0
var _glow: Tween

func _ready() -> void:
	add_to_group("sonar_listeners")

func sonar_point() -> Vector2:
	return global_position

func on_sonar_touched(_strength := 1.0) -> void:
	if can_answer() and not _in_prologue():
		ping()

func _in_prologue() -> bool:
	var gs := get_tree().get_first_node_in_group(&"game_state") if is_inside_tree() else null
	var progress: Progress = gs.get("progress") if gs else null
	return progress != null and progress.in_prologue()

func can_answer() -> bool:
	return not limp and not _waking and _settled and _cooldown <= 0.0

func _process(delta: float) -> void:
	_clock += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	var target := limp_rotation(_clock) if limp else _sun_rotation()
	if not _settled:
		rotation = target
		_settled = true
		return
	if _waking:
		rotation = rotate_toward(rotation, rotation + angle_difference(rotation, target), WAKE_SWING_SPEED * delta)
	else:
		rotation = lerp_angle(rotation, target, minf(1.0, SWING_RATE * delta))
	if _waking and absf(angle_difference(rotation, target)) <= SETTLE_ANGLE:
		_waking = false
		ping()
		settled.emit()

func ping() -> void:
	if _pulse == null:
		_pulse = SonarPulse.new()
		_pulse.name = "Ping"
		_pulse.sweep = false
		add_child(_pulse)
	_cooldown = PING_COOLDOWN
	Sfx.play_at(&"dish_ping", global_position)
	_pulse.send(PING_STRENGTH, PING_ALPHA, PING_WIDTH, Colors.PRIMARY)
	if _glow:
		_glow.kill()
	_glow = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	for part in get_children():
		if part is CanvasItem and part != _pulse:
			part.modulate = Colors.PRIMARY.lerp(Colors.CREAM, 0.25)
			_glow.tween_property(part, "modulate", Color.WHITE, PING_GLOW_TIME)
	EventBus.sonar_pulsed.emit(global_position)
	_reach_dish_listeners()

func _reach_dish_listeners() -> void:
	for node in get_tree().get_nodes_in_group("dish_listeners"):
		if not node.has_method("on_dish_ping"):
			continue
		var id := node.get_instance_id()
		get_tree().create_timer(DISH_ANSWER_DELAY, false).timeout.connect(func() -> void:
			var listener := instance_from_id(id)
			if listener and is_instance_valid(listener):
				listener.on_dish_ping())

func cancel_wake() -> void:
	_waking = false
	_settled = false

func is_waking() -> bool:
	return _waking

static func limp_rotation(t: float) -> float:
	return LIMP_ANGLE + sin(t * TAU / SWAY_PERIOD) * SWAY

func _sun_rotation() -> float:
	var parent := get_parent() as Node2D
	var world := (VoidZone.sun_position() - global_position).angle()
	return world - (parent.global_rotation if parent else 0.0)
