extends RigidBody2D
class_name Freight

## Something too big for the hold: clamped rigidly to the ship's nose at
## its one Lug and pushed home ahead of it. Let go, it coasts on as the ship was moving -
## same velocity, same heading, plus a slow drift off the nose, losing only a trace of speed
## to DRAG - and gravity never bends its path. While clamped it is not a body of its own:
## Ship.carry folds its mass, inertia and outline into the ship's, and letting go
## (Ship.let_go, or any way out of CarryingState) hands them back.
## Holding `action` with the nose this close to the Lug (px) starts the magnet. Angle and
## speed don't matter: the magnet turns the piece into its pose on the way in.
const MAGNET_RANGE := 25.0
## Once pulling, it keeps pulling out to this far - the ship may drift while it holds.
const MAGNET_HOLD_RANGE := 50.0
## How hard the magnet closes the gap (per second of offset), and its top speeds.
const MAGNET_GAIN := 6.0
const MAGNET_SPEED := 160.0  # px/s, relative to the ship
const MAGNET_SPIN := 4.0     # rad/s
## How close (px) a loose body has to be for a piece in the magnet's pull to pass through it.
const SLIP_MARGIN := 4.0
## Close enough to its pose to clamp.
const SEAT_DISTANCE := 3.0
const SEAT_ANGLE := 0.08
## Loose Freight bleeds off speed at this rate (per second): a trace of drag, far too
## little to notice on an ordinary release, but enough that a piece let go of after a
## long boost slows below the ship's cruise speed in time and can be caught again.
const DRAG := 0.001
## Bumping into a loose piece only hurts the hull above this closing speed (px/s); the
## ship's ordinary knock threshold is far lower. Nudging Freight around is expected.
const KNOCK_DAMAGE_SPEED := 250.0
## The Void cannot take Freight: loose, it is stopped this far (px) inside VoidZone.EDGE_RADIUS.
const VOID_MARGIN := 8.0
const _VOID := preload("res://scripts/VoidZone.gd")
const VOID_STOP_RADIUS := _VOID.EDGE_RADIUS - VOID_MARGIN
## A load still clamped when the Void takes the ship turns up this far inside the edge
## (px; 1 km on the HUD's readout), on the same bearing from the sun.
const VOID_RETURN_DISTANCE := 1000.0
const VOID_RETURN_RADIUS := _VOID.EDGE_RADIUS - VOID_RETURN_DISTANCE

## A test piece: a long mast-like bar with its Lug on one end.
const TEST_OUTLINE := [
	Vector2(-40, -6), Vector2(30, -7), Vector2(40, -4),
	Vector2(40, 4), Vector2(30, 7), Vector2(-40, 6),
]

@export var label := "FREIGHT"
@export var outline := PackedVector2Array(TEST_OUTLINE)
## Where the ship takes hold, in local space, and which way the Lug faces (outward).
@export var lug_position := Vector2(-40, 0)
@export var lug_facing := Vector2.LEFT

## How long the Lug stays lit after a Sweep ring passes over it.
const LUG_GLOW_TIME := 0.6
## A Sweep's answer holds longer: with no ring back, the lit Lug is the whole answer.
const LUG_ANSWER_TIME := 1.6
## The nose within the magnet's reach (FlyingState marks `reach_lit`): the Lug wears a
## pulsing SUCCESS bar over its own, so the pilot sees the clamp would take it now.
const REACH_PULSE_HZ := 2.5
const REACH_WIDTH := 5.0
## How long the whole piece takes to fade from lit back to its own colours once clamped.
const CLAMP_FLASH_TIME := 0.35

## The ship has had hold of this piece. From then on it is never lost from view: let go,
## it is marked on the Chart and tracked. Never touched, it has no mark.
var handled := false

## Which Section of SRV-7 this is (Sections.gd), or "" for any other Freight. A Section
## goes into the Mount with the same id and nowhere else.
var section := ""
## How a Section is drawn over its body (Sections.detail): "" for plain Freight.
var art := ""
## The line round its body.
var edge_color := Colors.HULL_LIGHT
## How far past its centre the arm's claw takes hold (DorsalClaw.half_length), or 0 for its
## outline's far end: a piece whose far side is a hollow is held in the hollow.
var grip_length := 0.0
## Which Component this is (Components.gd), or "" for any other Freight. A Component goes
## home to SRV-7's Cradle, not a Mount.
var component := ""

## How far off (px) a Sweep still gets an answer from it, past where the ring itself
## reaches: faint and broken at the edge, firming up closer (answer_clarity). 0 answers
## only where a ring reaches, like any piece.
var answer_range := 0.0
## Dead to the Sweep until SRV-7's core is cold-started.
var answers_needs_power := false
## How clear (0..1) an answer is from the very edge of `answer_range`.
const FAINTEST_ANSWER := 0.2

## Lodged: held at `lodged_offset` in `lodged_in`'s frame (a new game's Section, floating
## dead beside SRV-7) so it keeps pace with it instead of being left behind as it moves on
## - to the player it just hangs there. The magnet breaks it free. `lodged_in` is set by whoever placed it there
## (Mount.ensure_section), and is not saved; `lodged` and the offset are.
var lodged := false
var lodged_offset := Vector2.ZERO
var lodged_in: Node2D = null
## How fast a lodged piece turns where it hangs (rad/s; 0 holds it still). Set by whoever
## lodged it, each load (Gate.ensure_floater); not saved.
var lodged_spin := 0.0

