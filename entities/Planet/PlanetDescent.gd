extends Node2D
class_name PlanetDescent

const FAR_FIT_PX := 280.0
const FAR_REF_RADIUS := 6400.0
static var band_inner := 1.1
static var band_outer := 2.0
static var tolerance := 0.6
static var far_pull := 0.0
const SINK_TIME := 3.0
const RISE_PAD := 0.5
const RISE_SPAN := 0.7
const RISE_TIME := 3.0
const MOTES := 900
const MOTES_PER_PX := 0.6
const MIN_MOTES := 60
const MOTE_PX := 3.0
const DEEP_FADE := 1.6
const CARRY_REACH := 1.5
const FAR_PARALLAX := 0.5
const PARALLAX_NEAR := 1.15
const HAZE_FAR := 0.62
const SCRAP_HAZE := 0.55
const FAR_Z := -2
const ORBIT_Z := 1

enum Layer { FAR, ORBIT, RISING, SINKING }

var planet: Planet = null
var layer := Layer.FAR
var depth := 0.0
var in_step := false
var rel_v := Vector2.ZERO
var dust_v := Vector2.ZERO
var dist_ratio := 0.0
var fins := false
var watching := false
var leading := false
var scrap_ring := false
var _sink := 0.0
var _crew_faded := false

var _motes: Array[Vector3] = []
var _rng := RandomNumberGenerator.new()
var _started := false

func _ready() -> void:
	add_to_group(&"planet_descents")
	planet = get_parent() as Planet
	z_index = 1
	if planet == null:
		push_error("PlanetDescent must be a child of a Planet")
		return
	# Must run before anything reads the body's position, planets before their moons.
	process_physics_priority = -9 if planet.is_moon() else -10
	planet.z_as_relative = false
	_rng.seed = hash(planet.planet_name + "#dust")
	for i in MOTES:
		_motes.append(Vector3(_rng.randf() * TAU, pow(_rng.randf(), 1.4), _rng.randf_range(0.6, 1.4)))
	EventBus.planets_restored.connect(restore)
	# Deferred: Planet._ready records the authored radius after this.
	_start.call_deferred()

func _start() -> void:
	_started = true
	_set_layer(Layer.FAR)


static func circular_speed(strength: float, dist: float, ship_mass: float) -> float:
	return sqrt(strength / (maxf(dist, 1.0) * maxf(ship_mass, 0.001)))

static func dust_velocity(offset: Vector2, speed: float, retro: bool) -> Vector2:
	var along := offset.normalized().orthogonal()
	return (-along if retro else along) * speed

static func band_or_default(band: Vector2) -> Vector2:
	return Vector2(band_inner, band_outer) if band == Vector2.ZERO else band

static func band_of(body: Planet) -> Vector2:
	return band_or_default(body.descent_band if body else Vector2.ZERO)

static func in_band(dist: float, body_radius: float, band := Vector2.ZERO) -> bool:
	var lo: float = band_inner if band == Vector2.ZERO else band.x
	var hi: float = band_outer if band == Vector2.ZERO else band.y
	return dist >= body_radius * lo and dist <= body_radius * hi

static func is_in_step(rel_velocity: Vector2, dust_v: Vector2) -> bool:
	return rel_velocity.distance_to(dust_v) <= dust_v.length() * tolerance

static func far_scale(authored: float) -> float:
	if authored <= 0.0:
		return 1.0
	var far := FAR_FIT_PX * sqrt(authored / FAR_REF_RADIUS)
	return minf(far / authored, 1.0)

static func far_scale_of(body: Planet) -> float:
	return minf(far_scale(body.authored_radius()) * body.far_zoom, 1.0)

static func scale_for(d: float, far: float) -> float:
	return pow(far, 1.0 - clampf(d, 0.0, 1.0))

static func carry(offset: Vector2, rel_velocity: Vector2, factor: float) -> Array[Vector2]:
	return [offset * factor, rel_velocity * sqrt(factor)]

static func fins_out(ship: Ship) -> bool:
	return ship.want_strafe_left and ship.want_strafe_right \
		and not ship.want_thrust and not ship.want_reverse_thrust

