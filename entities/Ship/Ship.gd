extends RigidBody2D
class_name Ship

signal tow_called

@export var thrust_power: float = 262.5
@export var turn_speed: float = 5
@export var fuel_consumption_rate: float = 5.0
@export var boost_power_multiplier: float = 2.667
@export var boost_fuel_multiplier: float = 3.0
@export var cruise_speed: float = 300.0

@export var crash_damage_multiplier: float = 0.5
@export var damage_threshold: float = 50.0

@export var base_mass: float = 1.0

const FATAL_DAMAGE := 100.0
const REPAIR_SECONDS_PER_POINT := 6.0
const DAMAGE_COOLDOWN := 0.1

const NOSE := Vector2(10, 0)
const FREIGHT_TURN_EXPONENT := 0.5

var freight: Freight = null
var _freight_collider: CollisionPolygon2D = null
var stack: Array[Freight] = []
var _stack_colliders: Array[CollisionPolygon2D] = []
const STACK_EASY := 5
const OVERLOAD_BITE := 1.2
var _turn_ratio := 1.0
var _fitted := PackedStringArray()
var aft_overhang := 0.0
const THRUSTER_AT := Vector2(-14, 0)
const BOOST_AT := Vector2(-10, 0)

var want_turn_left := false
var want_turn_right := false
var want_thrust := false
var want_reverse_thrust := false
var want_strafe_left := false
var want_strafe_right := false
var drift_spin := 0.0
var want_boost := false
var gs: GameState = null
var _last_hit_time := -INF
var drive := Drive.new()
var regulator := Regulator.new()
var _towing := false
var dev_invulnerable := false
var power := PowerFail.new()
var low_fuel_effect: LowFuelEffect = null
var sonar: SonarPulse = null
var resonance: Resonance = null
var _sonar_blocked := false

var landing_lock_distance: float = 5.0

@onready var state_machine: StateMachine = $"StateMachine"
@onready var harvest_cone: HarvestCone = $"HarvestCone"

@onready var thruster_particles: GPUParticles2D = $"ThrusterParticles"
@onready var boost_particles: GPUParticles2D = $"BoostParticles"
@onready var side_thruster_particles: GPUParticles2D = $"SideThrusterParticles"
@onready var ship_polygon: Node2D = $"Body"
@onready var camera: ShipCamera = $"Camera2D"

@export var camera_shake_intensity: float = 1.2
@export var camera_shake_speed: float = 25.0
@export var damage_shake_intensity: float = 2.0
@export var damage_shake_duration: float = 0.3
const DAMAGE_REFERENCE := 20.0
@export var explosion_shake_intensity: float = 5.0
@export var explosion_shake_duration: float = 1.0
@export var harvest_shake_intensity: float = 1.5
@export var harvest_shake_duration: float = 0.5
@export var harvest_lockon_shake_intensity: float = 0.8
@export var harvest_lockon_shake_duration: float = 0.3
const CLAMP_SHAKE_INTENSITY := 1.5
const PIN := Vector2(-4.0, 5.0)
const PIN_SHAKE := 4.0
const CLAMP_SHAKE_DURATION := 0.3
const CLAMP_BURST := 1.7
const CLAMP_DENSITY := 2.5
const RELEASE_DENSITY := 2.0
const CLAMP_RING_ALPHA := 0.4
const CLAMP_HITSTOP := 0.04
const RELEASE_SHAKE_INTENSITY := 1.0
const RELEASE_SHAKE_DURATION := 0.25
const RELEASE_BURST := 1.3
const RELEASE_DRIFT := 6.0

var camera_shake_time: float = 0.0
var _camera_kick := Vector2.ZERO
var _camera_kick_v := Vector2.ZERO
const CAMERA_KICK_SPRING := 420.0
const CAMERA_KICK_DAMPING := 26.0
var damage_shake_time: float = 0.0
var damage_shake_current_intensity: float = 0.0
var camera_base_offset: Vector2 = Vector2.ZERO

var original_boost_direction: Vector3 = Vector3(-1, 0, 0)
var original_boost_spread: float = 20.0
var original_boost_velocity_min: float = 100.0
var original_boost_velocity_max: float = 250.0
var original_boost_scale_min: float = 5.0
var original_boost_scale_max: float = 10.0
var original_boost_color: Color = Color(Colors.CREAM_SOFT, 0.5568628)
var original_boost_amount: int = 100
var original_boost_lifetime: float = 1.5