## Buried in a planet's ground (the SOLAR ARRAY, lying in Rook), or a rock's (GateRock: stone 2
## out past the Veld Gate). The magnet reaches it but
## can't lift it: a ship coupled onto its Lug has to fly away from the ground and keep
## pulling harder than `pull_threshold` for PULL_TIME to tear it free (pull). Saved.
var buried := false
## How hard it holds in the ground, as a share of the Aux's full thrust pointed straight
## out of it (FlyingState.pull_force): under 1 the Aux can tear it free; over 1 only the
## Burn can. Set by the Mount that buried it (Mount.buried_pull_threshold).
const DEFAULT_PULL_THRESHOLD := 0.6
var pull_threshold := DEFAULT_PULL_THRESHOLD
## Seconds of pulling past the threshold that tear it free, and how much slower than that
## the progress drains away when the pull eases off.
const PULL_TIME := 1.3
const PULL_EASE := 0.6
## This piece's own PULL_TIME: a heavier one takes longer to tear out (Components).
var pull_time := PULL_TIME
## 0..1: how far the pull has got. Not saved - a load starts the pull over.
var pull_progress := 0.0
## The pull draws it up out of the ground this far (px) on its way to tearing free. It
## never sinks back: what a pull won stays won.
const PULL_RISE := 18.0
var _risen := 0.0
## Straining at it shakes the camera up to this hard, and throws a puff of dust at the
## ground this often (s) - harder and more often the nearer the pull is to the threshold.
const STRAIN_SHAKE := 2.5
const STRAIN_DUST_EVERY := 0.28
var _strain_dust := 0.0
const BREAK_SHAKE := 7.0

var _collider: CollisionPolygon2D
var _tracking: NodeTrackingTarget
var _visual: Node2D
var _lug_line: Line2D
var _body: Polygon2D
var _edge: Line2D
var _clamp_flash: Tween
var _lug_glow: Tween
var _reach_line: Line2D
## Its blue echo on the minimap (FreightMinimapTarget), while it is in the world's tree.
var _scope_target: FreightMinimapTarget = null

func _init() -> void:
	mass = 3.0  # the ship's own mass, so a clamped test piece halves its acceleration
	gravity_scale = 0.0  # nothing pulls on Freight; it goes where the ship sent it
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = DRAG
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false

func _ready() -> void:
	add_to_group("freight")
	add_to_group("sonar_listeners")
	z_index = 1
	PieceBody.let_bump(self)  # loose Freight knocks ring pieces about as the ship does
	_collider = CollisionPolygon2D.new()
	_collider.name = "Collision"
	_collider.polygon = outline
	add_child(_collider)
	_visual = _build_visual()
	# Clamped, this body is disabled to take it out of physics; its looks must keep
	# running regardless, or an echo, a glow or a punch caught mid-way would freeze there.
	_visual.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_visual)
	EventBus.day_started.connect(_on_day_started)
	_register_scope.call_deferred()

## On the minimap as loose cargo (FreightMinimapTarget). Deferred so a subclass that leaves
## the `freight` group in its own _ready (HoldCrate: the interior's, not the world's) stays
## off the scope, and so the minimap is up. Clamping reparents the piece, so this runs
## again each time it comes back into the tree; the scope keeps one target per piece.
func _register_scope() -> void:
	if not is_inside_tree() or not is_in_group("freight"):
		return
	var minimap := Minimap.get_instance(get_tree())
	if minimap == null:
		return
	if _scope_target == null:
		_scope_target = FreightMinimapTarget.new(self)
	minimap.register_target(_scope_target)

func _enter_tree() -> void:
	if _scope_target:
		_register_scope.call_deferred()

func _exit_tree() -> void:
	if _scope_target and is_inside_tree():
		var minimap := Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(_scope_target)

## Whether the minimap shows it as loose cargo (FreightMinimapTarget): out in space on its
## own, and not buried, lodged far below, or a Section (SectionMinimapTarget has those).
func echoes_on_scope() -> bool:
	return is_loose() and not buried and not _far_hidden and section == ""

## About how far the piece reaches from its middle, world px.
func own_radius() -> float:
	return bounds(outline).size.length() * 0.5

## A new day has carried `lodged_in` somewhere new: a lodged piece goes straight to its
## spot there, rather than being dragged across the gap (and through whatever is in it).
## Loose Freight the story needs stays where it is; lost cargo is gone (is_lost_cargo).
func _on_day_started(_day: int) -> void:
	if is_lost_cargo():
		queue_free()
		return
	if not lodged or not is_instance_valid(lodged_in):
		return
	var spot := Transform2D(global_rotation, lodged_spot())
	global_transform = spot
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, spot)
	linear_velocity = Vector2.ZERO

