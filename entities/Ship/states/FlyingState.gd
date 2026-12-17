extends ShipState
class_name FlyingState

var ALIGNMENT_ANGLE_THRESHOLD_DEGREES: float = 30.0
var DOCK_MESSAGE_COOLDOWN: float = 2.0
# Without it, a ship lifting off is judged as landing again at once.
const LIFTOFF_GRACE := 0.9
const TURN_LAG := 0.3
const STRAFE_POWER := 0.6
const FREIGHT_KNOCK_SPEED := 400.0
const FREIGHT_KNOCK_SCALE := 0.5
const INTERIOR_LAYER := 1 << 11
const LIP_LAYER := 1 << 12

var _state_enter_time: float = 0.0
var _touchdown_pending := false
var _ground_grace := 0.0
# `action` must be seen up once, or the press that got here counts again.
var _action_armed := false
var _reach: Freight = null
var _approach: DerelictApproach = null
var _snag := MagnetSnag.new()

func enter() -> void:
	super.enter()
	_state_enter_time = Time.get_ticks_msec() / 1000.0
	_touchdown_pending = false
	_action_armed = false
	_magnet_target = null
	_seating = null
	# A stale spin would hold the ship to a stale speed.
	_left_spin = 0.0
	_boost_dv = Vector2.ZERO

func ignore_ground_for(seconds: float) -> void:
	_ground_grace = maxf(_ground_grace, seconds)

func is_ignoring_ground() -> bool:
	return _ground_grace > 0.0

func physics_process(delta: float) -> void:
	if not is_ship_valid():
		return
	_ground_grace = maxf(_ground_grace - delta, 0.0)

	if _approach_playing():
		_fly_approach(delta)
		return
	if _is_ui_blocking_input():
		ship.want_turn_left = false
		ship.want_turn_right = false
		ship.want_strafe_left = false
		ship.want_strafe_right = false
		ship.want_thrust = false
		ship.want_reverse_thrust = false
		ship.want_boost = false
		ship.tick_drive(delta)
		return

	if _begin_approach():
		_fly_approach(delta)
		return
	read_stick(ship)
	ship.tick_drive(delta)

	if has_stick_input(ship) or ship.want_boost:
		ship.sleeping = false

	_update_particles()

	_update_camera_shake(delta)

	if not Input.is_action_pressed("action"):
		_action_armed = true
	_update_action()
	_update_reach()

static func read_stick(ship: Ship) -> void:
	ship.want_turn_left = _stick("turn_left")
	ship.want_turn_right = _stick("turn_right")
	ship.want_strafe_left = _stick("strafe_left")
	ship.want_strafe_right = _stick("strafe_right")
	ship.want_boost = _stick("boost")
	ship.want_thrust = _stick("thrust")
	ship.want_reverse_thrust = _stick("reverse_thrust")

static func _stick(action: StringName) -> bool:
	return Input.is_action_pressed(action) and ControlLock.allows(action)

static func has_stick_input(ship: Ship) -> bool:
	return ship.want_turn_left or ship.want_turn_right or ship.want_strafe_left \
		or ship.want_strafe_right or ship.want_thrust or ship.want_reverse_thrust

static func strafe_axis(ship: Ship) -> float:
	return (1.0 if ship.want_strafe_right else 0.0) - (1.0 if ship.want_strafe_left else 0.0)

var _left_velocity := Vector2.ZERO
var _left_spin := 0.0

func integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if not is_ship_valid():
		return
	_settle_wall_turn(state)
	_integrate(state)
	_left_velocity = state.linear_velocity + _boost_dv
	_left_spin = state.angular_velocity
	_boost_dv = Vector2.ZERO

func _settle_wall_turn(state: PhysicsDirectBodyState2D) -> void:
	if absf(_left_spin) < 0.01:
		return
	var normals: Array[Vector2] = []
	for i in state.get_contact_count():
		var collider := state.get_contact_collider_object(i)
		if collider != null and collider != ship and not collider is RigidBody2D:
			normals.append(state.get_contact_local_normal(i))
	if not normals.is_empty():
		state.linear_velocity = wall_turn_velocity(state.linear_velocity, _left_velocity, normals)