func _ready() -> void:
	add_to_group("ship")
	add_to_group(Calendar.RIDER_GROUP)
	z_index = 2
	contact_monitor = true
	max_contacts_reported = 16
	PieceBody.let_bump(self)
	can_sleep = false
	gs = get_tree().get_first_node_in_group("game_state")

	_set_overhang()

	drive.burn_rate = fuel_consumption_rate * boost_fuel_multiplier
	drive.fuel = drive.max_fuel
	low_fuel_effect = LowFuelEffect.new()
	low_fuel_effect.name = "LowFuelEffect"
	add_child(low_fuel_effect)

	sonar = SonarPulse.new()
	sonar.name = "SonarPulse"
	sonar.chimes_ready = true
	add_child(sonar)
	PingArm.fit(ship_polygon, sonar)
	resonance = Resonance.new()
	resonance.name = "Resonance"
	add_child(resonance)

	var planet_log := PlanetLog.new()
	planet_log.name = "PlanetLog"
	add_child(planet_log)

	base_mass = mass
	update_mass()
	show_gear()
	EventBus.gear_fitted.connect(_on_gear_fitted)
	regulator.knocked.connect(func() -> void: Sfx.play(&"pin_knock"))
	regulator.sheared.connect(_on_regulator_sheared)

	if camera:
		camera_base_offset = camera.offset

	if thruster_particles and thruster_particles.process_material:
		thruster_particles.process_material = thruster_particles.process_material.duplicate()
	if side_thruster_particles and side_thruster_particles.process_material:
		side_thruster_particles.process_material = side_thruster_particles.process_material.duplicate()
	if boost_particles and boost_particles.process_material:
		boost_particles.process_material = boost_particles.process_material.duplicate()
		var boost_material = boost_particles.process_material as ParticleProcessMaterial
		if boost_material:
			original_boost_direction = boost_material.direction
			original_boost_spread = boost_material.spread
			original_boost_velocity_min = boost_material.initial_velocity_min
			original_boost_velocity_max = boost_material.initial_velocity_max
			original_boost_scale_min = boost_material.scale_min
			original_boost_scale_max = boost_material.scale_max
			original_boost_color = boost_material.color
		original_boost_amount = boost_particles.amount
		original_boost_lifetime = boost_particles.lifetime
	if side_thruster_particles and side_thruster_particles.process_material:
		side_thruster_particles.process_material = side_thruster_particles.process_material.duplicate()
	_make_wake()

var _last_frame_usec := 0
var wake: ExhaustWake = null

func _process(_dt: float) -> void:
	# Wall clock: orbits ignore hitstop, so the ship must too.
	var now := Time.get_ticks_usec()
	var real_dt := (now - _last_frame_usec) / 1_000_000.0 if _last_frame_usec > 0 else 0.0
	_last_frame_usec = now
	if real_dt < 0.1 and not is_gone():
		var catch_up := HarvestJuice.hitstop_catch_up(linear_velocity, real_dt)
		if catch_up != Vector2.ZERO:
			global_position += catch_up

func kick_camera(speed: Vector2) -> void:
	_camera_kick_v += speed

func tick_camera_kick(dt: float) -> Vector2:
	_camera_kick_v -= (_camera_kick * CAMERA_KICK_SPRING + _camera_kick_v * CAMERA_KICK_DAMPING) * dt
	_camera_kick += _camera_kick_v * dt
	if _camera_kick.length() < 0.02 and _camera_kick_v.length() < 0.5:
		_camera_kick = Vector2.ZERO
		_camera_kick_v = Vector2.ZERO
	return _camera_kick

func _physics_process(dt: float) -> void:
	drive.fitted = has_boost()
	show_gear()
	if state_machine and state_machine.current_state:
		state_machine.current_state.physics_process(dt)
	if camera:
		camera.looking = _looking_out()
	if not _in_flight():
		drive.rest()
		regulator.reset()
	if not (gs and gs.cell.is_exhausted()):
		drive.recharge(dt)
	if gs and _drains_cell():
		gs.cell.drain(dt * gs.cell_drain_rate())
	_fail_power(dt)
	if sonar:
		sonar.flicker = is_exhausted()
		_drive_sonar()
		resonance.tick(dt, sonar.charging, Resonance.available_for(self))