## Hitstop slows physics: while time is slowed a lodged piece is put straight on its spot
## rather than left closing on it at the slowed rate (the ship keeps pace the same way -
## Ship._process).
func _process(_delta: float) -> void:
	if _reach_line and _reach_line.visible:
		var t := Time.get_ticks_msec() / 1000.0
		_reach_line.modulate.a = 0.55 + 0.45 * absf(sin(t * PI * REACH_PULSE_HZ))
	if lodged and is_instance_valid(lodged_in) and HarvestJuice.is_hitstopped():
		global_position = lodged_spot()
	_sync_far()

## A piece lodged in a body shrunk far below (PlanetDescent) is out of sight and out of reach
## until the body grows back: at full size it would dwarf the little world it sits in.
var _far_hidden := false
var _far_layers := Vector2i.ZERO
## Lodged in something up in deep space (CallowPod, by its group `callow_pods`; SR-7 keeps its
## Sections as they are): as the ship sinks into the body below, the piece fades with its host,
## and is out of reach while the host is (the host empties its own collision layer).
var _deep := false

func _sync_far() -> void:
	var host: Node2D = lodged_in if lodged and is_instance_valid(lodged_in) else null
	var planet := host as Planet
	var far := planet != null and planet.size_scale < 0.999
	var was_deep := _deep
	_deep = host is CollisionObject2D and host.is_in_group(&"callow_pods")
	if _deep:
		modulate.a = host.modulate.a
		far = (host as CollisionObject2D).collision_layer == 0
	elif was_deep:
		modulate.a = 1.0
	if far == _far_hidden:
		return
	_far_hidden = far
	visible = _deep or not far
	if far:
		_far_layers = Vector2i(collision_layer, collision_mask)
		collision_layer = 0
		collision_mask = 0
	else:
		collision_layer = _far_layers.x
		collision_mask = _far_layers.y

## A Sweep ring reaches the Lug (not the middle of the piece): that is the part that answers.
func sonar_point() -> Vector2:
	return lug_global()

## The Lug answers as the ring passes: the coupling alone lights up and fades - no ring back,
## and nothing purple (that is the Titan's). The one exception is a piece that answers from
## far off (`answer_range`): it pings back with a ring as
## strong as the one that reached it, or the answer would never be seen. A `clarity` under 1
## is an answer from past the ring's reach (answer_clarity): fainter, and broken up.
func on_sonar_touched(strength := 1.0, clarity := 1.0) -> void:
	if not _lug_line:
		return
	EventBus.freight_answered.emit()
	Sfx.play(&"echo", clarity)
	if section != "":
		var gs := get_tree().get_first_node_in_group("game_state") as GameState
		if gs:
			gs.find_section(section, "CONTACT")
	if answer_range > 0.0:
		SonarEcho.answer_ping(_visual, lug_position, strength, Colors.PRIMARY, clarity)
	if _lug_glow:
		_lug_glow.kill()
	_lug_line.default_color = Color(Colors.HULL_LIGHT.lerp(Colors.PRIMARY, clarity), 1.0)
	_lug_line.width = 3.0 + 2.0 * clarity
	_lug_glow = _visual.create_tween().set_parallel().set_ease(Tween.EASE_IN)
	_lug_glow.tween_property(_lug_line, "default_color", Colors.HULL_LIGHT, LUG_ANSWER_TIME)
	_lug_glow.tween_property(_lug_line, "width", 3.0, LUG_ANSWER_TIME)

## Whether the clamp would take this piece now (FlyingState.freight_in_reach): the Lug shows it.
var reach_lit := false:
	set(value):
		reach_lit = value
		if _reach_line:
			_reach_line.visible = value

## Whether a Sweep can get an answer from it at all: a piece that needs SRV-7's power is
## dead to it until the core's cold start, and one up in deep space while the ship is in orbit.
func answers_sweep() -> bool:
	if _deep and _far_hidden:
		return false  # up in deep space, the ship in orbit below it
	if not answers_needs_power:
		return true
	return StationPower.is_powered(get_tree().get_first_node_in_group("game_state") as GameState)

## How clearly it answers a ring whose edge dies at `ring_reach` px, sent from `distance`
## px off (SonarPulse): 1 where the ring reaches, 0 where it doesn't answer at all.
func answer_clarity(distance: float, ring_reach: float) -> float:
	if not answers_sweep():
		return 0.0
	return long_answer_clarity(distance, ring_reach, answer_range)

## 1 inside `ring_reach`; past it, out to `answer_reach`, fading from 1 to FAINTEST_ANSWER;
## 0 beyond `answer_reach` (or past the ring when there is none).
static func long_answer_clarity(distance: float, ring_reach: float, answer_reach: float) -> float:
	if distance <= ring_reach:
		return 1.0
	if distance > answer_reach:
		return 0.0
	var t := (distance - ring_reach) / maxf(answer_reach - ring_reach, 0.001)
	return lerpf(1.0, FAINTEST_ANSWER, t)

## A hard knock took it on the ship's nose (Ship.knock_load), the ship flying at `velocity`.
## Nothing by itself; the seed drawer rattles (ScrapBlock).
func knocked(_velocity: Vector2) -> void:
	pass