static func wall_turn_velocity(solved: Vector2, before: Vector2, normals: Array[Vector2]) -> Vector2:
	var v := solved
	for n in normals:
		var leaving := maxf(before.dot(n), 0.0)
		var out := v.dot(n)
		if out > leaving:
			v -= n * (out - leaving)
	return v.limit_length(before.length())

func _integrate(state: PhysicsDirectBodyState2D) -> void:
	if state.get_contact_count() > 0:
		for i in state.get_contact_count():
			var collider := state.get_contact_collider_object(i)
			var collision_normal = state.get_contact_local_normal(i)

			if collider == null or collider == ship:
				continue
			if not collider is RigidBody2D:
				continue
			var on_load := ship.is_freight_shape(state.get_contact_local_shape(i))

			var ship_speed = state.get_contact_local_velocity_at_position(i)
			if not on_load and collider is Planet and _ground_contact(state, collider, ship_speed):
				break

			var collider_speed: Vector2 = collider.linear_velocity if collider is RigidBody2D else Vector2.ZERO
			if collider is PieceBody:
				collider_speed = (collider as PieceBody).velocity_before_step
			var relative_velocity = ship_speed - collider_speed
			var speed_along_normal = relative_velocity.dot(collision_normal)
			var impact_speed: int = abs(speed_along_normal)

			if on_load:
				ship.knock_load(impact_speed)
			if on_load and impact_speed > FREIGHT_KNOCK_SPEED and not ship.stack.is_empty() and not _shedding:
				_shedding = true
				_shed_front.call_deferred()
			var damage := knock_damage(collider, impact_speed, ship.damage_threshold,
				ship.crash_damage_multiplier, on_load)
			if damage > 0.0:
				ship.take_damage(damage, knock_can_kill(collider, on_load))
				if collider is PieceBody or on_load:
					continue
				break

	if _approach_playing():
		_approach.brake(state.step)
		state.linear_velocity = state.linear_velocity.limit_length(_approach.speed_limit())
		state.angular_velocity = 0.0
		return

	var turn := 0.0
	if ship.want_turn_left:
		turn = -1.0
	elif ship.want_turn_right:
		turn = 1.0
	if has_stick_input(ship):
		ship.drift_spin = 0.0
	if ship.drift_spin != 0.0:
		state.angular_velocity = ship.drift_spin
	else:
		state.angular_velocity = turned_spin(state.angular_velocity, turn, ship.turn_speed, ship.turn_ratio(), state.step)

	if ship.want_thrust:
		_apply_thrust(state, Vector2.RIGHT)

	if ship.want_reverse_thrust:
		_apply_thrust(state, Vector2.LEFT)

	var strafe := strafe_axis(ship)
	if strafe != 0.0:
		var side := Vector2(0.0, strafe).rotated(ship.rotation) * ship.effective_thrust() * STRAFE_POWER * ship.overload()
		state.linear_velocity = cruise_velocity(state.linear_velocity, side * state.inverse_mass * state.step, ship.cruise_cap())

	if _coupled and is_instance_valid(_coupled):
		_hold_coupled(state)
	elif _magnet_target and is_instance_valid(_magnet_target) and _magnet_target.draws_ship_in():
		_draw_onto_lug(state, _magnet_target)

static func knock_threshold(collider: Object, ship_threshold: float) -> float:
	if collider is Freight:
		return maxf(ship_threshold, Freight.KNOCK_DAMAGE_SPEED)
	if collider is PieceBody:
		return maxf(ship_threshold, PieceBody.KNOCK_DAMAGE_SPEED)
	return ship_threshold

static func knock_damage(collider: Object, impact_speed: float, ship_threshold: float,
		multiplier: float, on_load := false) -> float:
	var threshold := knock_threshold(collider, ship_threshold)
	if impact_speed <= threshold:
		return 0.0
	if on_load and impact_speed <= FREIGHT_KNOCK_SPEED:
		return 0.0
	var damage := (impact_speed - threshold) * multiplier * knock_damage_scale(collider)
	return damage * FREIGHT_KNOCK_SCALE if on_load else damage

static func knock_can_kill(collider: Object, on_load: bool) -> bool:
	return not on_load and not collider is PieceBody