func hold_ping_until_released() -> void:
	_sonar_blocked = true
	if sonar and sonar.charging:
		sonar.cancel()

func swallow_action() -> void:
	hold_ping_until_released()
	var flying := state_machine.current_state as FlyingState if state_machine else null
	if flying:
		flying.disarm_action()

func _drive_sonar() -> void:
	var down := Input.is_action_pressed("action")
	if not down:
		_sonar_blocked = false
	elif not wants_sonar():
		_sonar_blocked = true
	var marking := Resonance.available_for(self)
	if down and not _sonar_blocked:
		if sonar.charging or marking or not sonar.is_recharging():
			sonar.charging = true
		if sonar.charging:
			Sfx.hold(&"ping_charge", sonar_mod(sonar.held()))
	elif sonar.charging:
		if down or not (marking or sonar.is_charged()):
			sonar.cancel()
			Sfx.play(&"ping_cancel")
		else:
			var marks: Array[int] = []
			if marking:
				marks = resonance.release(sonar.held())
			Sfx.play(&"ping", sonar_mod(sonar.held()))
			sonar.fire(marks, not marking)
			if not marking and _drains_cell():
				_pay_ping()

static func sonar_mod(held: float) -> float:
	return clampf(held / (SonarPulse.CHARGE_TIME * 2.0), 0.0, 1.0)

func wants_sonar() -> bool:
	if not Input.is_action_pressed("action") or not ControlLock.allows(ControlLock.SWEEP):
		return false
	var state := state_machine.current_state as ShipState if state_machine else null
	if state == null or not state.allows_sonar():
		return false
	var flying := state_machine.states.get("FlyingState") as FlyingState
	return flying == null or not flying._is_ui_blocking_input()

func _looking_out() -> bool:
	var flying := (state_machine.current_state if state_machine else null) as FlyingState
	return flying != null and not is_aboard() and Input.is_action_pressed("look_out") \
		and not flying._is_ui_blocking_input()

func has_boost() -> bool:
	return owns_gear(Gear.BOOST)

func owns_gear(id: String) -> bool:
	return not is_instance_valid(gs) or Gear.owns(gs.progress, id)

func show_gear() -> void:
	for id in HullGear.WORN:
		HullGear.wear(self, id, owns_gear(id))
	HullGear.blink(self, Time.get_ticks_msec() / 1000.0)

func _on_gear_fitted(_id: String) -> void:
	show_gear()

func tick_drive(dt: float) -> void:
	if has_boost():
		regulator.reset()
	else:
		regulator.tick(dt, want_boost and not FlyingState.ui_blocks_input(get_tree()))
		if regulator.is_straining():
			Sfx.hold(&"pin_rattle", regulator.progress())
	drive.fitted = has_boost()
	drive.tick(dt, want_boost and (want_thrust or want_reverse_thrust))

func _on_regulator_sheared() -> void:
	if is_instance_valid(gs):
		Gear.grant(gs.progress, Gear.BOOST)
	var at := to_global(PIN)
	ClampFX.burst(get_parent(), at, linear_velocity, CLAMP_BURST, CLAMP_DENSITY)
	HarvestJuice.ring(get_parent(), at, Color(Colors.CREAM, CLAMP_RING_ALPHA), 60.0, linear_velocity)
	HarvestJuice.hitstop(get_tree(), CLAMP_HITSTOP)
	Sfx.play(&"pin_shear")
	damage_shake_time = damage_shake_duration
	damage_shake_current_intensity = PIN_SHAKE

func _in_flight() -> bool:
	var current := state_machine.current_state if state_machine else null
	return current is FlyingState or current is HarvestingState

func clamp_claims_action() -> bool:
	var flying := state_machine.current_state as FlyingState if state_machine else null
	return flying != null and flying.clamp_claims_action()

func _pay_ping() -> void:
	if gs:
		gs.cell.spend(Cell.PING_COST)

func _drains_cell() -> bool:
	if not _in_flight() or is_aboard():
		return false
	var main := get_tree().get_first_node_in_group("main")
	if main and main.has_method("is_playing") and not main.is_playing():
		return false
	var flying := state_machine.states.get("FlyingState") as FlyingState
	return flying == null or not flying._is_ui_blocking_input()

