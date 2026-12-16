extends RigidBody2D
class_name Ship

## Player ship entity. Owns the Drive (fuel and the boost), what a hit costs (take_damage:
## the Aux cell pays for it, or a FATAL_DAMAGE crash ends the clone), its mass (with whatever
## Freight is clamped to the nose), and input intent flags. Behavior is delegated to states via StateMachine:
## FlyingState → LandedState (docked) / PlanetLandedState (on a landing site) /
## HarvestingState / AdriftState (the reserve gone) / DestroyedState.
## Fuel's signals are on `drive`.

## Adrift with no power, the pilot has called for a tow (AdriftState).
signal tow_called

@export var thrust_power: float = 262.5
@export var turn_speed: float = 5
@export var fuel_consumption_rate: float = 5.0  # Fuel per second, before the boost's multiplier
@export var boost_power_multiplier: float = 2.667  # Multiplier for boost thrust power (keeps the boost at ~700)
@export var boost_fuel_multiplier: float = 3.0  # Multiplier for boost fuel consumption
## Ordinary thrust stops adding speed past this (px/s). It still steers and brakes up
## there; only the boost (or gravity) takes the ship faster. Keeps short hops around a
## debris field untouched while making the long haul between planets a slow cruise.
@export var cruise_speed: float = 300.0

@export var crash_damage_multiplier: float = 0.5  # Damage per unit of collision velocity
@export var damage_threshold: float = 50.0  # Minimum impact speed to take damage

@export var base_mass: float = 1.0  # Base mass of the ship (set in _ready from initial mass)

## One hit this big ends the clone, whatever the cell holds: the line never moves with it.
const FATAL_DAMAGE := 100.0
## Seconds of Aux cell a point of damage under FATAL_DAMAGE costs: the clone patching it.
const REPAIR_SECONDS_PER_POINT := 6.0
## Seconds after a hit before the next one counts, so a scrape isn't charged every frame.
const DAMAGE_COOLDOWN := 0.1

## The tip of the hull, where Freight is clamped (local space).
const NOSE := Vector2(10, 0)
## A clamped load slows turning by the ratio of the ship's own inertia to the combined
## inertia. Taken honestly that leaves a long piece all but unturnable, so the ratio is
## softened by this power: 1.0 is physical, 0.5 its square root.
const FREIGHT_TURN_EXPONENT := 0.5

## Freight clamped to the nose, or null. Set only through the verbs below
## (carry, let_go, surrender_to_void, hand_over, discard_freight): non-null exactly while
## the ship is in CarryingState, or aboard a derelict (BoardedState) with a container of
## its hold clamped (the ship stays in BoardedState then).
var freight: Freight = null
var _freight_collider: CollisionPolygon2D = null
## Blocks coupled on in front of `freight`, nose outward: stack[0] sits on the nose block's
## front Lug, the last is the front of the load. Only plain ScrapBlocks stack (stackable),
## onto a plain block, never aboard a derelict. There is no cap, but past STACK_EASY the
## load overloads the ship (overload). Each one is folded into the ship as `freight` is
## (mass, inertia, a collider of its own).
var stack: Array[Freight] = []
var _stack_colliders: Array[CollisionPolygon2D] = []
## The most blocks the ship hauls at its plain laden handling, the one on the nose included.
## Every block past it overloads the ship (overload), each one worse than the last.
const STACK_EASY := 5
## How hard each block past STACK_EASY bites: overload is 1 / (1 + OVERLOAD_BITE * over²).
const OVERLOAD_BITE := 1.2
var _turn_ratio := 1.0
## The Components on the hull (GameState.fitted, as of the last refit).
var _fitted := PackedStringArray()
## How far aft of the bare hull's tail the fitted parts reach, px (0 bare). The engines ride
## on the furthest part's tail, so the exhaust, a dock's stand-off and the height the ship
## lands at all move back with it.
var aft_overhang := 0.0
## Where the exhausts sit on the bare hull.
const THRUSTER_AT := Vector2(-14, 0)
const BOOST_AT := Vector2(-10, 0)

var want_turn_left := false
var want_turn_right := false
var want_thrust := false
var want_reverse_thrust := false
## Side thrust (Q/E): slides the ship sideways without turning it.
var want_strafe_left := false
var want_strafe_right := false
## A slow tumble the ship keeps, rad/s, until the player first turns or thrusts: how a new game opens,
## the ship adrift outside SRV-7. 0 is under control.
var drift_spin := 0.0
var want_boost := false
var gs: GameState = null
## When the last hit that counted landed (engine seconds); -INF since the last reset.
var _last_hit_time := -INF
## The Aux and the Burn: the tank, its recharge, the cough, and
## whether the boost is lit. Every fuel read and write goes through it.
var drive := Drive.new()
## What keeps the boost shut until the pilot shears its pin (ticked in tick_drive).
var regulator := Regulator.new()
## Dev-panel overrides (ui/DevPanel.gd), off in normal play. Nothing but that panel
## writes them, and it only exists in a debug build.
## On SRV-7's line home (tow_reset .. tow_done): nothing can hit it, and it can't be towed again.
var _towing := false
var dev_invulnerable := false
## The ship giving out over the last minute of the reserve.
var power := PowerFail.new()
var low_fuel_effect: LowFuelEffect = null  # vapor + the backfire when the tank runs low
var sonar: SonarPulse = null
## The Marks a Sweep lays down near hardware that listens.
var resonance: Resonance = null
var _sonar_blocked := false  # this hold of `action` began or passed somewhere it couldn't ping  # sonar resonance rings while `action` is held (see wants_sonar)