static func rise_step(sink: float, dt: float) -> float:
	return maxf(sink - dt / RISE_TIME, 0.0)

static func sink_step(sink: float, dt: float) -> float:
	return minf(sink + dt / SINK_TIME, 1.0)

static func starts_sink(step: bool, fins_spread: bool) -> bool:
	return step and fins_spread

static func sink_depth(t: float) -> float:
	return smoothstep(0.0, 1.0, t)

static func rise_from(band_out: float) -> float:
	return band_out + RISE_PAD

static func rise_depth(x: float, from: float) -> float:
	return 1.0 - clampf((x - from) / RISE_SPAN, 0.0, 1.0)

static func pull_for(d: float) -> float:
	return lerpf(far_pull, 1.0, clampf(d, 0.0, 1.0))

static func ring_fade_for(d: float) -> float:
	return pow(clampf(d, 0.0, 1.0), DEEP_FADE)

static func parallax_for(d: float) -> float:
	return lerpf(FAR_PARALLAX, 1.0, clampf(d, 0.0, 1.0))

static func parallax_shift(from_true: Vector2, parallax: float, near: float) -> Vector2:
	var d := from_true.length()
	if d <= 0.0 or parallax >= 1.0:
		return Vector2.ZERO
	var reach := d
	if d > near and near > 0.0:
		reach = near + near * (1.0 - exp(-(d - near) / near))
	return from_true / d * reach * (1.0 - parallax)

static func true_distance(seen: float, parallax: float, near: float) -> float:
	if parallax >= 1.0 or seen <= 0.0:
		return maxf(seen, 0.0)
	var lo := seen
	var hi := seen / parallax + near * 4.0
	for i in 40:
		var mid := (lo + hi) * 0.5
		if mid - parallax_shift(Vector2(mid, 0.0), parallax, near).x < seen:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5

static func haze_for(d: float) -> float:
	return HAZE_FAR * (1.0 - clampf(d, 0.0, 1.0))


func restore() -> void:
	if planet == null:
		return
	var ship := _ship()
	var inside := false
	if ship:
		var dist := ship.global_position.distance_to(planet.global_position)
		var full := planet.authored_radius()
		inside = dist >= full * planet.collision_radius_ratio and dist <= full * band_of(planet).y
	_set_layer(Layer.ORBIT if inside else Layer.FAR)

static func in_orbit(tree: SceneTree) -> PackedStringArray:
	var keys := PackedStringArray()
	for n in tree.get_nodes_in_group(&"planet_descents"):
		var d := n as PlanetDescent
		if d and d.planet and d.layer == Layer.ORBIT:
			keys.append(d.planet.save_key())
	return keys

static func set_orbits(tree: SceneTree, keys: PackedStringArray) -> void:
	for moons in [false, true]:
		for n in tree.get_nodes_in_group(&"planet_descents"):
			var d := n as PlanetDescent
			if d and d.planet and d.planet.is_moon() == moons:
				d._set_layer(Layer.ORBIT if d.planet.save_key() in keys else Layer.FAR)

func _ship() -> Ship:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("ship") as Ship

static func _flying(ship: Ship) -> bool:
	return ship.state_machine != null and ship.state_machine.current_state is FlyingState

func _physics_process(dt: float) -> void:
	if not _started or planet == null:
		return
	in_step = false
	fins = false
	watching = false
	leading = false
	var ship := _ship()
	if ship == null or ship.is_gone():
		_place(null)
		if layer == Layer.RISING:
			_rise(null, dt)
		elif layer == Layer.SINKING:
			_sink_in(null, dt)
		return
	_place(ship)
	var offset := ship.global_position - planet.global_position
	var dist := offset.length()
	var rel := ship.linear_velocity * planet.parallax - planet.linear_velocity
	var flying := _flying(ship)
	watching = dist <= planet.field_radius()
	leading = watching and leads(get_tree(), ship.global_position) == self
	rel_v = rel
	dist_ratio = dist / maxf(planet.radius, 1.0)
	dust_v = dust_velocity(offset, circular_speed(planet._get_gravity_strength(), dist, ship.mass), planet.retrograde)
	if flying and leading and in_band(dist, planet.radius, planet.descent_band):
		in_step = is_in_step(rel, dust_v)
		fins = fins_out(ship)

	if depth > 0.0:
		_fade_crew(pow(1.0 - depth, DEEP_FADE))
		_crew_faded = true

	match layer:
		Layer.FAR:
			if starts_sink(in_step, fins):
				_set_layer(Layer.SINKING)
				_sink_in(ship, dt)
		Layer.SINKING:
			_sink_in(ship, dt)
		Layer.ORBIT:
			if _leaving(ship):
				_set_layer(Layer.RISING)
				_rise(ship, dt)
		Layer.RISING:
			_rise(ship, dt)