func _fail_power(dt: float) -> void:
	var seconds := gs.reserve_seconds() if gs and _drains_cell() else INF
	power.tick(dt, seconds, want_thrust or want_reverse_thrust, is_adrift())
	_show_power()

func _show_power() -> void:
	if ship_polygon:
		var l := power.hull_light()
		ship_polygon.modulate = Color(l, l, l)

func is_exhausted() -> bool:
	return gs != null and gs.cell.is_exhausted()

func effective_thrust() -> float:
	if power.is_cut():
		return 0.0
	return thrust_power * (gs.cell.aux_ceiling() if gs else 1.0)

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if state_machine and state_machine.current_state:
		state_machine.current_state.integrate_forces(state)


func take_damage(amount: float, can_kill := true) -> void:
	if is_gone() or dev_invulnerable or _towing or amount <= 0.0:
		return
	if not can_kill:
		amount = minf(amount, nonfatal_cap())
	var now := Time.get_ticks_msec() / 1000.0
	if amount < FATAL_DAMAGE and now - _last_hit_time < DAMAGE_COOLDOWN:
		return
	_last_hit_time = now
	if amount >= FATAL_DAMAGE:
		_on_damaged(amount)
		explode()
		return
	if gs:
		gs.cell.spend(amount * REPAIR_SECONDS_PER_POINT)
	_on_damaged(amount)

static func nonfatal_cap() -> float:
	return FATAL_DAMAGE - 1.0

func _on_damaged(amount: float) -> void:
	var severity := clampf(amount / DAMAGE_REFERENCE, 0.35, 1.0)
	if damage_shake_current_intensity < damage_shake_intensity * severity or damage_shake_time <= 0.0:
		damage_shake_time = damage_shake_duration
		damage_shake_current_intensity = damage_shake_intensity * severity
	Sfx.play(&"hit", clampf(amount / FATAL_DAMAGE, 0.0, 1.0))
	EventBus.ship_damaged.emit(amount, clampf(amount / FATAL_DAMAGE, 0.0, 1.0))

func explode() -> void:
	damage_shake_time = explosion_shake_duration
	damage_shake_current_intensity = explosion_shake_intensity

	if state_machine and state_machine.has_state("DestroyedState"):
		state_machine.change_state("DestroyedState")

func is_destroyed() -> bool:
	return state_machine and state_machine.current_state is DestroyedState

func is_gone() -> bool:
	return state_machine and (state_machine.current_state is DestroyedState or state_machine.current_state is ConsumedState)

func is_locked_to_planet() -> bool:
	return state_machine and state_machine.current_state is LandedState

func docked_port() -> Node2D:
	if not is_locked_to_planet():
		return null
	return (state_machine.current_state as LandedState).locked_dockable

func is_landed_on_planet() -> bool:
	return state_machine and state_machine.current_state is PlanetLandedState

func carried(by: Vector2) -> void:
	if wake:
		wake.carry(by)

func _make_wake() -> void:
	if thruster_particles == null:
		return
	wake = ExhaustWake.new()
	wake.name = "ExhaustWake"
	add_child(wake)
	move_child(wake, thruster_particles.get_index())
	wake.follow([thruster_particles, boost_particles, side_thruster_particles])

func reset_boost_particles() -> void:
	if not boost_particles or not boost_particles.process_material:
		return

	var boost_material = boost_particles.process_material as ParticleProcessMaterial
	if boost_material:
		boost_material.direction = original_boost_direction
		boost_material.spread = original_boost_spread
		boost_material.initial_velocity_min = original_boost_velocity_min
		boost_material.initial_velocity_max = original_boost_velocity_max
		boost_material.scale_min = original_boost_scale_min
		boost_material.scale_max = original_boost_scale_max
		boost_material.color = original_boost_color

	boost_particles.amount = original_boost_amount
	boost_particles.lifetime = original_boost_lifetime
	boost_particles.one_shot = false
	boost_particles.emitting = false
	boost_particles.position = BOOST_AT - Vector2(aft_overhang, 0)

func update_mass() -> void:
	_prune_stack()
	_apply_mass(base_mass)