# Landing lock system
var landing_lock_distance: float = 5.0  # Distance threshold for landing lock (pixels above surface)

# State machine reference
@onready var state_machine: StateMachine = $"StateMachine"
@onready var harvest_cone: HarvestCone = $"HarvestCone"

@onready var thruster_particles: GPUParticles2D = $"ThrusterParticles"
@onready var boost_particles: GPUParticles2D = $"BoostParticles"
@onready var side_thruster_particles: GPUParticles2D = $"SideThrusterParticles"
@onready var ship_polygon: Node2D = $"Body"
@onready var camera: ShipCamera = $"Camera2D"

@export var camera_shake_intensity: float = 1.2  # How much the camera shakes
@export var camera_shake_speed: float = 25.0  # How fast the shake oscillates
@export var damage_shake_intensity: float = 2.0  # How much the camera shakes when taking damage
@export var damage_shake_duration: float = 0.3  # How long damage shake lasts (seconds)
## Damage that counts as a full-strength hit; anything more shakes and glitches no harder.
const DAMAGE_REFERENCE := 20.0
@export var explosion_shake_intensity: float = 5.0  # How much the camera shakes on explosion
@export var explosion_shake_duration: float = 1.0  # How long explosion shake lasts (seconds)
@export var harvest_shake_intensity: float = 1.5  # How much the camera shakes on harvest success
@export var harvest_shake_duration: float = 0.5  # How long harvest shake lasts (seconds)
@export var harvest_lockon_shake_intensity: float = 0.8  # Camera bump on harvest lock-on
@export var harvest_lockon_shake_duration: float = 0.3  # Duration of lock-on bump
## Clamping Freight: the camera bump, the particle burst (x the base clunk) and the hitstop.
const CLAMP_SHAKE_INTENSITY := 1.5
## Where the boost's regulator sits (the starboard flank), and the camera's bump as its pin goes.
const PIN := Vector2(-4.0, 5.0)
const PIN_SHAKE := 4.0
const CLAMP_SHAKE_DURATION := 0.3
const CLAMP_BURST := 1.7
## How many times more particles than the burst's strength alone gives, clamping and letting go.
const CLAMP_DENSITY := 2.5
const RELEASE_DENSITY := 2.0
## How opaque the shockwave rings start.
const CLAMP_RING_ALPHA := 0.4
const CLAMP_HITSTOP := 0.04
## Letting go: a lighter version of the same, no hitstop.
const RELEASE_SHAKE_INTENSITY := 1.0
const RELEASE_SHAKE_DURATION := 0.25
const RELEASE_BURST := 1.3
## Released Freight drifts off the nose this fast (px/s) on top of the ship's velocity, so
## the two slowly part instead of hanging together.
const RELEASE_DRIFT := 6.0

var camera_shake_time: float = 0.0
## One nudge of the camera (kick_camera), springing straight back: where it is, and its speed.
var _camera_kick := Vector2.ZERO
var _camera_kick_v := Vector2.ZERO
const CAMERA_KICK_SPRING := 420.0
const CAMERA_KICK_DAMPING := 26.0
var damage_shake_time: float = 0.0  # Time remaining for damage shake
var damage_shake_current_intensity: float = 0.0  # Current intensity (can be overridden for explosions)
var camera_base_offset: Vector2 = Vector2.ZERO

# Store original boost particle material properties for reset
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
	add_to_group(Calendar.RIDER_GROUP)  # a docked or landed ship goes with its dock (ride_day)
	z_index = 2  # over planets, stations and landing pads it sits on
	contact_monitor = true
	# Room for a handful of ring pieces at once without crowding out a planet or station contact
	max_contacts_reported = 16
	PieceBody.let_bump(self)  # ring pieces are real bodies the ship knocks about
	can_sleep = false  # keep body awake while testing input; turn back on later if you like
	# Try to get GameState, with fallback
	gs = get_tree().get_first_node_in_group("game_state")
	
	_set_overhang()

	# Initialize fuel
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

	# Visiting a Body works from the first minute.
	var planet_log := PlanetLog.new()
	planet_log.name = "PlanetLog"
	add_child(planet_log)

	base_mass = mass
	update_mass()
	show_gear()
	EventBus.gear_fitted.connect(_on_gear_fitted)
	regulator.knocked.connect(func() -> void: Sfx.play(&"pin_knock"))
	regulator.sheared.connect(_on_regulator_sheared)
	
	# Store initial camera offset for shake calculations
	if camera:
		camera_base_offset = camera.offset
	
	# Duplicate particle materials so we can modify them at runtime
	if thruster_particles and thruster_particles.process_material:
		thruster_particles.process_material = thruster_particles.process_material.duplicate()
	# Shared with the crew's ships (fx/*.tres): turning steers its direction, so keep our own
	if side_thruster_particles and side_thruster_particles.process_material:
		side_thruster_particles.process_material = side_thruster_particles.process_material.duplicate()
	if boost_particles and boost_particles.process_material:
		boost_particles.process_material = boost_particles.process_material.duplicate()
		# Store original boost particle properties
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
## Where the exhaust trails are drawn (ExhaustWake): the particles above only steer them.
var wake: ExhaustWake = null