static func knock_damage_scale(collider: Object) -> float:
	if collider is PieceBody:
		return PieceBody.KNOCK_DAMAGE_SCALE
	return 1.0

static func turned_spin(spin: float, turn: float, turn_speed: float, ratio: float, dt: float) -> float:
	var target := turn * turn_speed * ratio
	if ratio >= 1.0:
		return target
	var wind_up := 2.0 * TURN_LAG * (1.0 - ratio)
	return move_toward(spin, target, turn_speed * ratio / wind_up * dt)

var _boost_dv := Vector2.ZERO

func _apply_thrust(state: PhysicsDirectBodyState2D, local_direction: Vector2) -> void:
	var force := local_direction.rotated(ship.rotation) * ship.effective_thrust() * ship.overload()
	if ship.drive.try_burn(state.step):
		state.apply_central_force(force * ship.boost_power_multiplier)
		_boost_dv += force * ship.boost_power_multiplier * state.inverse_mass * state.step
		return
	var dv := force * state.inverse_mass * state.step
	state.linear_velocity = cruise_velocity(state.linear_velocity, dv, ship.cruise_cap())

static func cruise_velocity(velocity: Vector2, dv: Vector2, cap: float) -> Vector2:
	var next := velocity + dv
	var limit := maxf(cap, velocity.length())
	if next.length() <= limit:
		return next
	return next.normalized() * limit

func _boosting() -> bool:
	return ship.drive.is_lit()

func _ground_contact(state: PhysicsDirectBodyState2D, planet: Planet, contact_velocity: Vector2) -> bool:
	var ore := Touchdown.ore_under(planet, state.transform.origin)
	if not ore:
		return false
	if _ground_grace > 0.0:
		return true
	if _touchdown_pending:
		return true
	var up := planet.global_position.direction_to(state.transform.origin)
	var rel := contact_velocity - planet.linear_velocity
	match Touchdown.judge(rel, state.transform.get_rotation(), up):
		Touchdown.Result.LAND:
			_touchdown_pending = true
			ship.set_meta("pending_ore", ore)
			ship.state_machine.change_state.call_deferred("PlanetLandedState")
		Touchdown.Result.HARD:
			ship.take_damage(Touchdown.hard_damage(rel.length(), ship.crash_damage_multiplier))
			state.linear_velocity = Touchdown.bounce_velocity(rel, up, planet.linear_velocity)
			Sfx.play(&"hard_land")
			EventBus.action_message_changed.emit(Loc.t(&"PROMPT_TOO_FAST_TO_LAND"))
	return true

var _burn_was_lit := false
var _burn_was_dry := false

func _sound_engines() -> void:
	var thrusting := (ship.want_thrust or ship.want_reverse_thrust) and not ship.power.is_cut()
	var lit := thrusting and _boosting()
	var dry := thrusting and ship.want_boost and ship.drive.fitted and ship.drive.fuel <= 0.0
	if thrusting:
		var ceiling := ship.effective_thrust() / ship.thrust_power if ship.thrust_power > 0.0 else 1.0
		Sfx.hold(&"thrust", clampf(inverse_lerp(Cell.FLOOR, 1.0, ceiling), 0.0, 1.0))
	if lit:
		Sfx.hold(&"boost", ship.drive.fuel / ship.drive.max_fuel if ship.drive.max_fuel > 0.0 else 0.0)
		if not _burn_was_lit:
			Sfx.play(&"burn_ignite")
	if dry and not _burn_was_dry:
		Sfx.play(&"burn_dry")
	_burn_was_lit = lit
	_burn_was_dry = dry
	if ship.want_turn_left or ship.want_turn_right:
		Sfx.hold(&"jets")
	if strafe_axis(ship) != 0.0:
		Sfx.hold(&"strafe")