func _prune_stack() -> void:
	for i in range(stack.size() - 1, -1, -1):
		if not is_instance_valid(stack[i]):
			stack.remove_at(i)
			var collider: CollisionPolygon2D = _stack_colliders[i]
			_stack_colliders.remove_at(i)
			if is_instance_valid(collider):
				remove_child(collider)
				collider.queue_free()

func _apply_mass(own_mass: float) -> void:
	if not is_carrying() and _fitted.is_empty():
		mass = own_mass
		center_of_mass = Vector2.ZERO
		inertia = 0.0
		_turn_ratio = 1.0
		return
	var c := _combined(own_mass, _fitted, is_carrying())
	mass = c["mass"]
	center_of_mass = c["com"]
	inertia = c["inertia"]
	_turn_ratio = turn_ratio_for(c["own_inertia"], c["inertia"]) * overload()

func _combined(own_mass: float, ids: PackedStringArray, laden: bool) -> Dictionary:
	var hull := _hull_outline()
	var own_i := Freight.box_inertia(hull, own_mass)
	var total := own_mass
	var moment := Vector2.ZERO
	var i := own_i
	var pieces: Array = []
	for id in ids:
		pieces.append([Components.fitted_outline(id), Components.fitted_mass(id)])
	if laden:
		pieces.append([freight.transform * freight.outline, freight.mass])
		for f in stack:
			if is_instance_valid(f):
				pieces.append([f.transform * f.outline, f.mass])
	for piece in pieces:
		var outline: PackedVector2Array = piece[0]
		var m: float = piece[1]
		if outline.is_empty() or m <= 0.0:
			continue
		total += m
		moment += Freight.bounds(outline).get_center() * m
		i += Freight.box_inertia(outline, m)
	var com := moment / total
	return {"mass": total, "com": com, "inertia": i - total * com.length_squared(), "own_inertia": own_i}

func handling(ids: PackedStringArray = _fitted) -> float:
	var c := _combined(base_mass, ids, false)
	return turn_ratio_for(c["own_inertia"], c["inertia"]) * base_mass / c["mass"]

static func turn_ratio_for(own_inertia: float, combined_inertia: float) -> float:
	if combined_inertia <= own_inertia or combined_inertia <= 0.0:
		return 1.0
	return pow(own_inertia / combined_inertia, FREIGHT_TURN_EXPONENT)

func turn_ratio() -> float:
	return _turn_ratio

func is_carrying() -> bool:
	return freight != null and is_instance_valid(freight)

func load_count() -> int:
	return (1 if is_carrying() else 0) + stack.size()

func overload() -> float:
	return overload_for(load_count())

static func overload_for(count: int) -> float:
	var over := maxi(count - STACK_EASY, 0)
	return 1.0 / (1.0 + OVERLOAD_BITE * over * over)

func cruise_cap() -> float:
	return cruise_speed * sqrt(overload())

static func stackable(f: Freight) -> bool:
	return f != null and is_instance_valid(f) and f.stacks()

func can_stack() -> bool:
	_prune_stack()
	return is_carrying() and not is_aboard() and stackable(freight)

func stack_front() -> Vector2:
	var outer: Freight = stack.back() if not stack.is_empty() else freight
	if outer == null or not is_instance_valid(outer):
		return NOSE
	return outer.transform * outer.front_lug()

func stack_pose(f: Freight) -> Transform2D:
	return Freight.clamped_pose(f.lug_position, f.lug_facing, stack_front())

func stack_on(f: Freight, quiet := false) -> bool:
	if not can_stack() or not stackable(f) or f in stack or f == freight:
		return false
	var own_mass := mass
	var shared := (linear_velocity * own_mass + f.linear_velocity * f.mass) / (own_mass + f.mass)
	var pose := stack_pose(f)
	stack.append(f)
	f.handled = true
	f.process_mode = Node.PROCESS_MODE_DISABLED
	f.reparent(self, false)
	f.transform = pose
	var collider := CollisionPolygon2D.new()
	collider.name = "StackCollision%d" % stack.size()
	collider.polygon = f.outline
	collider.transform = pose
	add_child(collider)
	_stack_colliders.append(collider)
	update_mass()
	linear_velocity = shared
	if not quiet:
		clamp_fx(f)
	return true