func _process(_dt: float) -> void:
	# Hitstop slows physics, but orbits keep wall-clock time: keep pace so the ship
	# doesn't fall behind the scrap it's harvesting.
	var now := Time.get_ticks_usec()
	var real_dt := (now - _last_frame_usec) / 1_000_000.0 if _last_frame_usec > 0 else 0.0
	_last_frame_usec = now
	if real_dt < 0.1 and not is_gone():
		var catch_up := HarvestJuice.hitstop_catch_up(linear_velocity, real_dt)
		if catch_up != Vector2.ZERO:
			global_position += catch_up

## Nudge the camera at `speed` (px/s), once: a cut landing, not a shake.
func kick_camera(speed: Vector2) -> void:
	_camera_kick_v += speed

## One step of the nudge settling: how far off the camera is.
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
	# Delegate to current state
	if state_machine and state_machine.current_state:
		state_machine.current_state.physics_process(dt)
	if camera:
		camera.looking = _looking_out()
	# The flight states tick the Drive themselves, straight after sampling the stick
	if not _in_flight():
		drive.rest()
		regulator.reset()
	if not (gs and gs.cell.is_exhausted()):
		drive.recharge(dt)  # a spent cell charges nothing: the pilot has to rest
	if gs and _drains_cell():
		gs.cell.drain(dt * gs.cell_drain_rate())
	_fail_power(dt)
	if sonar:
		sonar.flicker = is_exhausted()
		_drive_sonar()
		resonance.tick(dt, sonar.charging, Resonance.available_for(self))

## Ignore `action` until it next comes up: a hold that began on the other side of a boarding
## (InteriorHost) is not a charge for this side.
func hold_ping_until_released() -> void:
	_sonar_blocked = true
	if sonar and sonar.charging:
		sonar.cancel()

## The `action` press just taken by something aboard (a credit crate opened, Interior): the
## rest of it neither charges a ping nor works the magnet, until the key comes up.
func swallow_action() -> void:
	hold_ping_until_released()
	var flying := state_machine.current_state as FlyingState if state_machine else null
	if flying:
		flying.disarm_action()

## `action` held charges a ping, let go sends it - once it has charged for
## SonarPulse.MIN_CHARGE; let go sooner, it is dropped. A hold that was ever somewhere a ping
## isn't allowed (docked, a menu, a load clamped - including the hold that lets the load
## go) belongs to that, not the sonar: any charge is dropped, and the rest of the hold is
## ignored until the key comes up. After a ping a new charge waits out the recharge
## (SonarPulse.RECHARGE_TIME); a key held through it starts charging when it ends. Near a
## Procedure device there is no minimum and no recharge, so Marks can be tapped out quickly.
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
			# Near hardware that listens the hold is also a Mark, or the Commit that
			# carries them all out on this ring
			var marks: Array[int] = []
			if marking:
				marks = resonance.release(sonar.held())
			Sfx.play(&"ping", sonar_mod(sonar.held()))
			sonar.fire(marks, not marking)
			# A ping in free flight costs cell; a Mark tapped into hardware, or a sweep
			# while landed (the cell holds there), is free
			if not marking and _drains_cell():
				_pay_ping()

## A hold of `held` seconds as the 0..1 the ping sounds take: no hold is 0, one of two
## charges' worth (strength 3) or more is 1.
static func sonar_mod(held: float) -> float:
	return clampf(held / (SonarPulse.CHARGE_TIME * 2.0), 0.0, 1.0)

## Sonar resonance: `action` pings from anywhere the ship is free to act. It is not tied
## to harvesting; a scrap or a seam in the rings is what makes a ping a harvest. The state
## decides (ShipState.allows_sonar), and a menu over the game takes the key.
func wants_sonar() -> bool:
	if not Input.is_action_pressed("action") or not ControlLock.allows(ControlLock.SWEEP):
		return false
	var state := state_machine.current_state as ShipState if state_machine else null
	if state == null or not state.allows_sonar():
		return false
	var flying := state_machine.states.get("FlyingState") as FlyingState
	return flying == null or not flying._is_ui_blocking_input()

## Whether the pilot is holding the look out (ShipCamera): only in the open, where there is
## something further off to see, with no menu up.
func _looking_out() -> bool:
	var flying := (state_machine.current_state if state_machine else null) as FlyingState
	return flying != null and not is_aboard() and Input.is_action_pressed("look_out") \
		and not flying._is_ui_blocking_input()

## Whether the boost is open: its regulator sheared off (Gear.BOOST), or owned by the story's
## stage. Until then there is no Burn and no boost gauge. Asked live, every step
## (`drive.fitted`), so the pin going, a load, a new game or the dev panel shows at once. A ship
## with no game about (tests, labs) has it.
func has_boost() -> bool:
	return owns_gear(Gear.BOOST)

## Whether the pilot owns gear `id` (Gear.owns); a ship with no game about has it all.
func owns_gear(id: String) -> bool:
	return not is_instance_valid(gs) or Gear.owns(gs.progress, id)