## The clunk of being clamped or let go: a short punch in scale. `amount` is how far past
## its own size it jolts.
func punch(amount := 0.08) -> void:
	if not _visual:
		return
	_visual.scale = Vector2.ONE * (1.0 + amount)
	_visual.create_tween().tween_property(_visual, "scale", Vector2.ONE, 0.18 + amount) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Clamped: the whole piece lights up - body, outline and Lug - and settles back to its
## own colours, so the moment it takes hold is unmistakable.
func flash_clamped() -> void:
	if not _body:
		return
	if _clamp_flash:
		_clamp_flash.kill()
	if _lug_glow:
		_lug_glow.kill()
	_body.color = body_tint().lerp(Colors.PRIMARY, 0.65)
	_edge.default_color = Colors.CREAM
	_edge.width = 2.0
	_lug_line.default_color = Colors.CREAM
	_lug_line.width = 5.5
	_clamp_flash = _visual.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_clamp_flash.tween_property(_body, "color", body_tint(), CLAMP_FLASH_TIME)
	_clamp_flash.tween_property(_edge, "default_color", edge_color, CLAMP_FLASH_TIME)
	_clamp_flash.tween_property(_edge, "width", 1.0, CLAMP_FLASH_TIME)
	_clamp_flash.tween_property(_lug_line, "default_color", Colors.HULL_LIGHT, CLAMP_FLASH_TIME * 1.4)
	_clamp_flash.tween_property(_lug_line, "width", 3.0, CLAMP_FLASH_TIME * 1.4)

## Let go: just the Lug glints cream and fades - a lighter mark than the clamp's flash.
func flash_released() -> void:
	if not _lug_line:
		return
	if _lug_glow:
		_lug_glow.kill()
	_lug_line.default_color = Colors.CREAM
	_lug_line.width = 5.0
	_lug_glow = _visual.create_tween().set_parallel()
	_lug_glow.tween_property(_lug_line, "default_color", Colors.HULL_LIGHT, LUG_GLOW_TIME)
	_lug_glow.tween_property(_lug_line, "width", 3.0, LUG_GLOW_TIME)

## Spawn a piece into `world` at `pos`, turned to `rot`.
static func spawn(world: Node, pos: Vector2, rot := 0.0, velocity := Vector2.ZERO) -> Freight:
	var f := Freight.new()
	world.add_child(f)
	f.global_position = pos
	f.global_rotation = rot
	f.linear_velocity = velocity
	return f

## Spawn Section `id` into `world` at `pos`, turned to `rot`.
static func spawn_section(world: Node, id: String, pos: Vector2, rot := 0.0) -> Freight:
	var f := Freight.new()
	Sections.apply(f, id)
	world.add_child(f)
	f.global_position = pos
	f.global_rotation = rot
	return f

## Hold this piece `offset` from `body` from now on, until the magnet takes it.
## Where a lodged piece is held (global). `lodged_offset` is in the body's authored frame: a
## planet grown by a descent (PlanetDescent) carries what is lodged in it straight out with its
## ground, the same height over (or depth under) it.
func lodged_spot() -> Vector2:
	return lodged_in.to_global(lodged_offset + _ground_rise())

## How far a grown planet's ground has moved out under the lodged spot (local).
func _ground_rise() -> Vector2:
	var planet := lodged_in as Planet
	if planet == null or is_equal_approx(planet.size_scale, 1.0):
		return Vector2.ZERO
	return lodged_offset.normalized() * Mount.authored_ground_radius(planet) * (planet.size_scale - 1.0)

## Hold at `offset` in `body`'s frame (authored: see lodged_spot). Nothing turns it round the body: like the debris
## around it, it moves only when the day turns and carries `body` somewhere new.
func lodge_in(body: Node2D, offset: Vector2) -> void:
	lodged = true
	lodged_in = body
	lodged_offset = offset

# --- buried ---

func is_buried() -> bool:
	return buried

## Sunk into `planet`'s ground: drawn under the planet's disc, so only what sticks out of
## the ground shows, and never pushing on the planet it is inside. `threshold` > 0 buries
## it holding that hard (pull_threshold); without one it only re-sinks a piece still buried.
func bury_in(planet: Node2D, threshold := 0.0) -> void:
	if threshold > 0.0:
		buried = true
		pull_threshold = threshold
	if not is_buried():
		return
	z_index = 0
	var body := planet as PhysicsBody2D
	if body:
		add_collision_exception_with(body)

## Where it goes into the ground (global): the ground point under the middle of the piece.
## The ground is a planet's, or any host's that has a `ground_radius` (GateRock).
func ground_point() -> Vector2:
	var radius := ground_radius_of(lodged_in)
	if radius <= 0.0:
		return global_position
	var dir := (global_position - lodged_in.global_position).normalized()
	return lodged_in.global_position + dir * radius

## How far out `host`'s ground lies from its centre (px), or 0 when it has none: a planet's
## (Mount.ground_radius), or a host's own `ground_radius()` (GateRock).
static func ground_radius_of(host: Node2D) -> float:
	if not is_instance_valid(host):
		return 0.0
	if host is Planet:
		return Mount.ground_radius(host as Planet)
	if host.has_method("ground_radius"):
		return float(host.call("ground_radius"))
	return 0.0