func _carried(ship: Ship) -> Ship:
	if ship == null or ship.is_gone() or not _flying(ship):
		return null
	if ship.global_position.distance_to(planet.global_position) > planet.field_radius() * CARRY_REACH:
		return null
	return ship

func _sink_in(ship: Ship, dt: float) -> void:
	_sink = sink_step(_sink, dt)
	depth = sink_depth(_sink)
	_resize(_carried(ship))
	if depth >= 1.0:
		_set_layer(Layer.ORBIT)
		Sfx.play(&"discovery")
		EventBus.action_message_changed.emit(Loc.t(&"HUD_IN_ORBIT") % planet.planet_name.to_upper())

func _leaving(ship: Ship) -> bool:
	if ship == null or ship.is_gone():
		return false
	var dist := ship.global_position.distance_to(planet.global_position)
	if not _flying(ship):
		return dist > planet.field_radius()
	if watching and not leading:
		return false
	return rise_depth(dist / planet.radius, rise_from(band_of(planet).y)) < 1.0

func _rise(ship: Ship, dt: float) -> void:
	_sink = rise_step(_sink, dt)
	depth = sink_depth(_sink)
	_resize(_carried(ship))
	if depth <= 0.0:
		_set_layer(Layer.FAR)

func _resize(ship: Ship) -> void:
	var before := planet.size_scale
	var after := scale_for(depth, _far())
	if is_equal_approx(before, after):
		return
	var offset := ship.global_position - planet.global_position if ship else Vector2.ZERO
	var rel := ship.linear_velocity * planet.parallax - planet.linear_velocity if ship else Vector2.ZERO
	planet.set_size_scale(after)
	_spread_deep()
	if ship == null:
		_place(_ship())
		return
	var moved := carry(offset, rel, after / before)
	put_ship(ship, moved[0], moved[1], ship.global_rotation)

func put_ship(ship: Ship, offset: Vector2, rel_velocity: Vector2, rotation: float) -> void:
	var p := parallax_for(depth)
	var near := planet.field_radius() / p * PARALLAX_NEAR
	var pos := _true_global() + offset.normalized() * true_distance(offset.length(), p, near)
	var was := ship.global_position
	var rid := ship.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(rotation, pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, planet.linear_velocity + rel_velocity / p)
	ship.global_position = pos
	ship.rotation = rotation
	ship.carried(pos - was)
	_place(ship)

func _set_layer(next: Layer) -> void:
	layer = next
	match next:
		Layer.FAR:
			depth = 0.0
			_sink = 0.0
		Layer.ORBIT:
			depth = 1.0
			_sink = 1.0
	planet.set_size_scale(scale_for(depth, _far()))
	_spread_deep()
	_place(_ship())
	planet.ghost = next != Layer.ORBIT
	planet.z_index = ORBIT_Z if next == Layer.ORBIT else FAR_Z
	var core := planet.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if core:
		core.set_deferred(&"disabled", planet.ghost)

func _spread_deep() -> void:
	var grown := planet.size_scale / _far()
	if depth <= 0.0 and _crew_faded:
		_fade_crew(1.0)
		_crew_faded = false
	var back := -planet.parallax_offset
	for child in planet.get_children():
		var node := child as Node2D
		if node == null or (node is Planet and node.has_node("Descent")):
			continue
		var deep := node.is_in_group(&"deep_space")
		if not deep and node.get("_orbital_motion") == null:
			continue
		node.z_as_relative = false
		var rest := _rest(node)
		_put(node, (rest * grown if deep and depth > 0.0 else rest) + back)
		if deep:
			node.modulate.a = 1.0 if depth <= 0.0 else pow(1.0 - depth, DEEP_FADE)