func _update_particles() -> void:
	if not is_ship_valid():
		return
	_sound_engines()
	if not ship.thruster_particles or not ship.boost_particles:
		return

	var is_thrusting = (ship.want_thrust or ship.want_reverse_thrust) and not ship.power.is_cut()

	if is_thrusting:
		var material_normal = ship.thruster_particles.process_material as ParticleProcessMaterial
		var material_boost = ship.boost_particles.process_material as ParticleProcessMaterial

		if material_normal and material_boost:
			var local_direction = Vector2.LEFT if ship.want_thrust else Vector2.RIGHT
			var dir_vec3 = Vector3(local_direction.x, local_direction.y, 0)
			material_normal.direction = dir_vec3
			material_boost.direction = dir_vec3

		if _boosting():
			ship.thruster_particles.emitting = false
			ship.boost_particles.emitting = true
		else:
			ship.thruster_particles.emitting = true
			ship.boost_particles.emitting = false
	else:
		ship.thruster_particles.emitting = false
		ship.boost_particles.emitting = false

	if ship.side_thruster_particles:
		var is_turning = ship.want_turn_left or ship.want_turn_right
		var strafe := strafe_axis(ship)
		ship.side_thruster_particles.emitting = is_turning or strafe != 0.0

		if strafe != 0.0:
			var strafe_material = ship.side_thruster_particles.process_material as ParticleProcessMaterial
			if strafe_material:
				ship.side_thruster_particles.position = Vector2(0, -7 * strafe)
				strafe_material.direction = Vector3(0, -strafe, 0)
		elif is_turning:
			var material = ship.side_thruster_particles.process_material as ParticleProcessMaterial
			if material:
				if ship.want_turn_left:
					ship.side_thruster_particles.position = Vector2(0, -7)
					material.direction = Vector3(0, 1, 0)
				elif ship.want_turn_right:
					ship.side_thruster_particles.position = Vector2(0, 7)
					material.direction = Vector3(0, -1, 0)

func _update_camera_shake(dt: float) -> void:
	if not is_ship_valid() or not ship.camera:
		return

	var shake_offset = Vector2.ZERO

	if ship.damage_shake_time > 0.0:
		ship.damage_shake_time -= dt
		ship.damage_shake_time = max(0.0, ship.damage_shake_time)

		var shake_duration = ship.damage_shake_duration
		if ship.damage_shake_current_intensity >= ship.explosion_shake_intensity * 0.9:
			shake_duration = ship.explosion_shake_duration
		var damage_shake_progress = ship.damage_shake_time / shake_duration
		var current_damage_intensity = ship.damage_shake_current_intensity * damage_shake_progress

		var damage_shake_phase = (shake_duration - ship.damage_shake_time) * 30.0
		shake_offset += Vector2(
			sin(damage_shake_phase * 2.1) * current_damage_intensity,
			cos(damage_shake_phase * 1.9) * current_damage_intensity
		)

	shake_offset += ship.tick_camera_kick(dt)

	shake_offset += ship.regulator.shake()

	if _boosting() and ship.want_thrust:
		ship.camera_shake_time += dt * ship.camera_shake_speed
		shake_offset += Vector2(
			sin(ship.camera_shake_time * 1.3) * ship.camera_shake_intensity,
			cos(ship.camera_shake_time * 1.7) * ship.camera_shake_intensity
		)
	else:
		ship.camera_shake_time = 0.0

	shake_offset *= Settings.share(&"shake")

	if shake_offset != Vector2.ZERO:
		ship.camera.offset = ship.camera_base_offset + shake_offset
	elif ship.camera.offset != ship.camera_base_offset:
		ship.camera.offset = ship.camera.offset.lerp(ship.camera_base_offset, dt * 5.0)

var _nearby_dockable: Node2D = null

func _update_action() -> void:
	_check_dockable_proximity()
	_update_magnet()
	if _magnet_target == null:
		_attempt_dock()

var _magnet_target: Freight = null
var _tugged := false
var _coupled: Freight = null
var _magnet_locked := false
var _was_holding := false
var _couple_base := Vector2.ZERO
var _latched := false
const COUPLE_GAIN := 9.0

var _shedding := false

func _shed_front() -> void:
	_shedding = false
	if is_ship_valid():
		ship.shed_front()

func disarm_action() -> void:
	_action_armed = false