## One step (`dt` s) of a coupled ship pulling with `force` (FlyingState.pull_force). Past
## `pull_threshold` the pull builds; short of it, it drains. True once it has built all
## the way: the piece is ready to tear free (break_free).
func pull(force: float, dt: float) -> bool:
	if not is_buried():
		return true
	if force >= pull_threshold:
		pull_progress = minf(pull_progress + dt / pull_time, 1.0)
	else:
		pull_progress = maxf(pull_progress - dt / pull_time * PULL_EASE, 0.0)
	if pull_progress > _risen and lodged_in:
		var up := lodged_in.global_transform.basis_xform_inv(ground_point() - lodged_in.global_position).normalized()
		lodged_offset += up * (pull_progress - _risen) * PULL_RISE
		_risen = pull_progress
	return pull_progress >= 1.0

## 0..1: how hard `force` strains it, 1 at the threshold and past it.
func strain_of(force: float) -> float:
	return clampf(force / maxf(pull_threshold, 0.001), 0.0, 1.0)

## A coupled ship straining at it, `amount` 0..1, for `dt` s: it trembles in the ground,
## the ground throws dust, and the camera shakes - all harder the harder it pulls.
func strain(amount: float, dt := 0.0, ship: Ship = null) -> void:
	if not _visual:
		return
	if amount > 0.05:
		Sfx.hold(&"strain", amount)
	var k := amount * amount * 1.8
	var t := Time.get_ticks_msec() / 1000.0
	_visual.position = Vector2(sin(t * 91.0), cos(t * 77.0)) * k if amount > 0.05 else Vector2.ZERO
	if amount <= 0.15:
		_strain_dust = 0.0
		return
	if ship:
		_shake(ship, STRAIN_SHAKE * amount)
	_strain_dust -= dt
	if _strain_dust <= 0.0 and lodged_in:
		_strain_dust = STRAIN_DUST_EVERY * (1.6 - amount)
		var ground := ground_point()
		var outward := (ground - lodged_in.global_position).normalized()
		GroundBreakFX.strain.call_deferred(lodged_in, ground, outward, amount)

## Torn out of the ground: the burst and the scar, and it can be clamped like any piece.
func break_free(ship: Ship) -> void:
	if not is_buried():
		return
	buried = false
	pull_progress = 0.0
	Sfx.play(&"tear_free")
	if _visual:
		_visual.position = Vector2.ZERO
	var planet := lodged_in
	var ground := ground_point()
	var outward := (ground - planet.global_position).normalized() if planet else Vector2.UP
	if planet:
		GroundBreakFX.break_free(planet, ground, outward)
	z_index = 1
	punch(0.15)
	if ship:
		_shake(ship, BREAK_SHAKE)
	# It is still half inside the planet: let it clear before they can touch again
	var body := planet as PhysicsBody2D
	if body:
		part_from(body, 2.5)

static func _shake(ship: Ship, intensity: float) -> void:
	ship.damage_shake_time = 0.35
	ship.damage_shake_current_intensity = intensity

## Spawn a piece with its Lug `gap` px ahead of `ship`'s nose, facing it, moving with it:
## a moment's hold of `action` from clamped.
static func spawn_ahead_of(ship: Ship, gap := 6.0) -> Freight:
	var f := Freight.new()
	ship.get_parent().add_child(f)
	f.place_ahead_of(ship, gap)
	return f

## Put this loose piece with its Lug `gap` px ahead of `ship`'s nose, facing it, moving with it.
func place_ahead_of(ship: Ship, gap := 6.0) -> void:
	lodged = false
	lodged_in = null
	var heading := Vector2.RIGHT.rotated(ship.global_rotation)
	# Turn it so the Lug faces straight back at the nose
	var rot := (-heading).angle() - lug_facing.angle()
	var at := Transform2D(rot, ship.to_global(Ship.NOSE) + heading * gap - lug_position.rotated(rot))
	global_transform = at
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, at)
	linear_velocity = ship.linear_velocity
	angular_velocity = 0.0

## Riding on a ship's nose.
func is_clamped() -> bool:
	return get_parent() is Ship

## Left clamped to an abandoned hull.
func is_aboard_derelict() -> bool:
	return get_parent() is DerelictShip

## A body of its own, out in space: the only kind the magnet can take.
func is_loose() -> bool:
	return not is_clamped() and not is_aboard_derelict()

## The story needs this piece: a Section, a Component, or anything lodged or buried where
## the game put it. Never cleared away when a day ends (ScrapBlock adds its own).
func is_essential() -> bool:
	return section != "" or component != "" or lodged or buried

## Cargo left loose in space that nothing needs (plain scrap, a crate, a test piece): when a
## new day starts it is gone. Not on a nose, not aboard a derelict, and not off in a hold
## or the bay's intake (out of the `freight` group).
func is_lost_cargo() -> bool:
	return is_in_group("freight") and is_loose() and not is_essential()

## Handled and let go: drawn on the Chart as the ship's own mark.
func is_marked() -> bool:
	return handled and is_loose()