## The hull wears exactly the gear owned (HullGear). Every physics step, so a load, a new
## game or the dev panel shows, and on Gear's announcement, so a purchase shows at once.
## The cell's light blinks with it.
func show_gear() -> void:
	for id in HullGear.WORN:
		HullGear.wear(self, id, owns_gear(id))
	HullGear.blink(self, Time.get_ticks_msec() / 1000.0)

func _on_gear_fitted(_id: String) -> void:
	show_gear()

## One flight step of the Drive, from the wants just sampled: a Burn is tried when the boost is held
## with thrust on (and is open). Until it is open, the regulator feels the key instead, never with a
## menu up (the Log, over a scrap being cut). The flight states call it before anything reads is_lit.
func tick_drive(dt: float) -> void:
	if has_boost():
		regulator.reset()
	else:
		regulator.tick(dt, want_boost and not FlyingState.ui_blocks_input(get_tree()))
		if regulator.is_straining():
			Sfx.hold(&"pin_rattle", regulator.progress())
	drive.fitted = has_boost()
	drive.tick(dt, want_boost and (want_thrust or want_reverse_thrust))

## The regulator's pin has gone: the boost is open for good. Sparks off the starboard flank, a
## beat of hitstop and a hard bump.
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

## Free flight or harvesting: the only states the engines run in.
func _in_flight() -> bool:
	var current := state_machine.current_state if state_machine else null
	return current is FlyingState or current is HarvestingState

## Loose cargo is in the clamp's reach (or in its pull): `action` attaches to it rather
## than cutting a scrap beside it (FlyingState.clamp_claims_action).
func clamp_claims_action() -> bool:
	var flying := state_machine.current_state as FlyingState if state_machine else null
	return flying != null and flying.clamp_claims_action()

## A ping the ship sent costs the Aux cell Cell.PING_COST.
func _pay_ping() -> void:
	if gs:
		gs.cell.spend(Cell.PING_COST)

## Whether this flight step costs Aux cell (Cell): in flight (FlyingState,
## CarryingState, HarvestingState) with the game being played and no menu over it. Docked,
## landed on a planet, resting or in a Gate transit (both run in the berth), gone, paused
## (the physics step doesn't run), with the dev panel up (it pauses) or aboard a derelict
## (the world is frozen) it holds.
func _drains_cell() -> bool:
	if not _in_flight() or is_aboard():
		return false
	var main := get_tree().get_first_node_in_group("main")
	if main and main.has_method("is_playing") and not main.is_playing():
		return false
	var flying := state_machine.states.get("FlyingState") as FlyingState
	return flying == null or not flying._is_ui_blocking_input()

## The reserve's last minute, as the ship shows it (PowerFail): only while the cell is running
## down, so a ship in a berth looks whole whatever is left.
func _fail_power(dt: float) -> void:
	var seconds := gs.reserve_seconds() if gs and _drains_cell() else INF
	power.tick(dt, seconds, want_thrust or want_reverse_thrust, is_adrift())
	_show_power()

func _show_power() -> void:
	if ship_polygon:
		var l := power.hull_light()
		ship_polygon.modulate = Color(l, l, l)

## The cell is on its reserve: the pilot is exhausted - flickering, never hurt.
func is_exhausted() -> bool:
	return gs != null and gs.cell.is_exhausted()

## The engines' push, px/s² per unit mass: `thrust_power` under the Aux ceiling
## (Cell.aux_ceiling: full above Cell.LOW_RATIO, down to Cell.FLOOR at empty and on reserve).
## Every thrust the flight states apply (main engine, boost, side jets) scales by it.
func effective_thrust() -> float:
	if power.is_cut():
		return 0.0
	return thrust_power * (gs.cell.aux_ceiling() if gs else 1.0)

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	# Delegate to current state
	if state_machine and state_machine.current_state:
		state_machine.current_state.integrate_forces(state)


## A hit of `amount` damage. FATAL_DAMAGE or more destroys the ship (unless `can_kill` is
## false: ring pieces, debris and the clamped load are capped just under the line).
## Anything less costs the Aux cell `amount * REPAIR_SECONDS_PER_POINT` seconds, off the
## reserve once the cell is empty - a hit never kills by draining it. A hit inside
## DAMAGE_COOLDOWN of the last one that counted is swallowed, unless it is fatal: a graze
## just before a crash never saves the ship.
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

## The most a hit that can't kill is allowed to do.
static func nonfatal_cap() -> float:
	return FATAL_DAMAGE - 1.0

## The hit that actually landed — hits the damage cooldown swallowed never reach here,
## so the kick and the glitch fire once per wound instead of once per graze.
func _on_damaged(amount: float) -> void:
	# A scratch rattles the frame; a real hit throws it. Held back from the explosion
	# band so FlyingState never mistakes a bad landing for the ship coming apart.
	var severity := clampf(amount / DAMAGE_REFERENCE, 0.35, 1.0)
	if damage_shake_current_intensity < damage_shake_intensity * severity or damage_shake_time <= 0.0:
		damage_shake_time = damage_shake_duration
		damage_shake_current_intensity = damage_shake_intensity * severity
	Sfx.play(&"hit", clampf(amount / FATAL_DAMAGE, 0.0, 1.0))
	EventBus.ship_damaged.emit(amount, clampf(amount / FATAL_DAMAGE, 0.0, 1.0))

