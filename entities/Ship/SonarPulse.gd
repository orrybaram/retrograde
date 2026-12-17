extends Node2D
class_name SonarPulse

signal pulsed(origin: Vector2)
signal committed(marks: Array[int])

const LIFETIME := 1.0
const START_RADIUS := 6.0
const END_RADIUS := 280.0
const CHARGE_TIME := 1.0
const MIN_CHARGE := 1.0
const MAX_ALPHA := 0.22
const WIDTH := 1.0
const RECHARGE_TIME := 0.8

var sweep := true
var heard := true

var charging := false:
	set(value):
		charging = value
		if not charging:
			# fire() must read _held before this clears it.
			_held = 0.0
var _held := 0.0
var _recharge := 0.0
var chimes_ready := false
var sender := Callable()
var _rings: Array[SonarRing] = []
var realm_override: Node = null
const RINGS_Z := 2
var _ring_layer: Node2D

var flicker := false:
	set(value):
		flicker = value
		if not flicker:
			modulate.a = 1.0
const FLICKER_STEP := 0.06
const FLICKER_DROPOUT := 0.3
var _flicker_left := 0.0
var _flicker_rng := RandomNumberGenerator.new()

func _ready() -> void:
	z_index = -1
	_flicker_rng.randomize()
	_ring_layer = Node2D.new()
	_ring_layer.name = "Rings"
	_ring_layer.z_as_relative = false
	_ring_layer.z_index = RINGS_Z
	_ring_layer.draw.connect(_draw_rings)
	add_child(_ring_layer)

func _process(delta: float) -> void:
	if flicker:
		_flicker_step(delta)
	if charging:
		_held += delta
		queue_redraw()
	if _recharge > 0.0:
		_recharge = maxf(_recharge - delta, 0.0)
		queue_redraw()
		if _recharge <= 0.0 and chimes_ready:
			Sfx.play(&"ping_ready")
	if _rings.is_empty():
		return
	var surfaces := active_surfaces(get_tree(), realm())
	var heard: Array = []
	for ring in _rings:
		ring.age += delta
		ring.advance(surfaces)
		for entry in ring.hear(surfaces):
			heard.append([ring, entry])
	_rings = _rings.filter(func(ring: SonarRing): return not ring.is_done())
	for pair in heard:
		_deliver(pair[0], pair[1])
	queue_redraw()
	if _ring_layer:
		_ring_layer.queue_redraw()

func _flicker_step(delta: float) -> void:
	_flicker_left -= delta
	if _flicker_left > 0.0:
		return
	_flicker_left = FLICKER_STEP * _flicker_rng.randf_range(0.5, 2.0)
	modulate.a = 0.0 if _flicker_rng.randf() < FLICKER_DROPOUT else _flicker_rng.randf_range(0.35, 1.0)

static func active_surfaces(tree: SceneTree, in_realm: Node = null) -> Array[SonarSurface]:
	var out: Array[SonarSurface] = []
	if tree == null:
		return out
	for node in tree.get_nodes_in_group(SonarSurface.GROUP):
		var s := node as SonarSurface
		if s and s.realm() == in_realm and s.is_active() and not out_of_layer(s):
			s.refresh()
			if s.is_active():
				out.append(s)
	return out

static func out_of_layer(node: Node) -> bool:
	if node.get(&"untouchable") == true:
		return true
	var deep := false
	var n := node
	while n != null:
		if n.is_in_group(&"deep_space"):
			deep = true
		elif n.get(&"ghost") is bool and n.has_node(^"Descent"):
			return n.get(&"ghost") != deep
		n = n.get_parent()
	return false

func realm() -> Node:
	if realm_override and is_instance_valid(realm_override):
		return realm_override
	return SonarSurface.realm_of(self) if is_inside_tree() else null

func enter_realm(into: Node) -> void:
	realm_override = into
	_rings.clear()
	charging = false
	queue_redraw()
	if _ring_layer:
		_ring_layer.queue_redraw()

static func listeners_in(tree: SceneTree, in_realm: Node = null) -> Array[Node]:
	var out: Array[Node] = []
	for node in tree.get_nodes_in_group("sonar_listeners"):
		if SonarSurface.realm_of(node) == in_realm and not out_of_layer(node):
			out.append(node)
	return out