## This piece, as something to steer toward. One per piece, so NavSystem can tell it is
## still the one being tracked.
func tracking_target() -> NodeTrackingTarget:
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(self, label, 60.0)
	return _tracking

## Where a clamped piece is headed: a Section's Mount, a Component's Cradle, or home.
func destination() -> TrackingTarget:
	if section != "":
		var mount := Mount.for_section(get_tree(), section)
		if mount:
			return mount.tracking_target()
	elif component != "":
		var cradle := Cradle.find(get_tree())
		if cradle:
			return cradle.tracking_target()
	return NavSystem.home_target()

## Don't collide with `body` for `seconds`: they were touching when they parted.
func part_from(body: PhysicsBody2D, seconds := 0.6) -> void:
	add_collision_exception_with(body)
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(self) and is_instance_valid(body):
			remove_collision_exception_with(body))

## The Void never draws loose Freight in: headed out, it stops at the edge.
func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if lodged and is_instance_valid(lodged_in):
		# Keep pace: close on the lodged spot within the step
		var spot := lodged_spot()
		state.linear_velocity = (spot - state.transform.origin) / maxf(state.step, 0.0001)
		state.angular_velocity = lodged_spin
		return
	var held := held_at_edge(state.transform.origin, state.linear_velocity, VoidZone.sun_position())
	if held.is_empty():
		return
	var t := state.transform
	t.origin = held[0]
	state.transform = t
	state.linear_velocity = Vector2.ZERO
	state.angular_velocity = 0.0

## Whether a loose piece at `pos` moving at `velocity` is stopped by the Void's edge:
## [where it stops], or [] if it goes on. Headed out through the edge from inside, it
## stops just inside it, so nothing can drift or be pushed out. Let go of somewhere past
## the edge, it stops where it is, still headed nowhere, for the ship to come back for.
static func held_at_edge(pos: Vector2, velocity: Vector2, sun: Vector2) -> Array:
	var out := pos - sun
	var d := out.length()
	if d < VOID_STOP_RADIUS or velocity.dot(out) <= 0.0:
		return []
	if d > _VOID.EDGE_RADIUS:
		return [pos]
	return [sun + out / d * VOID_STOP_RADIUS]

## Where a load still clamped when the Void takes its ship at `pos` turns up: on the same
## bearing from the sun, VOID_RETURN_DISTANCE inside the edge.
static func void_return_point(pos: Vector2, sun: Vector2) -> Vector2:
	var out := pos - sun
	return sun + (out.normalized() if out.length() > 0.0 else Vector2.RIGHT) * VOID_RETURN_RADIUS

# --- saving (saved where it is, never respawned or despawned) ---

## This piece as plain data: where it is, how it is moving, and whether it is clamped.
func to_row() -> Dictionary:
	var v := linear_velocity
	var ship := get_parent() as Ship
	if ship:
		v = ship.linear_velocity
	return {
		"x": global_position.x, "y": global_position.y, "rot": global_rotation,
		"vx": v.x, "vy": v.y, "spin": angular_velocity if is_loose() else 0.0,
		"label": label, "handled": handled, "clamped": is_clamped(),
		"section": section, "lodged": lodged, "lodged_x": lodged_offset.x, "lodged_y": lodged_offset.y,
		"buried": buried, "component": component,
		"stacked": ship.stack.find(self) + 1 if ship else 0,
	}

static func from_row(world: Node, row: Dictionary) -> Freight:
	var f := _blank_for(row)
	Sections.apply(f, str(row.get("section", "")))
	Components.apply(f, str(row.get("component", "")))
	f.label = str(row.get("label", f.label))
	f.lodged = bool(row.get("lodged", false))
	f.lodged_offset = Vector2(float(row.get("lodged_x", 0.0)), float(row.get("lodged_y", 0.0)))
	f.buried = bool(row.get("buried", false))  # older saves kept a count of tugs left
	f.handled = bool(row.get("handled", false))
	world.add_child(f)
	f.global_position = Vector2(float(row.get("x", 0.0)), float(row.get("y", 0.0)))
	f.global_rotation = float(row.get("rot", 0.0))
	f.linear_velocity = Vector2(float(row.get("vx", 0.0)), float(row.get("vy", 0.0)))
	f.angular_velocity = float(row.get("spin", 0.0))
	return f

## A blank piece for `row`: a ScrapBlock for a block's row (loaded by path, so Freight
## never names its own subclass's class_name), plain Freight otherwise.
static func _blank_for(row: Dictionary) -> Freight:
	if row.has("scrap_value"):
		return load("res://entities/freight/ScrapBlock.gd").blank_from_row(row)
	return Freight.new()

## Every piece not aboard a derelict (those are saved with their derelict), for saving.
static func snapshot_all(tree: SceneTree) -> Array:
	var rows := []
	for node in tree.get_nodes_in_group("freight"):
		var f := node as Freight
		if f and not f.is_aboard_derelict() and not f.is_queued_for_deletion():
			rows.append(f.to_row())
	return rows