func explode() -> void:
	# Trigger intense camera shake on explosion
	damage_shake_time = explosion_shake_duration
	damage_shake_current_intensity = explosion_shake_intensity
	
	# Transition to DestroyedState
	if state_machine and state_machine.has_state("DestroyedState"):
		state_machine.change_state("DestroyedState")

## Helper method to check if ship is destroyed
func is_destroyed() -> bool:
	return state_machine and state_machine.current_state is DestroyedState

## Destroyed or taken by the Void: either way the hull is gone and nothing —
## damage, hitstop catch-up, harvesting — should still be acting on it.
func is_gone() -> bool:
	return state_machine and (state_machine.current_state is DestroyedState or state_machine.current_state is ConsumedState)

## Helper method to check if ship is locked to planet
func is_locked_to_planet() -> bool:
	return state_machine and state_machine.current_state is LandedState

## The port the ship is docked at, or null when it is not docked.
func docked_port() -> Node2D:
	if not is_locked_to_planet():
		return null
	return (state_machine.current_state as LandedState).locked_dockable

## True while sitting on a planet's landing site.
func is_landed_on_planet() -> bool:
	return state_machine and state_machine.current_state is PlanetLandedState

## A planet's layer growing or shrinking just moved the ship `by` with it
## (PlanetDescent.put_ship). Rising out of orbit, that pulls the ship back across the world
## faster than it flies out, so it would overtake its own exhaust: the trail is carried too.
func carried(by: Vector2) -> void:
	if wake:
		wake.carry(by)

## The trails are drawn in their own frame, beneath the hull where the exhausts are.
func _make_wake() -> void:
	if thruster_particles == null:
		return
	wake = ExhaustWake.new()
	wake.name = "ExhaustWake"
	add_child(wake)
	move_child(wake, thruster_particles.get_index())
	wake.follow([thruster_particles, boost_particles, side_thruster_particles])

## Reset boost particles to original state (after explosion)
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
	boost_particles.position = BOOST_AT - Vector2(aft_overhang, 0)  # Reset position

## Set the ship's physics mass: its own, plus its fitted parts and any Freight on the nose.
func update_mass() -> void:
	_prune_stack()
	_apply_mass(base_mass)

## A stacked block freed out from under the clamp (a scenario, a lab) goes off the stack.
func _prune_stack() -> void:
	for i in range(stack.size() - 1, -1, -1):
		if not is_instance_valid(stack[i]):
			stack.remove_at(i)
			var collider: CollisionPolygon2D = _stack_colliders[i]
			_stack_colliders.remove_at(i)
			if is_instance_valid(collider):
				remove_child(collider)
				collider.queue_free()

## Set the body's mass, centre of mass and inertia from the ship's own mass, its fitted
## Components and whatever is clamped to it. Bare and unladen this is exactly the ship as it
## always was: its own mass, its centre at the origin, and inertia left to the engine.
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

## The ship's hull at `own_mass` plus fitted Components `ids` (and the clamped load, with
## `laden`), as one body: its mass, centre of mass, inertia about that centre, and the
## bare hull's own inertia to compare against. The hull counts as centred on the origin.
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

## How well the ship handles with Components `ids` fitted, empty and unladen: 1.0 bare,
## less as parts add mass (slower to speed up) and inertia (slower to turn). SHIP draws
## it as a bar.
func handling(ids: PackedStringArray = _fitted) -> float:
	var c := _combined(base_mass, ids, false)
	return turn_ratio_for(c["own_inertia"], c["inertia"]) * base_mass / c["mass"]

## How much of its unladen turn a ship keeps with a load: the inertia ratio, softened.
static func turn_ratio_for(own_inertia: float, combined_inertia: float) -> float:
	if combined_inertia <= own_inertia or combined_inertia <= 0.0:
		return 1.0
	return pow(own_inertia / combined_inertia, FREIGHT_TURN_EXPONENT)

## 1.0 unladen; less with Freight clamped (FlyingState.turned_spin reads it).
func turn_ratio() -> float:
	return _turn_ratio

func is_carrying() -> bool:
	return freight != null and is_instance_valid(freight)

## How many blocks are on: the nose's load and the stack in front of it.
func load_count() -> int:
	return (1 if is_carrying() else 0) + stack.size()

## 1.0 up to STACK_EASY blocks on; past that a share of the engines and the turn the ship
## keeps, on top of what the blocks' mass already costs, that falls off ever faster with
## each block over: ~0.45 at six, ~0.17 at seven, ~0.08 at eight. Never 0, so an
## overloaded ship can always crawl to the bay or let go.
func overload() -> float:
	return overload_for(load_count())

static func overload_for(count: int) -> float:
	var over := maxi(count - STACK_EASY, 0)
	return 1.0 / (1.0 + OVERLOAD_BITE * over * over)

## The ordinary-thrust speed cap (FlyingState.cruise_velocity): cruise_speed, cut down by
## the overload's square root past STACK_EASY blocks.
func cruise_cap() -> float:
	return cruise_speed * sqrt(overload())

## Whether `f` can go on a stack (Freight.stacks: a plain scrap block).
static func stackable(f: Freight) -> bool:
	return f != null and is_instance_valid(f) and f.stacks()

