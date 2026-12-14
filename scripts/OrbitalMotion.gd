extends Node
class_name OrbitalMotion

## Composable node that puts its parent on an orbit around another body, one day at a time.
## Add as a child to any Node2D/RigidBody2D to make it orbit around another body.
##
## Nothing moves in flight. A body's angle is a pure function of the day (Calendar.day).
## Day 1 has it at `initial_angle + TAU / period_days` (the layout every new game opens on),
## and each day after turns it on by only 1/DAY_SLOWDOWN of a period's step, so a lap takes
## `period_days * DAY_SLOWDOWN` days (effective_period). The other way round for a
## retrograde orbit.
## The body is placed once when the orbit starts and again whenever the Calendar turns the
## day (Calendar.place_bodies calls `place_for_day` on every orbit in Calendar.ORBIT_GROUP),
## so any day's layout, past or future, can be read off exactly with `position_on`.
##
## Usage modes:
## 1. Auto-detection: Add as child, it finds parent's parent as orbital body
## 2. Manual setup: Call initialize(body) with orbital parameters
## 3. Spawner workflow: Set orbital params, then call initialize(body)

enum PositionMode {
	LOCAL,  ## Set parent.position (relative to orbital body, when parent is child of orbital body)
	GLOBAL  ## Set parent.global_position (when parent is NOT a child of orbital body)
}

# Orbital parameters (exported for editor configuration)
@export var orbital_distance: float = 500.0  ## Distance from orbital center
## Whole days for one lap. 0 holds the body at `initial_angle` every day.
@export var period_days: int = 0
## Laps the other way: the angle falls by TAU / period_days a day instead of rising.
@export var retrograde: bool = false
@export var initial_angle: float = 0.0  ## Radians; day 1 sits TAU / period_days on from it
@export var eccentricity: float = 0.0  ## 0.0 for circular, >0.0 for elliptical (0.0-0.99)
@export var enable_orbiting: bool = true  ## Off, the orbit never places its parent
@export var position_mode: PositionMode = PositionMode.LOCAL  ## How to set position
@export var auto_initialize: bool = true  ## Auto-init in _ready using parent's parent

# Runtime state
var orbital_body: Node2D = null  ## The body we orbit around
var orbital_angle: float = 0.0  ## The angle the parent was last placed at
var initialized: bool = false  ## Public for spawner access
## Phase lock. With this set, the orbit takes its angle from another orbit around the
## same body instead of its own, so it shares that orbit's period and phase and the two
## always read out along one line from that body. The radius stays this orbit's own: a
## locked orbit rides inside or outside the one it follows (or across from it: angle_offset),
## never beside it.
var angle_source: OrbitalMotion = null
## How far round from `angle_source` a locked orbit rides (rad): PI keeps it across the body
## from the one it follows (CallowPod, opposite the Veld Gate).
var angle_offset := 0.0

## How much slower than `period_days` alone the sky turns from one day to the next. A body
## that once jumped a third of the way round its planet overnight (SRV-7 round Rook) now
## creeps on by a few degrees, so a day's layout reads as the last one's.
const DAY_SLOWDOWN := 12


## A new orbit for `rider`, added to it and waiting: set it up, then `initialize` it with the
## body it goes round.
static func attach(rider: Node2D, mode := PositionMode.LOCAL) -> OrbitalMotion:
	var motion := OrbitalMotion.new()
	motion.auto_initialize = false
	motion.position_mode = mode
	rider.add_child(motion)
	return motion

## Take the orbit `rider` carries in its own exports (a Planet, SpaceStation or Gate). Not the
## eccentricity, which not every one of them has: left alone, the orbit is a circle.
func read_exports(rider: Node2D) -> void:
	orbital_distance = rider.orbital_distance
	period_days = rider.period_days
	retrograde = rider.retrograde
	initial_angle = rider.initial_angle
	enable_orbiting = rider.enable_orbiting

## Geostationary station-keeping: take the orbit of the body at `path` (from the parent) as this
## one's angle source, riding `offset` round from it, and place the parent again for the day (it
## was placed on its own angle until now). With `share_eccentricity` it takes the body's
## eccentricity too, so the gap between them stays nearly the same all lap. True once locked: an
## empty path, or one that leads nowhere or to something that doesn't orbit, leaves the parent on
## its own orbit.
##
## Call it deferred: the body being followed has to have built its own orbit first, and the
## scene makes no promise about which of two siblings is ready before the other.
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