const LOAD_KNOCK_SPEED := 180.0

func knock_load(speed: float) -> void:
	if speed > LOAD_KNOCK_SPEED and is_carrying():
		freight.knocked.call_deferred(linear_velocity)

func shed_front() -> Freight:
	if stack.is_empty():
		return null
	var f := _unstack_last()
	if f:
		release_fx(f)
	return f

func let_go_all() -> Array[Freight]:
	var out: Array[Freight] = []
	if not is_carrying():
		return out
	for i in range(stack.size() - 1, -1, -1):
		if is_instance_valid(stack[i]):
			out.append(stack[i])
	var f := let_go()
	if f:
		out.append(f)
	return out


func carry(f: Freight, quiet := false) -> bool:
	if is_carrying() or f == null or not is_instance_valid(f) or state_machine == null:
		return false
	if is_aboard():
		_clamp_freight(f, quiet)
		return is_carrying()
	var carrying := state_machine.states.get("CarryingState") as CarryingState
	if carrying == null:
		return false
	carrying.stage(f, quiet)
	state_machine.change_state("CarryingState")
	return is_carrying()

func let_go() -> Freight:
	if not is_carrying():
		return null
	if is_aboard():
		return _release_freight()
	var f := freight
	state_machine.change_state("FlyingState")
	return f

func surrender_to_void() -> Freight:
	var f := _surrender_freight_to_void()
	if state_machine and state_machine.has_state("ConsumedState"):
		state_machine.change_state("ConsumedState")
	return f

func hand_over(holder: Node2D) -> Freight:
	if not is_carrying() or holder == null or is_aboard():
		return null
	var f := _hand_freight_to(holder)
	state_machine.change_state("FlyingState")
	return f

func discard_freight() -> void:
	_detach_freight()
	update_mass()
	if state_machine and state_machine.current_state is CarryingState:
		state_machine.change_state("FlyingState")

func dock_at(dockable: Node2D, instant := false) -> bool:
	if not Dockable.is_dockable(dockable) or state_machine == null:
		return false
	var docked := state_machine.states.get(Dockable.docked_state_for(dockable)) as DockingState
	if docked == null:
		return false
	docked.stage(dockable, instant)
	state_machine.change_state(docked.name)
	return true

var _day_anchor: Node2D = null
var _day_anchor_from := Vector2.ZERO

func hold_for_day() -> void:
	_day_anchor = null
	var state := state_machine.current_state if state_machine else null
	if state and state.has_method("day_anchor"):
		_day_anchor = state.day_anchor()
	if is_instance_valid(_day_anchor):
		_day_anchor_from = _day_anchor.global_position

func ride_day() -> void:
	var anchor := _day_anchor
	_day_anchor = null
	if not is_instance_valid(anchor):
		return
	var shift := anchor.global_position - _day_anchor_from
	if shift == Vector2.ZERO:
		return
	global_position += shift
	linear_velocity = Vector2.ZERO
	var state := state_machine.current_state if state_machine else null
	if state and state.has_method("carried_by_day"):
		state.carried_by_day(shift)


func _clamp_freight(f: Freight, quiet := false) -> void:
	drift_spin = 0.0
	if is_carrying() or f == null or not is_instance_valid(f):
		return
	var own_mass := mass
	var shared := (linear_velocity * own_mass + f.linear_velocity * f.mass) / (own_mass + f.mass)
	var pose := Freight.clamped_pose(f.lug_position, f.lug_facing, NOSE)
	freight = f
	f.handled = true
	f.process_mode = Node.PROCESS_MODE_DISABLED
	f.reparent(self, false)
	f.transform = pose
	_freight_collider = CollisionPolygon2D.new()
	_freight_collider.name = "FreightCollision"
	_freight_collider.polygon = f.outline
	_freight_collider.transform = pose
	add_child(_freight_collider)
	update_mass()
	linear_velocity = shared
	if not is_aboard():
		NavSystem.track(f.destination())
	if not quiet:
		clamp_fx(f)
	_restack(f)
	EventBus.freight_clamped.emit(f)

func _restack(f: Freight) -> void:
	if not f.has_meta(Freight.STACK_META):
		return
	var kept: Array = f.get_meta(Freight.STACK_META)
	f.remove_meta(Freight.STACK_META)
	for piece in kept:
		if piece is Freight and is_instance_valid(piece):
			(piece as Freight).process_mode = Node.PROCESS_MODE_INHERIT
			stack_on(piece, true)