## Whether another block can couple on in front of the load now: in open flight, with a
## stackable block on the nose. There is no cap: past STACK_EASY it only gets heavier.
func can_stack() -> bool:
	_prune_stack()
	return is_carrying() and not is_aboard() and stackable(freight)

## The front of the load, ship-local: the free Lug of the outermost block, on the side
## opposite the one it is held by.
func stack_front() -> Vector2:
	var outer: Freight = stack.back() if not stack.is_empty() else freight
	if outer == null or not is_instance_valid(outer):
		return NOSE
	return outer.transform * outer.front_lug()

## Where `f` rides once coupled onto the front of the load, ship-local, by its current Lug.
func stack_pose(f: Freight) -> Transform2D:
	return Freight.clamped_pose(f.lug_position, f.lug_facing, stack_front())

## Couple `f` onto the front of the load (the magnet has drawn it there: CarryingState). It
## joins the ship as the nose's load did: out of physics, a collider of its own, its mass
## and momentum shared. `quiet` skips the clunk (a stack put back from a save).
## False, doing nothing, if it can't go on.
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

## How fast (px/s) the clamped load has to meet something for the piece on the nose to hear of
## it (knock_load). Under a laden ship's cruise (about 290), so flying into things counts and
## setting the load down gently doesn't; far under FlyingState.FREIGHT_KNOCK_SPEED, which is
## what hurts.
const LOAD_KNOCK_SPEED := 180.0

## The clamped load met something, closing at `speed` px/s: past LOAD_KNOCK_SPEED the piece on
## the nose hears of it (Freight.knocked), whether or not the hull was hurt. Deferred: this is
## called in the middle of a physics step.
func knock_load(speed: float) -> void:
	if speed > LOAD_KNOCK_SPEED and is_carrying():
		freight.knocked.call_deferred(linear_velocity)

## A hard knock on the load: the front block breaks off, loose and moving as it was. Returns
## it, or null with nothing stacked (a lone block on the nose stays on).
func shed_front() -> Freight:
	if stack.is_empty():
		return null
	var f := _unstack_last()
	if f:
		release_fx(f)
	return f

## Stacked blocks, front first, then the nose's load: let go of them all where they are,
## each moving on as its part of the ship was. Returns them in that order (empty if nothing
## was clamped). The bay takes them in that order (ScrapIntake.seat_all).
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

# --- Verbs: Freight and docking ----------------------------------------------------------
# What other modules ask of the ship. Each verb owns its state change and hands the next
# state what it needs, so the ship is in CarryingState exactly while it holds Freight.

## Carry `f`: the magnet has it, so clamp it to the nose and fly laden (CarryingState).
## The only way into CarryingState. `quiet` skips the clunk (a load put back on the nose
## from a save or a scenario). False, doing nothing, if a load is already on or `f` is gone.
## Aboard a derelict the ship clamps it and stays in BoardedState.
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

## Let go of the load where it is (see _release_freight) and fly on unladen. Returns the
## piece, or null if nothing was clamped.
func let_go() -> Freight:
	if not is_carrying():
		return null
	if is_aboard():
		return _release_freight()
	var f := freight
	state_machine.change_state("FlyingState")  # leaving CarryingState lets go
	return f

## The Void takes the ship (ConsumedState) but never its load: that is put back inside
## the edge first (see _surrender_freight_to_void). Returns the piece, or null.
func surrender_to_void() -> Freight:
	var f := _surrender_freight_to_void()
	if state_machine and state_machine.has_state("ConsumedState"):
		state_machine.change_state("ConsumedState")
	return f

## Hand the load, still clamped and out of physics, to `holder` (an abandoned hull), and
## fly on unladen. Returns the piece, or null if nothing was clamped.
func hand_over(holder: Node2D) -> Freight:
	if not is_carrying() or holder == null or is_aboard():
		return null
	var f := _hand_freight_to(holder)
	state_machine.change_state("FlyingState")
	return f

## Forget the clamped load without letting it go anywhere (it is about to be freed: a load
## or a new game replaces every piece, Freight.clear_all), and fly on unladen.
func discard_freight() -> void:
	_detach_freight()
	update_mass()
	if state_machine and state_machine.current_state is CarryingState:
		state_machine.change_state("FlyingState")

## Dock at `dockable` (see Dockable): the state it belongs in - LandedState at a port,
## GateDockedState at a Gate - is handed the berth and takes it from there. `instant`
## skips the approach (spawning, a Gate transit). False, doing nothing, if `dockable` is
## not something the ship can dock at.
func dock_at(dockable: Node2D, instant := false) -> bool:
	if not Dockable.is_dockable(dockable) or state_machine == null:
		return false
	var docked := state_machine.states.get(Dockable.docked_state_for(dockable)) as DockingState
	if docked == null:
		return false
	docked.stage(dockable, instant)
	state_machine.change_state(docked.name)
	return true

# --- Riding the day (Calendar.place_bodies) ---------------------------------------------

## What the ship is held to while the day turns (a dock, a Gate, a planet), and where that
## was before the bodies moved. Null in flight: a free ship stays where it is.
var _day_anchor: Node2D = null
var _day_anchor_from := Vector2.ZERO