func _update_magnet() -> void:
	var holding := _action_armed and Input.is_action_pressed("action") \
		and (clamp_claims_action() or not EventBus.is_harvest_available()) and ControlLock.allows(ControlLock.CLAMP)
	var fresh_press := holding and not _was_holding
	_was_holding = holding
	if not holding:
		_tugged = false
	if _coupled:
		if not is_instance_valid(_coupled) or not _coupled.is_buried():
			_decouple()
		elif fresh_press and not _tugged:
			_decouple()
			_tugged = true
		return
	if _magnet_target and not is_instance_valid(_magnet_target):
		_magnet_target = null
	if _seating:
		return
	var nose := ship.to_global(Ship.NOSE)
	if _magnet_target and (not (holding or _magnet_locked) or not Freight.in_reach(nose, _magnet_target.lug_global(), Freight.MAGNET_HOLD_RANGE)):
		_drop_magnet()
	if _magnet_target == null:
		var near := freight_in_reach()
		if near == null:
			return
		if not holding:
			return
		if near.is_buried():
			if not _tugged:
				_couple(near)
			return
		_magnet_target = near
		_snag.reset()
		near.add_collision_exception_with(ship)
	Sfx.hold(&"magnet", 1.0 - clampf(nose.distance_to(_magnet_target.lug_global()) / Freight.MAGNET_RANGE, 0.0, 1.0))
	if _magnet_target.draws_ship_in():
		return
	var pose := ship.global_transform * Freight.clamped_pose(_magnet_target.lug_position, _magnet_target.lug_facing, Ship.NOSE)
	if snagged(_magnet_target, pose):
		_drop_magnet()
		return
	if _magnet_target.magnet_step(pose, ship.linear_velocity):
		var f := _magnet_target
		_magnet_target = null
		_magnet_locked = false
		ship.carry(f)

func snagged(f: Freight, pose: Transform2D) -> bool:
	var short := f.magnet_shortfall(pose)
	if not _snag.stuck(short.x, short.y, get_physics_process_delta_time()):
		return false
	_action_armed = false
	return true

static func ship_pose_on(f: Freight) -> Transform2D:
	return f.global_transform * Freight.clamped_pose(f.lug_position, f.lug_facing, Ship.NOSE).affine_inverse()

func _draw_onto_lug(state: PhysicsDirectBodyState2D, f: Freight) -> void:
	var pose := ship_pose_on(f)
	var gap := pose.origin - state.transform.origin
	var turn := angle_difference(state.transform.get_rotation(), pose.get_rotation())
	if Freight.is_seated(gap, turn):
		state.transform = pose
		state.linear_velocity = Vector2.ZERO
		state.angular_velocity = 0.0
		_magnet_target = null
		_magnet_locked = false
		_seating = f
		_seat_on.call_deferred(f)
		return
	var pull := Freight.magnet_motion(gap, turn)
	state.linear_velocity = pull[0]
	state.angular_velocity = pull[1]

var _seating: Freight = null

func _seat_on(f: Freight) -> void:
	_seating = null
	if is_ship_valid() and is_instance_valid(f) and f.is_loose():
		if ship.is_aboard() != f.draws_ship_in():
			return
		ship.carry(f)
		_action_armed = false

func magnet_progress() -> float:
	if _magnet_target == null or not is_instance_valid(_magnet_target):
		return 0.0
	var gap := ship.to_global(Ship.NOSE).distance_to(_magnet_target.lug_global())
	return clampf(1.0 - gap / Freight.MAGNET_RANGE, 0.0, 1.0)

func allows_sonar() -> bool:
	return _coupled == null and _magnet_target == null and not _tugged and not _approach_playing() \
			and not EventBus.is_harvest_available()

func _couple(f: Freight) -> void:
	_tugged = true
	_coupled = f
	_latched = false
	_couple_base = f.lodged_offset
	f.add_collision_exception_with(ship)

func _decouple() -> void:
	var f := _coupled
	_coupled = null
	if is_instance_valid(f):
		f.strain(0.0)
	if is_instance_valid(f) and _latched:
		ship.release_fx(f)
	_latched = false
	if is_instance_valid(f):
		ship.get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if is_instance_valid(f) and is_instance_valid(ship):
				f.remove_collision_exception_with(ship))

static func pull_force(heading: Vector2, push: float, outward: Vector2, boost := 1.0) -> float:
	return maxf((heading * push).dot(outward), 0.0) * boost

