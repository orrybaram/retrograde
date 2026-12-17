extends RigidBody2D
class_name PieceBody

const LAYER := 9
const SHIP_LAYER := 10
# Both masks must see each other, or Godot treats a resting piece as immovable.
const LOOSE_LAYER := 11
const KNOCKED_SPEED := 1.0

const KNOCK_DAMAGE_SPEED := 450.0
const KNOCK_DAMAGE_SCALE := 0.1

const KNOCKED_LINEAR_DAMP := 0.05
const KNOCKED_ANGULAR_DAMP := 0.1

const _MATERIAL_BOUNCE := 0.3
const _MATERIAL_FRICTION := 0.2

var velocity_before_step := Vector2.ZERO
var knocked := false
var carried := Vector2.ZERO
var follower: Node2D = null
var left_position := Vector2.INF
var left_rotation := 0.0
var well := Callable()


func _init() -> void:
	name = "PieceBody"
	top_level = true
	gravity_scale = 0.0
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector2.ZERO
	# Asleep, a slow idle spin would stop.
	can_sleep = false
	var material := PhysicsMaterial.new()
	material.bounce = _MATERIAL_BOUNCE
	material.friction = _MATERIAL_FRICTION
	physics_material_override = material
	settle()


static func bit(layer: int) -> int:
	return 1 << (layer - 1)

func settle() -> void:
	knocked = false
	collision_layer = bit(LAYER)
	collision_mask = bit(SHIP_LAYER) | bit(LOOSE_LAYER)
	linear_damp = 0.0
	angular_damp = 0.0

func knock() -> void:
	knocked = true
	collision_layer = 1 | bit(LAYER) | bit(LOOSE_LAYER)
	collision_mask = 1 | bit(LAYER) | bit(SHIP_LAYER) | bit(LOOSE_LAYER)
	# Damping would bleed off the orbit and drop the piece into its body.
	linear_damp = 0.0 if well.is_valid() else KNOCKED_LINEAR_DAMP
	angular_damp = KNOCKED_ANGULAR_DAMP

func seat(pose: Transform2D, spin: float, velocity := Vector2.ZERO) -> void:
	settle()
	global_transform = pose
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, pose)
	linear_velocity = velocity
	carried = velocity
	angular_velocity = spin
	velocity_before_step = velocity
	_lead(pose)

func holds_follower() -> bool:
	return follower != null and follower.global_position == left_position \
		and follower.rotation == left_rotation

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if knocked and well.is_valid():
		state.linear_velocity += (well.call(state.transform.origin) as Vector2) * state.step
	if holds_follower():
		_lead(state.transform)

func _lead(pose: Transform2D) -> void:
	if follower == null:
		return
	if follower.global_position != pose.origin:
		follower.global_position = pose.origin
	var turned := pose.get_rotation()
	if follower.rotation != turned:
		follower.rotation = turned
	left_position = follower.global_position
	left_rotation = follower.rotation

static func let_bump(body: CollisionObject2D) -> void:
	body.collision_layer |= bit(SHIP_LAYER)
	body.collision_mask |= bit(LAYER)