## Get the parent node we're controlling
func get_orbital_parent() -> Node2D:
	return get_parent() as Node2D

func is_phase_locked() -> bool:
	return angle_source != null and is_instance_valid(angle_source)

## The period actually being run, in days: a locked orbit runs its source's.
func effective_period() -> int:
	if is_phase_locked():
		return angle_source.effective_period()
	return period_days * DAY_SLOWDOWN if period_days > 0 else 0

## The angle on `day`. Only the day within the lap counts, so a body is exactly back where
## it was every effective_period() days, however far the count has run.
func angle_on(day: int) -> float:
	if is_phase_locked():
		var along := angle_source.angle_on(day)
		return along if angle_offset == 0.0 else fposmod(along + angle_offset, TAU)
	if period_days <= 0:
		return fposmod(initial_angle, TAU)
	# Day 1 sits a whole period-step on from `initial_angle` (as it always has); every day
	# after adds a DAY_SLOWDOWN-th of one
	var period := effective_period()
	var lap := float(posmod(day - Calendar.FIRST_DAY + DAY_SLOWDOWN, period)) / float(period)
	var turned := TAU * lap * (-1.0 if retrograde else 1.0)
	return fposmod(initial_angle + turned, TAU)

## Offset from the orbital body at `angle` (focus at the body for an ellipse).
func offset_at(angle: float) -> Vector2:
	var r := orbital_distance
	if eccentricity != 0.0:
		var e := clampf(eccentricity, 0.0, 0.99)
		r = orbital_distance * (1.0 - e * e) / (1.0 + e * cos(angle))
	return Vector2(cos(angle), sin(angle)) * r

## Offset from the orbital body on `day`.
func offset_on(day: int) -> Vector2:
	return offset_at(angle_on(day))

## Where the parent sits (global) on `day`, without moving anything. The orbital body's own
## position on that day is worked out the same way, so the answer never depends on which
## orbit was placed first.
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

## Where `body` sits (global) on `day`: off its own orbit when it has one, else where it is.
static func body_position_on(body: Node2D, day: int) -> Vector2:
	var motion = body.get("_orbital_motion")
	if motion is OrbitalMotion:
		return (motion as OrbitalMotion).position_on(day)
	return body.global_position

## Put the parent where `day` says. The only thing that moves an orbiting body.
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
	# Bodies hold still all day: nothing left over from a nudge carries them off
	if parent is RigidBody2D:
		(parent as RigidBody2D).linear_velocity = Vector2.ZERO

## Initialize orbital motion and place the parent for today. Call after setting parameters.
## @param body The body to orbit around. If null, uses previously set orbital_body.
## @param start_angle Optional day-0 angle (uses initial_angle if not provided)
func initialize(body: Node2D = null, start_angle: float = NAN) -> void:
	if body:
		orbital_body = body
	if not is_nan(start_angle):
		initial_angle = start_angle
	orbital_angle = angle_on(Calendar.day)
	initialized = true
	_hold_body()
	place_for_day(Calendar.day)

## An orbiting rigid body is frozen (static): only `place_for_day` moves it. While orbits
## ran every frame they put back whatever the physics had shoved, so nothing showed; held
## still all day, a body the solver can move drifts off - SRV-7, pushed out of its own dock
## arm's boom collision, slid away from the pad and the Cradle at ~80 px/s. A body that
## doesn't orbit (the Sun) is held too: it parents every planet, so a ram that set it
## drifting would carry the whole system off.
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

	# Auto-detect orbital body: if parent's parent is a valid body, use it
	var parent = get_orbital_parent()
	if parent:
		var grandparent = parent.get_parent()
		if grandparent is Node2D:
			orbital_body = grandparent as Node2D
			initialize()

## Get current orbital distance (accounts for eccentricity)
func get_current_distance() -> float:
	return offset_at(orbital_angle).length()

## Get the global position where this orbit is centered
func get_orbital_center_global() -> Vector2:
	if orbital_body and is_instance_valid(orbital_body):
		return orbital_body.global_position
	return Vector2.ZERO
