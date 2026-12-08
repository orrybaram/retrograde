extends RigidBody2D
class_name PieceBody

## The physical body of a ring piece (OrbitalNode): what the ship really bumps into. A
## piece is light next to the ship, so a knock sends it tumbling off, but a big one takes
## a felt bite out of the ship's speed; it drifts on in zero-g, scattering what it runs
## into, until the day turns and puts it back.
##
## The body is the piece's own child but `top_level`, carrying the piece's collision
## polygon with the piece's scale baked in (a rigid body can't be scaled). The piece
## (OrbitalNode) seats it at its own pose, then follows it: every step the body is live,
## the body puts its `follower` (the piece) where the step left it, before anything draws. Its centre of mass is the piece's origin, so the
## gentle idle spin (a real angular velocity) never carries the piece anywhere.
##
## Names no other gameplay class: OrbitalNode, Ship and FlyingState all name this one.

## Its own physics layer. Untouched, a piece is on this layer only and looks for nothing
## but SHIP_LAYER and LOOSE_LAYER, so a piece that spawns overlapping a neighbour or a
## station never shoves it - nothing moves until something moving hits it.
const LAYER := 9
## Carried by the ship and Freight (on top of layer 1): what an untouched piece answers to.
const SHIP_LAYER := 10
## Carried by a knocked piece. An untouched piece has to look for it too: Godot only pushes
## a body whose mask sees the other one, so without it a resting piece is an immovable
## wall to a tumbling one instead of being knocked loose in turn.
const LOOSE_LAYER := 11
## Knocked loose, it also takes layer 1 and looks for everything: it bounces off planets
## and stations and scatters the pieces it runs into (which are knocked loose in turn).
const KNOCKED_SPEED := 1.0  # px/s

## Bumping into a piece only hurts the hull above this closing speed (px/s): well past
## cruise speed (Ship.cruise_speed, 300), so only a hard boost through a ring dents it.
const KNOCK_DAMAGE_SPEED := 450.0
## And then only a little: this share of the ship's ordinary crash damage.
const KNOCK_DAMAGE_SCALE := 0.1

## Loose, a piece keeps almost all its drift and most of its tumble (it is in zero-g);
## the traces of damping only let a knocked ring settle in the end.
const KNOCKED_LINEAR_DAMP := 0.05
const KNOCKED_ANGULAR_DAMP := 0.1

const _MATERIAL_BOUNCE := 0.3
const _MATERIAL_FRICTION := 0.2

## The body's velocity before this physics step, written by its piece every frame. The
## ship reads impacts after the step, when the solver has already flung the piece off;
## this is what it was doing before the hit.
var velocity_before_step := Vector2.ZERO
## Knocked loose since it was last seated.
var knocked := false
## The velocity it was seated with: a piece of orbital scrap is carried round its body
## (OrbitalRingSpawner), and only moving off that counts as a knock.
var carried := Vector2.ZERO
## The piece that goes where this body goes (typed Node2D: this class names no other).
var follower: Node2D = null
## Where (and how turned) this body last left its follower. A follower found anywhere else
## has been placed by something else since (a spawner, the day's orbit): re-seat it there.
var left_position := Vector2.INF
var left_rotation := 0.0
## Orbital scrap's pull (OrbitalRingSpawner.pull_at): position (global) -> acceleration. Knocked
## loose, the piece falls round its body the way the ship does, so a nudge bends its orbit
## and a hard knock throws it out; empty for a piece in flat space.
var well := Callable()


func _init() -> void:
	name = "PieceBody"
	top_level = true
	gravity_scale = 0.0
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector2.ZERO
	# A slow idle spin sits under the sleep threshold: asleep it would stop turning
	can_sleep = false
	var material := PhysicsMaterial.new()
	material.bounce = _MATERIAL_BOUNCE
	material.friction = _MATERIAL_FRICTION
	physics_material_override = material
	settle()


static func bit(layer: int) -> int:
	return 1 << (layer - 1)

## Back to untouched: only the ship can move it, and nothing slows it.
func settle() -> void:
	knocked = false
	collision_layer = bit(LAYER)
	collision_mask = bit(SHIP_LAYER) | bit(LOOSE_LAYER)
	linear_damp = 0.0
	angular_damp = 0.0

## Knocked loose: it collides with everything now, and slowly settles.
func knock() -> void:
	knocked = true
	collision_layer = 1 | bit(LAYER) | bit(LOOSE_LAYER)
	collision_mask = 1 | bit(LAYER) | bit(SHIP_LAYER) | bit(LOOSE_LAYER)
	# Damping would bleed a falling piece's orbit away and drop it into its body
	linear_damp = 0.0 if well.is_valid() else KNOCKED_LINEAR_DAMP
	angular_damp = KNOCKED_ANGULAR_DAMP

## Put the body at `pose`, still but for `spin` (or moving at `velocity`, carried round its
## orbit), untouched. Straight through the physics server too, so the step that follows
## starts from here.
func seat(pose: Transform2D, spin: float, velocity := Vector2.ZERO) -> void:
	settle()
	global_transform = pose
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, pose)
	linear_velocity = velocity
	carried = velocity
	angular_velocity = spin
	velocity_before_step = velocity
	_lead(pose)

## Whether the follower is still where this body last left it.
func holds_follower() -> bool:
	return follower != null and follower.global_position == left_position \
		and follower.rotation == left_rotation

## Each step: take the follower to where the step left this body. A follower placed
## somewhere else since (between its own physics frame and this step) is left there: it
## re-seats this body at its next physics frame.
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

## Put the ship (or Freight) on SHIP_LAYER and have it look for pieces.
static func let_bump(body: CollisionObject2D) -> void:
	body.collision_layer |= bit(SHIP_LAYER)
	body.collision_mask |= bit(LAYER)

## Polygon area (px²), shoelace: what a piece's mass is worked out from.
static func polygon_area(points: PackedVector2Array, xform: Transform2D) -> float:
	var sum := 0.0
	var n := points.size()
	for i in n:
		var a := xform * points[i]
		var b := xform * points[(i + 1) % n]
		sum += a.x * b.y - b.x * a.y
	return absf(sum) * 0.5