func _release_freight() -> Freight:
	if not is_carrying():
		if freight != null or _freight_collider != null:
			while not stack.is_empty():
				_unstack_last()
			_detach_freight()
			update_mass()
		return null
	while not stack.is_empty():
		_unstack_last()
	var f := freight
	var carried := global_transform * f.transform
	var hull_velocity := _velocity_at(global_position, to_global(center_of_mass))
	_detach_freight()
	f.reparent(f.release_parent(get_parent()), false)
	f.global_transform = carried
	f.process_mode = Node.PROCESS_MODE_INHERIT
	var forward := (to_global(NOSE) - global_position).normalized()
	f.linear_velocity = hull_velocity + forward * RELEASE_DRIFT
	f.angular_velocity = 0.0
	update_mass()
	linear_velocity = hull_velocity
	# Still touching the nose: must separate before they can collide again.
	f.part_from(self)
	release_fx(f)
	if not is_aboard():
		NavSystem.track(f.tracking_target())
	return f

func _surrender_freight_to_void() -> Freight:
	if not is_carrying():
		return null
	var f := freight
	var carried := global_transform * f.transform
	var at := Freight.void_return_point(carried.origin, VoidZone.sun_position())
	for i in range(stack.size() - 1, -1, -1):
		var piece: Freight = stack[i]
		if not is_instance_valid(piece):
			continue
		var was: Transform2D = global_transform * piece.transform
		var loose := _unstack_last_of(piece)
		if loose:
			loose.global_transform = Transform2D(was.get_rotation(), at + was.origin - carried.origin)
			loose.linear_velocity = Vector2.ZERO
			loose.angular_velocity = 0.0
	_detach_freight()
	f.reparent(get_parent(), false)
	f.global_transform = Transform2D(carried.get_rotation(), at)
	f.process_mode = Node.PROCESS_MODE_INHERIT
	f.linear_velocity = Vector2.ZERO
	f.angular_velocity = 0.0
	update_mass()
	NavSystem.track(f.tracking_target())
	return f

func _hand_freight_to(holder: Node2D) -> Freight:
	if not is_carrying():
		return null
	while not stack.is_empty():
		_unstack_last()
	var f := freight
	_detach_freight()
	f.reparent(holder, true)
	update_mass()
	return f

func _detach_freight() -> void:
	_drop_stack_refs()
	freight = null
	if _freight_collider:
		remove_child(_freight_collider)
		_freight_collider.queue_free()
		_freight_collider = null

func _unstack_last() -> Freight:
	if stack.is_empty():
		return null
	return _unstack_last_of(stack.back())

func _unstack_last_of(f: Freight) -> Freight:
	var i := stack.find(f)
	if i < 0:
		return null
	if i != stack.size() - 1:
		push_error("Ship: only the front of the stack comes off")
	stack.remove_at(i)
	var collider: CollisionPolygon2D = _stack_colliders[i]
	_stack_colliders.remove_at(i)
	if is_instance_valid(collider):
		remove_child(collider)
		collider.queue_free()
	if not is_instance_valid(f):
		update_mass()
		return null
	var carried := global_transform * f.transform
	var v := _velocity_at(carried * f.own_center(), to_global(center_of_mass))
	f.reparent(f.release_parent(get_parent()), false)
	f.global_transform = carried
	f.process_mode = Node.PROCESS_MODE_INHERIT
	f.linear_velocity = v
	f.angular_velocity = 0.0
	f.part_from(self)
	update_mass()
	return f

func _drop_stack_refs() -> void:
	stack.clear()
	for collider in _stack_colliders:
		if is_instance_valid(collider):
			remove_child(collider)
			collider.queue_free()
	_stack_colliders.clear()

func release_fx(f: Freight) -> void:
	var nose := to_global(NOSE)
	ClampFX.burst(get_parent(), nose, linear_velocity, RELEASE_BURST, RELEASE_DENSITY)
	HarvestJuice.ring(get_parent(), nose, Color(Colors.CREAM, CLAMP_RING_ALPHA), 50.0, linear_velocity)
	f.punch(0.1)
	f.flash_released()
	Sfx.play(&"release")
	damage_shake_time = RELEASE_SHAKE_DURATION
	damage_shake_current_intensity = RELEASE_SHAKE_INTENSITY