## Put saved pieces back into `world`. Returns the one that was clamped (not yet on any
## ship: the caller clamps it once the ship is in place), or null. A Section `progress`
## holds as seated is part of the station, not Freight: it seats in flight, marking the
## ledger and nothing else, so its row can still be in the save until the next full one.
static func restore_all(world: Node, rows: Array, progress: Progress = null) -> Freight:
	var clamped: Freight = null
	var stacked := {}
	for row in rows:
		if not row is Dictionary:
			continue
		# A Section SRV-7 no longer has (MAST 1, from before the station was rebuilt) is
		# not put back: its Mount is gone, and so is it
		var id := str(row.get("section", ""))
		if id != "" and not Sections.exists(id):
			continue
		if id != "" and progress and progress.holds(Progress.SEATED_SECTIONS, id):
			continue
		# Nor a Component the game no longer has (an old save's Cargo Bay, from when the
		# hauler on Veld still held one)
		var part := str(row.get("component", ""))
		if part != "" and not Components.exists(part):
			continue
		var f := from_row(world, row)
		var place := int(row.get("stacked", 0))
		if place > 0:
			stacked[place] = f  # coupled on in front of the clamped load (Ship.stack)
		elif bool(row.get("clamped", false)) and clamped == null:
			clamped = f
			f.process_mode = Node.PROCESS_MODE_DISABLED  # waits, out of physics, for its ship
	if clamped and not stacked.is_empty():
		# The stack waits with the load and couples back on when it is clamped (Ship._restack)
		var places := stacked.keys()
		places.sort()
		var kept: Array = []
		for place in places:
			var piece: Freight = stacked[place]
			piece.process_mode = Node.PROCESS_MODE_DISABLED
			kept.append(piece)
		clamped.set_meta(STACK_META, kept)
	return clamped

