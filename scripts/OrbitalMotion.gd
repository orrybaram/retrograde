extends Node
class_name OrbitalMotion

enum PositionMode {
	LOCAL,
	GLOBAL
}

@export var orbital_distance: float = 500.0
@export var period_days: int = 0
@export var retrograde: bool = false
@export var initial_angle: float = 0.0
@export var eccentricity: float = 0.0
@export var enable_orbiting: bool = true
@export var position_mode: PositionMode = PositionMode.LOCAL
@export var auto_initialize: bool = true

var orbital_body: Node2D = null
var orbital_angle: float = 0.0
var initialized: bool = false
var angle_source: OrbitalMotion = null
var angle_offset := 0.0

const DAY_SLOWDOWN := 12


static func attach(rider: Node2D, mode := PositionMode.LOCAL) -> OrbitalMotion:
	var motion := OrbitalMotion.new()
	motion.auto_initialize = false
	motion.position_mode = mode
	rider.add_child(motion)
	return motion

func read_exports(rider: Node2D) -> void:
	orbital_distance = rider.orbital_distance
	period_days = rider.period_days
	retrograde = rider.retrograde
	initial_angle = rider.initial_angle
	enable_orbiting = rider.enable_orbiting

func lock_to(path: NodePath, offset := 0.0, share_eccentricity := false) -> bool:
	var parent := get_orbital_parent()
	if path.is_empty() or parent == null:
		return false
	var body := parent.get_node_or_null(path)
	var source: OrbitalMotion = body.get("_orbital_motion") if body else null
	if source == null:
		push_warning("%s: geosync_with has no orbit to follow (%s)" % [parent.name, path])
		return false
	angle_source = source
	angle_offset = offset
	if share_eccentricity:
		eccentricity = source.eccentricity
	place_for_day(Calendar.day)
	return true

func get_orbital_parent() -> Node2D:
	return get_parent() as Node2D

func is_phase_locked() -> bool:
	return angle_source != null and is_instance_valid(angle_source)

func effective_period() -> int:
	if is_phase_locked():
		return angle_source.effective_period()
	return period_days * DAY_SLOWDOWN if period_days > 0 else 0

func angle_on(day: int) -> float:
	if is_phase_locked():
		var along := angle_source.angle_on(day)
		return along if angle_offset == 0.0 else fposmod(along + angle_offset, TAU)
	if period_days <= 0:
		return fposmod(initial_angle, TAU)
	var period := effective_period()
	var lap := float(posmod(day - Calendar.FIRST_DAY + DAY_SLOWDOWN, period)) / float(period)
	var turned := TAU * lap * (-1.0 if retrograde else 1.0)
	return fposmod(initial_angle + turned, TAU)

func offset_at(angle: float) -> Vector2:
	var r := orbital_distance
	if eccentricity != 0.0:
		var e := clampf(eccentricity, 0.0, 0.99)
		r = orbital_distance * (1.0 - e * e) / (1.0 + e * cos(angle))
	return Vector2(cos(angle), sin(angle)) * r

func offset_on(day: int) -> Vector2:
	return offset_at(angle_on(day))

func position_on(day: int) -> Vector2:
	var parent := get_orbital_parent()
	if not enable_orbiting or not initialized or not orbital_body \
			or not is_instance_valid(orbital_body):
		return parent.global_position if parent else Vector2.ZERO
	var anchor := OrbitalMotion.body_position_on(orbital_body, day)
	var offset := offset_on(day)
	if position_mode == PositionMode.LOCAL:
		offset = orbital_body.global_transform.basis_xform(offset)
	return anchor + offset

static func body_position_on(body: Node2D, day: int) -> Vector2:
	var motion = body.get("_orbital_motion")
	if motion is OrbitalMotion:
		return (motion as OrbitalMotion).position_on(day)
	return body.global_position

func place_for_day(day: int) -> void:
	if not enable_orbiting or not initialized or not orbital_body:
		return
	if not is_instance_valid(orbital_body):
		return
	var parent := get_orbital_parent()
	if not parent:
		return
	orbital_angle = angle_on(day)
	match position_mode:
		PositionMode.LOCAL:
			parent.position = offset_at(orbital_angle)
		PositionMode.GLOBAL:
			parent.global_position = position_on(day)
	if parent is RigidBody2D:
		(parent as RigidBody2D).linear_velocity = Vector2.ZERO

func initialize(body: Node2D = null, start_angle: float = NAN) -> void:
	if body:
		orbital_body = body
	if not is_nan(start_angle):
		initial_angle = start_angle
	orbital_angle = angle_on(Calendar.day)
	initialized = true
	_hold_body()
	place_for_day(Calendar.day)

func _hold_body() -> void:
	var body := get_orbital_parent() as RigidBody2D
	if body == null:
		return
	body.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	body.freeze = true

func _enter_tree() -> void:
	add_to_group(Calendar.ORBIT_GROUP)

func _ready() -> void:
	if not auto_initialize:
		return

	var parent = get_orbital_parent()
	if parent:
		var grandparent = parent.get_parent()
		if grandparent is Node2D:
			orbital_body = grandparent as Node2D
			initialize()