## Calendar, before the bodies are placed: note what the current state holds the ship to.
func hold_for_day() -> void:
	_day_anchor = null
	var state := state_machine.current_state if state_machine else null
	if state and state.has_method("day_anchor"):
		_day_anchor = state.day_anchor()
	if is_instance_valid(_day_anchor):
		_day_anchor_from = _day_anchor.global_position

## Calendar, once the bodies are placed: move by however far the anchor moved, so the
## ship is in its berth again before anything hears the day start. A day only ever
## translates a body (place_for_day sets positions, never rotations), so the shift is all
## there is. The state is told, so a docking approach still under way lerps from the
## carried start rather than flying back across the system.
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

# --- What the verbs do to the hull (CarryingState and the verbs only) --------------------

## Take hold of `f` at its Lug. It stops being a body of its own: it rides on the nose in
## the pose its Lug fixes, its outline becomes part of the hull, and its mass joins the
## ship's. Momentum is shared, so clamping a piece at rest drags the ship a little.
## Its mark comes off the Chart and the ship tracks where it is headed instead. `quiet`
## skips the clunk (a load being put back on the nose from a save).
func _clamp_freight(f: Freight, quiet := false) -> void:
	drift_spin = 0.0  # a load on the nose is a ship under control
	if is_carrying() or f == null or not is_instance_valid(f):
		return
	var own_mass := mass
	var shared := (linear_velocity * own_mass + f.linear_velocity * f.mass) / (own_mass + f.mass)
	var pose := Freight.clamped_pose(f.lug_position, f.lug_facing, NOSE)
	freight = f
	f.handled = true
	f.process_mode = Node.PROCESS_MODE_DISABLED  # out of the physics space while it rides
	f.reparent(self, false)
	f.transform = pose
	_freight_collider = CollisionPolygon2D.new()
	_freight_collider.name = "FreightCollision"
	_freight_collider.polygon = f.outline
	_freight_collider.transform = pose
	add_child(_freight_collider)
	update_mass()
	linear_velocity = shared
	if not is_aboard():  # a container aboard leaves the pilot's waypoint alone
		NavSystem.track(f.destination())
	if not quiet:
		clamp_fx(f)
	_restack(f)
	EventBus.freight_clamped.emit(f)

## A load clamped back on (a save) brings back the blocks it had stacked in front of it.
func _restack(f: Freight) -> void:
	if not f.has_meta(Freight.STACK_META):
		return
	var kept: Array = f.get_meta(Freight.STACK_META)
	f.remove_meta(Freight.STACK_META)
	for piece in kept:
		if piece is Freight and is_instance_valid(piece):
			(piece as Freight).process_mode = Node.PROCESS_MODE_INHERIT  # loose, if it won't go on
			stack_on(piece, true)

## Let go of whatever is clamped, where it is. It carries on as the ship was moving - the
## ship's velocity, the ship's heading, no spin - plus a nudge of RELEASE_DRIFT straight off
## the nose, so the two very slowly part. It is marked on the Chart and becomes the
## tracked target at once. Returns the piece (null if nothing was clamped).
func _release_freight() -> Freight:
	if not is_carrying():
		# Freed out from under the clamp (a scenario or a lab clearing it): nothing to let
		# go of, but the hull still wears its outline and mass
		if freight != null or _freight_collider != null:
			while not stack.is_empty():
				_unstack_last()  # whatever was stacked in front of it goes loose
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
	# It was touching the nose: let the two drift apart before they can collide again.
	f.part_from(self)
	release_fx(f)
	if not is_aboard():
		NavSystem.track(f.tracking_target())
	return f

## The Void takes the ship but never its load: the piece turns up on the same bearing
## from the sun, Freight.VOID_RETURN_DISTANCE inside the edge, at rest, marked and
## tracked. Returns it, or null if nothing was clamped.
func _surrender_freight_to_void() -> Freight:
	if not is_carrying():
		return null
	var f := freight
	var carried := global_transform * f.transform
	var at := Freight.void_return_point(carried.origin, VoidZone.sun_position())
	# The stack turns up with it, laid out as it was on the nose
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

## Hand the clamped load, still clamped and out of physics, to `holder`, where it is.
## Returns it, or null if nothing was clamped.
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

## Take the front block off the stack and let it go where it is, moving as its part of the
## ship was (no drift: it was never on the nose). Returns it.
func _unstack_last() -> Freight:
	if stack.is_empty():
		return null
	return _unstack_last_of(stack.back())

## Take `f` (the front of the stack) off and let it go loose where it is.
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

## Forget the stack without letting it go anywhere (a discard).
func _drop_stack_refs() -> void:
	stack.clear()
	for collider in _stack_colliders:
		if is_instance_valid(collider):
			remove_child(collider)
			collider.queue_free()
	_stack_colliders.clear()

## Letting go: smoke and sparks where the Lug leaves the nose, one cream ring, the Lug
## glints and the piece jolts, and the camera takes a small bump.
func release_fx(f: Freight) -> void:
	var nose := to_global(NOSE)
	ClampFX.burst(get_parent(), nose, linear_velocity, RELEASE_BURST, RELEASE_DENSITY)
	HarvestJuice.ring(get_parent(), nose, Color(Colors.CREAM, CLAMP_RING_ALPHA), 50.0, linear_velocity)
	f.punch(0.1)
	f.flash_released()
	Sfx.play(&"release")
	damage_shake_time = RELEASE_SHAKE_DURATION
	damage_shake_current_intensity = RELEASE_SHAKE_INTENSITY