func _hold_coupled(state: PhysicsDirectBodyState2D) -> void:
	var f := _coupled
	var planet := f.lodged_in as RigidBody2D
	if planet == null:
		return
	var outward := (f.ground_point() - planet.global_position).normalized()
	var heading := Vector2.RIGHT.rotated(ship.rotation)
	var push := (1.0 if ship.want_thrust else 0.0) - (1.0 if ship.want_reverse_thrust else 0.0)
	var force := pull_force(heading, push, outward, ship.boost_power_multiplier if _boosting() else 1.0) if _latched else 0.0
	var free := f.pull(force, state.step)
	f.strain(f.strain_of(force), state.step, ship)
	var face := (-f.lug_facing_global()).angle()
	var nose := ship.to_global(Ship.NOSE)
	var gap := f.lug_global() - nose
	var turn := angle_difference(ship.rotation, face)
	if not _latched:
		state.linear_velocity = planet.linear_velocity + (gap * COUPLE_GAIN * 1.5).limit_length(Freight.MAGNET_SPEED)
		state.angular_velocity = clampf(turn * Freight.MAGNET_GAIN, -Freight.MAGNET_SPIN, Freight.MAGNET_SPIN)
		if Freight.is_seated(gap, turn):
			_latched = true
			_latch_fx.call_deferred(f)
		return
	state.linear_velocity = planet.linear_velocity + gap / maxf(state.step, 0.0001) * 0.5
	state.angular_velocity = turn / maxf(state.step, 0.0001) * 0.5
	if free:
		_tear_free.call_deferred()

func _latch_fx(f: Freight) -> void:
	if is_instance_valid(f) and f == _coupled:
		ship.clamp_fx(f, false)

func _tear_free() -> void:
	var f := _coupled
	if f == null or not is_instance_valid(f):
		return
	_coupled = null
	_latched = false
	ship.release_fx(f)
	ClampFX.burst(ship.get_parent(), f.lug_global(), ship.linear_velocity, 1.6, 2.0)
	f.break_free(ship)
	_magnet_target = f
	_snag.reset()
	_magnet_locked = true

func _drop_magnet() -> void:
	var f := _magnet_target
	_magnet_target = null
	_magnet_locked = false
	if not is_instance_valid(f):
		return
	f.end_slip()
	if not f.draws_ship_in():
		f.linear_velocity = ship.linear_velocity
		f.angular_velocity = 0.0
	ship.get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if is_instance_valid(f) and is_instance_valid(ship):
			f.remove_collision_exception_with(ship))

func freight_in_reach() -> Freight:
	var nose := ship.to_global(Ship.NOSE)
	var best: Freight = null
	var best_d := INF
	for node in _magnet_candidates():
		var f := node as Freight
		if f == null or not f.is_loose():
			continue
		if f != _magnet_target:
			f.offer_lug(nose)
		var d := nose.distance_to(f.lug_global())
		if d <= Freight.MAGNET_RANGE and d < best_d:
			best = f
			best_d = d
	return best

func clamp_claims_action() -> bool:
	return is_instance_valid(_reach) or is_instance_valid(_magnet_target) or is_instance_valid(_coupled)

func _magnet_candidates() -> Array[Node]:
	return ship.get_tree().get_nodes_in_group("freight")

func _update_reach() -> void:
	var f: Freight = null
	if _magnet_target == null and _coupled == null and ControlLock.allows(ControlLock.CLAMP):
		f = freight_in_reach()
	_show_reach(f)

func _show_reach(f: Freight) -> void:
	if f == _reach:
		return
	if is_instance_valid(_reach):
		_reach.reach_lit = false
	_reach = f
	if f:
		f.reach_lit = true

func exit() -> void:
	_end_approach()
	_show_reach(null)
	if _magnet_target:
		_drop_magnet()
	if _coupled:
		_decouple()
	super.exit()


func _can_approach() -> bool:
	if _coupled != null or _magnet_target != null:
		return false
	var reveal := ship.get_tree().get_first_node_in_group("discovery_reveal")
	return reveal == null or not reveal.call("is_revealing")

func _approach_playing() -> bool:
	return is_instance_valid(_approach) and _approach.is_playing()