func clamp_fx(f: Freight, hitstop := true) -> void:
	var nose := to_global(NOSE)
	var world := get_parent()
	ClampFX.burst(world, nose, linear_velocity, CLAMP_BURST, CLAMP_DENSITY)
	HarvestJuice.ring(world, nose, Color(Colors.CREAM, CLAMP_RING_ALPHA), 45.0, linear_velocity)
	HarvestJuice.ring(world, nose, Color(Colors.PRIMARY, CLAMP_RING_ALPHA), 80.0, linear_velocity)
	if hitstop:
		HarvestJuice.hitstop(get_tree(), CLAMP_HITSTOP)
	f.punch(0.14)
	f.flash_clamped()
	Sfx.play(&"clamp", clampf((f.mass - 1.0) / 2.0, 0.0, 1.0))
	damage_shake_time = CLAMP_SHAKE_DURATION
	damage_shake_current_intensity = CLAMP_SHAKE_INTENSITY

func is_freight_shape(shape_index: int) -> bool:
	if _freight_collider == null or shape_index < 0:
		return false
	var owner := shape_owner_get_owner(shape_find_owner(shape_index))
	return owner == _freight_collider or owner in _stack_colliders

func freight_center() -> Vector2:
	return freight.global_transform * freight.own_center() if is_carrying() else global_position

func _velocity_at(point: Vector2, com: Vector2) -> Vector2:
	var r := point - com
	return linear_velocity + Vector2(-angular_velocity * r.y, angular_velocity * r.x)

func _hull_outline() -> PackedVector2Array:
	var hull := get_node_or_null("CollisionPolygon2D") as CollisionPolygon2D
	return hull.transform * hull.polygon if hull else PackedVector2Array([Vector2(-12, -9), Vector2(10, 9)])

func refit(state: GameState) -> void:
	_fitted = state.fitted() if state else PackedStringArray()
	FittedParts.build(self, _fitted)
	_set_overhang()
	update_mass()

func fitted() -> PackedStringArray:
	return _fitted

func _set_overhang() -> void:
	var tail := Freight.bounds(_hull_outline()).position.x
	var reach := tail
	for id in _fitted:
		reach = minf(reach, Components.fitted_tail(id))
	aft_overhang = tail - reach
	if thruster_particles == null:
		return
	thruster_particles.position = THRUSTER_AT - Vector2(aft_overhang, 0)
	boost_particles.position = BOOST_AT - Vector2(aft_overhang, 0)


func reset_to_initial_state() -> void:
	_fitted = PackedStringArray()
	FittedParts.clear(self)
	_set_overhang()
	_apply_mass(base_mass)
	drive.fill()
	_reset_flight()
	if ship_polygon:
		ship_polygon.visible = true

func relaunch() -> void:
	let_go()
	_reset_flight()
	drive.fill()

func lose_power() -> void:
	let_go_all()
	_towing = true
	state_machine.change_state("AdriftState")

func is_adrift() -> bool:
	return state_machine != null and state_machine.current_state is AdriftState

func tow_reset() -> void:
	_reset_flight()
	_towing = true

func tow_done() -> void:
	_towing = false

func can_be_towed() -> bool:
	if is_gone() or _towing or state_machine == null:
		return false
	var current := state_machine.current_state
	return (current is FlyingState and not current is BoardedState) or current is HarvestingState

func is_aboard() -> bool:
	return state_machine != null and state_machine.current_state is BoardedState

func aboard_prompt() -> String:
	return (state_machine.current_state as BoardedState).prompt if is_aboard() else ""

func _reset_flight() -> void:
	power.reset()
	_show_power()
	_last_hit_time = -INF
	_towing = false

	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	rotation = 0.0
	drift_spin = 0.0

	camera_shake_time = 0.0
	damage_shake_time = 0.0
	damage_shake_current_intensity = 0.0

	reset_boost_particles()

	if state_machine and state_machine.has_state("FlyingState"):
		state_machine.change_state("FlyingState")
	set_process(true)
	set_physics_process(true)

	update_mass()
	drive.changed.emit()