func held() -> float:
	return _held

func charge_progress() -> float:
	return clampf(_held / MIN_CHARGE, 0.0, 1.0)

func is_charged() -> bool:
	return _held >= MIN_CHARGE

func recharge_left() -> float:
	return _recharge

func is_recharging() -> bool:
	return _recharge > 0.0

func fire(marks: Array[int] = [], recharges := true) -> void:
	var strength := strength_for(_held)
	var lines := lines_for(_held)
	charging = false
	_recharge = RECHARGE_TIME if recharges else 0.0
	send(strength, MAX_ALPHA, WIDTH, Colors.PRIMARY, marks)
	_rings.back().lines = lines

func send(strength: float, alpha := MAX_ALPHA, width := WIDTH, color := Colors.PRIMARY, marks: Array[int] = []) -> void:
	var from := _sends_from()
	var ring := SonarRing.new(from, strength, END_RADIUS * strength, LIFETIME * strength, START_RADIUS)
	ring.alpha = alpha
	ring.width = width
	ring.color = color
	ring.marks = marks
	ring.sweep = sweep
	if is_inside_tree():
		var here := realm()
		ring.ignore_own_body(active_surfaces(get_tree(), here), self)
		if heard:
			ring.listen(listeners_in(get_tree(), here))
	_rings.append(ring)
	if heard:
		pulsed.emit(from)
		if not marks.is_empty():
			committed.emit(marks)
		EventBus.sonar_pulsed.emit(from)
	queue_redraw()

func _sends_from() -> Vector2:
	if not sender.is_valid() or not is_inside_tree():
		return global_position
	var at: Vector2 = sender.call()
	var steps := maxi(ceili(global_position.distance_to(at) / SENDER_STEP), 1)
	for surface in active_surfaces(get_tree(), realm()):
		if surface.contains(global_position):
			continue
		for i in range(1, steps + 1):
			if surface.contains(global_position.lerp(at, float(i) / steps)):
				return global_position
	return at

const SENDER_STEP := 2.0

func cancel() -> void:
	charging = false
	queue_redraw()

static func strength_for(held_seconds: float) -> float:
	return 1.0 + maxf(held_seconds, 0.0) / CHARGE_TIME

const MAX_LINES := 6
static func lines_for(held_seconds: float) -> int:
	return mini(1 + int(held_seconds / CHARGE_TIME), MAX_LINES)

func _deliver(ring: SonarRing, entry: Dictionary) -> void:
	var listener := instance_from_id(entry.id)
	if listener == null or not is_instance_valid(listener):
		return
	var clarity: float = entry.clarity
	if not ring.marks.is_empty() and listener.has_method("on_procedure"):
		listener.on_procedure(ring.marks)
	elif clarity >= 0.0:
		var answer_strength := long_answer_strength(entry.d0, ring.strength) if entry.far else ring.strength
		listener.on_sonar_touched(answer_strength, clarity)
	else:
		listener.on_sonar_touched(ring.strength)
	if ring.sweep and listener.has_method("on_swept"):
		listener.on_swept()

static func long_answer_strength(distance: float, strength := 1.0) -> float:
	return maxf(strength, distance / (END_RADIUS * SonarEcho.ANSWER_REACH))

static func time_to_reach(distance: float, strength := 1.0) -> float:
	var f := (distance - START_RADIUS) / (END_RADIUS * strength - START_RADIUS)
	if f > 1.0:
		return -1.0
	if f <= 0.0:
		return 0.0
	return (1.0 - sqrt(1.0 - f)) * LIFETIME * strength

func ring_count() -> int:
	return _rings.size()

func widest_ring() -> float:
	var widest := 0.0
	for ring in _rings:
		widest = maxf(widest, ring.radius)
	return widest

func _draw() -> void:
	if _ring_layer == null:
		_draw_rings_on(self)

func _draw_rings() -> void:
	_draw_rings_on(_ring_layer)

func _draw_rings_on(canvas: CanvasItem) -> void:
	if _rings.is_empty():
		return
	canvas.draw_set_transform_matrix(canvas.get_global_transform().affine_inverse())
	for ring in _rings:
		ring.draw(canvas)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