func _begin_approach() -> bool:
	if not _can_approach() or ship.camera == null:
		return false
	var d := DerelictApproach.due(ship.get_tree(), ship.global_position, ship.linear_velocity)
	if d == null:
		return false
	ship.drift_spin = 0.0
	ship.hold_ping_until_released()
	_show_reach(null)
	_approach = DerelictApproach.new()
	_approach.name = "DerelictApproach"
	ship.add_child(_approach)
	_approach.finished.connect(_approach.queue_free)
	_approach.start(ship.camera, d, ship.linear_velocity.length(), ship.camera_base_offset)
	return true

func _fly_approach(delta: float) -> void:
	_action_armed = false
	ship.hold_ping_until_released()
	ship.want_turn_left = false
	ship.want_turn_right = false
	ship.want_strafe_left = false
	ship.want_strafe_right = false
	ship.want_boost = false
	var ahead := ship.global_transform.x.dot(ship.linear_velocity) >= 0.0
	ship.want_reverse_thrust = _approach.is_braking() and ahead
	ship.want_thrust = _approach.is_braking() and not ahead
	ship.tick_drive(delta)
	_update_particles()

func _end_approach() -> void:
	if is_instance_valid(_approach):
		_approach.stop()
	_approach = null

func _check_dockable_proximity() -> void:
	if not is_ship_valid():
		_nearby_dockable = null
		EventBus.action_message_changed.emit("")
		return

	var current_time = Time.get_ticks_msec() / 1000.0
	var in_cooldown = (current_time - _state_enter_time) < DOCK_MESSAGE_COOLDOWN

	_nearby_dockable = Dockable.nearest(ship.get_tree(), ship.global_position)
	# Found by group: naming its class closes a cycle.
	var boot_log := ship.get_tree().get_first_node_in_group(&"boot_log")
	if _nearby_dockable and boot_log and boot_log.call("is_owed"):
		_nearby_dockable = null

	if _nearby_dockable and _lined_up_with(_nearby_dockable) and not in_cooldown:
		if not EventBus.is_harvest_available():
			EventBus.action_message_changed.emit(EventBus.action_prompt(Loc.t(&"COMMON_DOCK")))
	else:
		if not EventBus.is_harvest_available():
			EventBus.action_message_changed.emit("")

func _lined_up_with(dockable: Node2D) -> bool:
	return Dockable.approach_ok(dockable, ship.rotation, ship.linear_velocity, deg_to_rad(ALIGNMENT_ANGLE_THRESHOLD_DEGREES))

func _attempt_dock() -> void:
	if not is_ship_valid() or not Dockable.is_dockable(_nearby_dockable):
		return

	var current_time = Time.get_ticks_msec() / 1000.0
	if (current_time - _state_enter_time) < DOCK_MESSAGE_COOLDOWN:
		return

	if not Input.is_action_just_pressed("action"):
		return

	if ship.global_position.distance_to(_nearby_dockable.get_dock_position()) > _nearby_dockable.get_dock_distance():
		return
	if not _lined_up_with(_nearby_dockable):
		return

	ship.dock_at(_nearby_dockable)

func _is_ui_blocking_input() -> bool:
	if not ship or not is_instance_valid(ship):
		return false
	return ui_blocks_input(ship.get_tree())

static func ui_blocks_input(tree: SceneTree) -> bool:
	if not tree:
		return false

	var system_map = tree.get_first_node_in_group("system_map") as SystemMap
	if system_map and system_map.visible:
		return true

	var spaceport_dialogue = tree.get_first_node_in_group("spaceport_dialogue") as SpacePortDialogue
	if spaceport_dialogue and spaceport_dialogue.is_open():
		return true

	var start_menu = tree.get_first_node_in_group("start_menu") as StartMenu
	if start_menu and start_menu.visible:
		return true

	var pause_menu = tree.get_first_node_in_group("pause_menu") as PauseMenu
	if pause_menu and pause_menu.visible:
		return true

	var log_ui = tree.get_first_node_in_group("log_ui") as LogUI
	if log_ui and log_ui.visible:
		return true

	# Typed as CanvasItem to avoid a class_name cycle through DerelictTerminal.
	var derelict_terminal := tree.get_first_node_in_group("derelict_terminal") as CanvasItem
	if derelict_terminal and derelict_terminal.visible:
		return true

	return false