func _place(ship: Ship) -> void:
	if planet == null:
		return
	var p := parallax_for(depth)
	planet.parallax = p
	planet.pull_scale = pull_for(depth)
	planet.ring_fade = ring_fade_for(depth)
	var shift := Vector2.ZERO
	if ship and not ship.is_gone():
		var near := planet.field_radius() / p * PARALLAX_NEAR
		shift = parallax_shift(ship.global_position - _true_global(), p, near)
	planet.parallax_offset = shift
	var parent_shift := planet.parent_planet.parallax_offset if planet.parent_planet else Vector2.ZERO
	_put(planet, _rest(planet) + shift - parent_shift)
	_spread_deep()
	for child in planet.get_children():
		var moon := child as Planet
		var moon_descent := moon.get_node_or_null("Descent") as PlanetDescent if moon else null
		if moon_descent:
			moon_descent._place(ship)
	var visual := planet.get_node_or_null("PlanetVisual")
	if visual:
		visual.set(&"haze", haze_for(depth))
		visual.set(&"turning", 1.0 - depth)

func _true_global() -> Vector2:
	var parent := planet.get_parent() as Node2D
	if parent == null:
		return _rest(planet)
	var parent_shift := planet.parent_planet.parallax_offset if planet.parent_planet else Vector2.ZERO
	return parent.global_position - parent_shift + _rest(planet)

static func _rest(node: Node2D) -> Vector2:
	if not node.has_meta(&"parallax_put") or node.position != node.get_meta(&"parallax_put"):
		node.set_meta(&"parallax_rest", node.position)
	return node.get_meta(&"parallax_rest")

static func _put(node: Node2D, pos: Vector2) -> void:
	_rest(node)
	node.position = pos
	node.set_meta(&"parallax_put", pos)

func _fade_crew(alpha: float) -> void:
	for crew in get_tree().get_nodes_in_group(&"crew_ships"):
		(crew as CanvasItem).modulate.a = alpha

func _far() -> float:
	return far_scale_of(planet)

static func leads(tree: SceneTree, pos: Vector2) -> PlanetDescent:
	var best: PlanetDescent = null
	var best_field := INF
	for n in tree.get_nodes_in_group(&"planet_descents"):
		var d := n as PlanetDescent
		if d == null or d.planet == null:
			continue
		var field := d.planet.field_radius()
		if pos.distance_to(d.planet.global_position) <= field and field < best_field:
			best = d
			best_field = field
	return best

func _process(_dt: float) -> void:
	if not _started or planet == null:
		return
	var ship := _ship()
	if ship == null or ship.global_position.distance_to(planet.global_position) > planet.field_radius() * 2.5:
		if visible:
			visible = false
		return
	visible = true
	if scrap_ring:
		return
	var mass := ship.mass
	var strength := planet._get_gravity_strength()
	var band := band_of(planet)
	for i in _motes.size():
		var m := _motes[i]
		var dist := planet.radius * lerpf(band.x, band.y, m.y)
		var w := circular_speed(strength, dist, mass) / dist
		m.x = wrapf(m.x + (w if planet.retrograde else -w) * _dt, 0.0, TAU)
		_motes[i] = m
	queue_redraw()

func _draw() -> void:
	if planet == null:
		return
	var r := planet.radius
	var ship := _ship()
	var px := 1.0 / ship.camera.zoom.x if ship and ship.camera else 1.0
	var mote := MOTE_PX * px
	var dust := Color(Colors.MUSTARD_PALE.lerp(Colors.SPACE_BG, haze_for(depth) * SCRAP_HAZE), 0.9 if layer != Layer.ORBIT else 0.6)
	var band := band_of(planet)
	for i in (0 if scrap_ring else clampi(int(r * MOTES_PER_PX), MIN_MOTES, MOTES)):
		var m := _motes[i]
		var p := Vector2.from_angle(m.x) * r * lerpf(band.x, band.y, m.y)
		var s := mote * m.z
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), dust)