## Taking hold is the big moment, bigger than letting go: a beat of hitstop, two
## shockwaves off the nose, a heavier spray of sparks, a harder camera bump, and the piece
## lights up and jolts.
## `hitstop` off for a latch onto something riding an orbit (a buried Section): orbits keep
## wall-clock time through a hitstop, and the pair would be torn apart for its length.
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
	Sfx.play(&"clamp", clampf((f.mass - 1.0) / 2.0, 0.0, 1.0))  # mass 1 (a block) to 3 (the heaviest)
	damage_shake_time = CLAMP_SHAKE_DURATION
	damage_shake_current_intensity = CLAMP_SHAKE_INTENSITY

## Is `shape_index` (a contact's local shape) part of the clamped load rather than the hull?
func is_freight_shape(shape_index: int) -> bool:
	if _freight_collider == null or shape_index < 0:
		return false
	var owner := shape_owner_get_owner(shape_find_owner(shape_index))
	return owner == _freight_collider or owner in _stack_colliders

## Where the clamped load's middle is, in world space (the ship's own position if none).
func freight_center() -> Vector2:
	return freight.global_transform * freight.own_center() if is_carrying() else global_position

func _velocity_at(point: Vector2, com: Vector2) -> Vector2:
	var r := point - com
	return linear_velocity + Vector2(-angular_velocity * r.y, angular_velocity * r.x)

func _hull_outline() -> PackedVector2Array:
	var hull := get_node_or_null("CollisionPolygon2D") as CollisionPolygon2D
	return hull.transform * hull.polygon if hull else PackedVector2Array([Vector2(-12, -9), Vector2(10, 9)])

## Build the ship to what `gs` has fitted. Runs on fitting and on every load.
func refit(state: GameState) -> void:
	_fitted = state.fitted() if state else PackedStringArray()
	FittedParts.build(self, _fitted)
	_set_overhang()
	update_mass()

## The Components on the hull, as of the last refit.
func fitted() -> PackedStringArray:
	return _fitted

func _set_overhang() -> void:
	var tail := Freight.bounds(_hull_outline()).position.x
	var reach := tail
	for id in _fitted:
		reach = minf(reach, Components.fitted_tail(id))
	aft_overhang = tail - reach
	if thruster_particles == null:
		return  # refit before _ready: _ready places the exhausts
	thruster_particles.position = THRUSTER_AT - Vector2(aft_overhang, 0)
	boost_particles.position = BOOST_AT - Vector2(aft_overhang, 0)

# --- Coming back: a new clone in this hull ----------------------------------------------
# Nothing outside the ship writes its hull, motion, shake, spin or boost particles to reset
# it; a new game and a relaunch both come through here (Session runs the rest).

## A new game: the ship as the scene builds it. Stats back to base, tank full.
func reset_to_initial_state() -> void:
	_fitted = PackedStringArray()
	FittedParts.clear(self)
	_set_overhang()
	_apply_mass(base_mass)
	drive.fill()
	_reset_flight()
	if ship_polygon:
		ship_polygon.visible = true

## A relaunch after a loss (destroyed, or taken by the Void): the next clone comes up in
## this hull. Fitted upgrades persist (the cloning bay prints the ship's spec),
## and the tank comes up full. A load still on the nose stays out here, where the ship was
## lost.
func relaunch() -> void:
	let_go()
	_reset_flight()
	drive.fill()

## The reserve ran out in flight (Main.go_dark): everything stops working, whatever is on the
## nose drifts off, and the ship is adrift (AdriftState) until the pilot calls for a tow.
func lose_power() -> void:
	let_go_all()
	_towing = true  # adrift it takes no hits: the reserve is gone already
	state_machine.change_state("AdriftState")

func is_adrift() -> bool:
	return state_machine != null and state_machine.current_state is AdriftState

## SRV-7 is towing this ship home (Session.tow): the same clone, so the tank and the spec
## are as they were; only the flight is reset. The load is the tow's to take (let_go first).
func tow_reset() -> void:
	_reset_flight()
	_towing = true

## Home after a tow (Main.tow_home): hits land again.
func tow_done() -> void:
	_towing = false

## Out flying (free flight, carrying, harvesting) and whole: where a run-out reserve gets
## the ship towed (Main). Never docked, landed, in a Gate's berth (a transit rides there)
## or gone.
func can_be_towed() -> bool:
	if is_gone() or _towing or state_machine == null:
		return false
	var current := state_machine.current_state
	return (current is FlyingState and not current is BoardedState) or current is HarvestingState

## Flying inside a derelict (BoardedState): the world outside is frozen.
func is_aboard() -> bool:
	return state_machine != null and state_machine.current_state is BoardedState

## What the prompt under the ship says aboard (BoardedState.prompt: letting go of a
## container), or "".
func aboard_prompt() -> String:
	return (state_machine.current_state as BoardedState).prompt if is_aboard() else ""

## Every flight field back to a ship under control: no hit cooldown, at rest, level, no tumble,
## no shake, the boost plume as built, flying, and processing again (DestroyedState stops
## it). Where the ship then comes up is the spawner's business.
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