## Take every piece out of the world, including one on the ship's nose: a load or a new
## game replaces them all.
static func clear_all(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group("freight"):
		var f := node as Freight
		if f == null:
			continue
		var ship := f.get_parent() as Ship
		if ship:
			ship.discard_freight()
		f.remove_from_group("freight")  # gone for saves this frame, not just at free
		f.queue_free()

## Where a load's stacked blocks wait while it is off the nose (a save):
## an Array of Freight, front of the stack last, clamped back on with it (Ship._restack).
const STACK_META := &"stack_rest"

## The stack `f` was keeping (STACK_META) won't be clamped back on (no ship took the load):
## its blocks go loose where they are.
static func unpack_stack(f: Freight) -> void:
	if f == null or not is_instance_valid(f) or not f.has_meta(STACK_META):
		return
	for piece in f.get_meta(STACK_META):
		if piece is Freight and is_instance_valid(piece):
			(piece as Freight).process_mode = Node.PROCESS_MODE_INHERIT
	f.remove_meta(STACK_META)

## Whether the magnet draws the ship onto this piece's Lug rather than the piece onto the
## nose (a container in a derelict's hold, HoldCrate): the piece holds still.
func draws_ship_in() -> bool:
	return false

## Whether, loose, it never budges when pushed (a container in a hold): only a clamp moves it.
func stands_fast() -> bool:
	return false

## Where it goes when the ship lets go of it: `fallback` (the ship's own parent, the world)
## for any Freight but a hold's container, which goes back into its hold.
func release_parent(fallback: Node) -> Node:
	return fallback

## Whether another block can couple onto this one's front, or this one onto a stack: only a
## plain ScrapBlock (Ship.stack).
func stacks() -> bool:
	return false

## The Lug facing away from the one it is held by, local: where a stacked block couples on.
func front_lug() -> Vector2:
	return lug_position

## A nose at `nose` (global) is about to take hold: a piece with more than one Lug turns to
## the one it should use (ScrapBlock).
func offer_lug(_nose: Vector2) -> void:
	pass

## Draw the Lug where it is now.
func _redraw_lug() -> void:
	if _lug_line:
		_lug_line.points = _lug_shape()
	if _reach_line:
		_reach_line.points = _lug_shape()

func lug_global() -> Vector2:
	return to_global(lug_position)

func lug_facing_global() -> Vector2:
	return lug_facing.rotated(global_rotation).normalized()

## Is the Lug at `lug` within reach of a nose at `nose` - `reach` px?
static func in_reach(nose: Vector2, lug: Vector2, reach := MAGNET_RANGE) -> bool:
	return nose.distance_to(lug) <= reach

## One step of the magnet pulling this piece toward `target` (a global transform: where it
## rides once clamped) on a carrier moving at `carrier_velocity`. Returns true once it is
## seated and can be clamped.
func magnet_step(target: Transform2D, carrier_velocity: Vector2) -> bool:
	lodged = false
	lodged_in = null
	var gap := target.origin - global_position
	var turn := wrapf(target.get_rotation() - global_rotation, -PI, PI)
	if is_seated(gap, turn):
		end_slip()
		return true
	var pull := magnet_motion(gap, turn)
	linear_velocity = carrier_velocity + pull[0]
	angular_velocity = pull[1]
	_slip_past_loose(pull[0])
	return false

## Loose bodies the magnet's pull lets this piece pass through (_slip_past_loose).
var _slipped: Array[PhysicsBody2D] = []

## The magnet sets the piece's velocity every step: an unstoppable push. A loose body
## between the piece and the nose would be pressed into the ship, and the ship's new
## speed would go into the next step's push, so the ship would speed backwards without
## end. Instead the piece passes through any loose body it is about to touch, moving at
## `pull` (px/s, relative to the carrier). A frozen body can't shove the ship, so the piece
## still stops on it (MagnetSnag lets go).
func _slip_past_loose(pull: Vector2) -> void:
	if not is_inside_tree():
		return
	var rid := get_rid()
	var q := PhysicsShapeQueryParameters2D.new()
	q.collision_mask = collision_mask
	q.exclude = [rid]
	q.margin = SLIP_MARGIN
	q.motion = pull * get_physics_process_delta_time()
	var space := get_world_2d().direct_space_state
	var excepted := get_collision_exceptions()
	for i in PhysicsServer2D.body_get_shape_count(rid):
		q.shape_rid = PhysicsServer2D.body_get_shape(rid, i)
		q.transform = global_transform * PhysicsServer2D.body_get_shape_transform(rid, i)
		for hit in space.intersect_shape(q, 16):
			var body := hit.collider as RigidBody2D
			if body == null or body.freeze or body in excepted or body in _slipped:
				continue
			_slipped.append(body)
			add_collision_exception_with(body)

## The magnet's pull is over (clamped, or let go): what it slipped through is solid to the
## piece again once the two have had `seconds` to clear.
func end_slip(seconds := 0.6) -> void:
	for body in _slipped:
		if is_instance_valid(body):
			part_from(body, seconds)
	_slipped.clear()

## How far this piece is from `target` (as magnet_step takes it): x the gap in px, y the
## turn left in radians. What a MagnetSnag watches for headway.
func magnet_shortfall(target: Transform2D) -> Vector2:
	var gap := target.origin - global_position
	return Vector2(gap.length(), wrapf(target.get_rotation() - global_rotation, -PI, PI))

## The magnet's velocity (relative to the carrier) and spin for a piece `gap` px and
## `turn` radians away from its pose: proportional, capped, and never stalling short.
static func magnet_motion(gap: Vector2, turn: float) -> Array:
	var v := (gap * MAGNET_GAIN).limit_length(MAGNET_SPEED)
	if v.length() < 20.0 and gap.length() > 0.0:
		v = gap.normalized() * minf(20.0, gap.length() * 60.0)  # don't creep the last few px
	var w := clampf(turn * MAGNET_GAIN, -MAGNET_SPIN, MAGNET_SPIN)
	return [v, w]

static func is_seated(gap: Vector2, turn: float) -> bool:
	return gap.length() <= SEAT_DISTANCE and absf(turn) <= SEAT_ANGLE

## Where a clamped piece sits in its carrier's local space: the Lug on `nose`, facing
## straight back along the carrier. The pose is fixed by the Lug, so a piece always
## rides the same way.
static func clamped_pose(lug_pos: Vector2, facing: Vector2, nose: Vector2) -> Transform2D:
	var rot := Vector2.LEFT.angle() - facing.angle()
	return Transform2D(rot, nose - lug_pos.rotated(rot))

## Moment of inertia of a uniform slab over `points`' bounding box, about the origin
## those points are given in. Good enough to make a long piece turn far worse than a
## short one.
static func box_inertia(points: PackedVector2Array, m: float) -> float:
	if points.is_empty():
		return 0.0
	var box := bounds(points)
	return m * (box.size.x * box.size.x + box.size.y * box.size.y) / 12.0 \
		+ m * box.get_center().length_squared()

## The piece's centre of mass in its own space (the middle of its outline's box).
func own_center() -> Vector2:
	return bounds(outline).get_center()

static func bounds(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box

## What is drawn over the body, under its edge and Lug.
func _details() -> Array[Node2D]:
	var out: Array[Node2D] = []
	out.assign(Sections.detail(art, outline))
	return out

## The line the Lug is drawn as.
func _lug_shape() -> PackedVector2Array:
	var across := lug_facing.orthogonal().normalized()
	return PackedVector2Array([lug_position + across * 8.0, lug_position - across * 8.0])

## The colour its body is filled with (Sections.body_color by its art).
func body_tint() -> Color:
	return Sections.body_color(art)

func _build_visual() -> Node2D:
	var root := Node2D.new()
	root.name = "Visual"
	var body := Polygon2D.new()
	body.polygon = outline
	body.color = body_tint()
	root.add_child(body)
	_body = body
	for detail in _details():
		root.add_child(detail)
	var edge := Line2D.new()
	edge.points = outline
	edge.closed = true
	edge.width = 1.0
	edge.default_color = edge_color
	root.add_child(edge)
	_edge = edge
	# The Lug: a flange across the end the ship takes hold of. Scrap has nothing like it.
	var lug := Line2D.new()
	lug.points = _lug_shape()
	lug.width = 3.0
	lug.default_color = Colors.HULL_LIGHT
	root.add_child(lug)
	_lug_line = lug
	var reach := Line2D.new()
	reach.points = lug.points
	reach.width = REACH_WIDTH
	reach.default_color = Colors.SUCCESS
	reach.visible = reach_lit
	root.add_child(reach)
	_reach_line = reach
	return root
