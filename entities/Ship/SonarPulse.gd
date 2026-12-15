extends Node2D
class_name SonarPulse

## Sonar resonance: a ring that goes out from the ship when `action` is let go. It
## has to charge for MIN_CHARGE first (its arm slides out meanwhile, PingArm): let go sooner
## and nothing is sent. Past that, the longer the hold the further the one ring reaches -
## with no ceiling, and with nothing but a blink of the arm's head to say so. That is left
## for the player to find. Always on offer - in flight, over a scrap, on the
## ground - so it is the one thing the ship can always do; the states that can't (docked,
## stranded, gone, carrying) say so through ShipState.allows_sonar(), and Ship drives
## `charging` from that every physics tick, firing on release and cancelling a charge the
## key was taken away from. Harvesting is what happens when a ring finds a scrap or a seam;
## puzzles that listen for a ping hook `pulsed` (or EventBus.sonar_pulsed). Rings already
## in flight finish on their own.
##
## The ring is a set of rays (SonarRing) stepped every frame against whatever carries a
## SonarSurface - only big things: the station's hull and art, planets - so it is cut and
## shadowed by what is really there. Debris, scrap and wrecks the size of the ship are too
## small to shape it; the ring passes straight through them. A ring ignores its emitter's own body: a surface it starts
## inside, or the one on whatever the pulse is mounted on (the dish's station).
##
## Things that answer a Sweep join the `sonar_listeners` group with `sonar_point()` (where
## the ring has to reach, global) and `on_sonar_touched(strength)`, which is called the
## moment a ring's edge actually gets there - not when it leaves the ship - with the
## ring's strength, so an answer can match it (SonarEcho.answer_ping). It is only heard
## where the ring still has amplitude there (SonarRing.FIND): something behind a planet or
## the station hears nothing. A listener whose point is inside a solid (a dish or housing
## on the station) hears the ring as it reaches that solid's face. Scrap listens but does not
## answer: a ring only lights it up out of the debris, with one cream echo (ScrapNode.reveal).
##
## A listener with `answer_clarity(distance, ring_reach)` decides for itself whether it
## answers and how clearly (Freight): 0 is silence, even inside the ring. One that answers
## from past the ring's reach hears it as the ring dies - if the ray toward it still carries
## the ring then - and gets `on_sonar_touched(strength, clarity)` with a strength that
## carries its answer back to the ship.
##
## After the ship fires (fire), it can't start charging again for RECHARGE_TIME: its arm is
## stowed meanwhile. Ship skips it near a Procedure device, where Marks are
## laid down in quick taps, and SRV-7's dish (send) never has one.
##
## A pulse only rings in its own realm (SonarSurface.realm_of, or realm_override): the
## ship's, while it flies inside a derelict (Interior), meets that interior's walls and
## listeners and nothing of the world outside; otherwise it meets only the world's.
##
## Round a body the ship can sink into (PlanetDescent) it only rings in the ship's layer
## (out_of_layer): pinged in deep space it passes through the far-below disc and never finds
## its orbital scrap; pinged in orbit it never reaches the station or loose scrap up in
## deep space.
##
## A Commit (Resonance) is a ring that carries Marks. Listeners with `on_procedure(marks)`
## get those instead of `on_sonar_touched` when it reaches them; the rest hear an ordinary ring.

signal pulsed(origin: Vector2)  ## A ring left the ship, from `origin` (global).
signal committed(marks: Array[int])  ## A ring left carrying a Procedure's Marks.

## An ordinary ring (strength 1): how long it lives and how far it reaches.
const LIFETIME := 1.0
const START_RADIUS := 6.0
const END_RADIUS := 280.0
## Every this many seconds held adds another ordinary ring's reach. Uncapped.
const CHARGE_TIME := 1.0
## A Sweep let go before this many seconds of charge sends nothing (Ship._drive_sonar).
const MIN_CHARGE := 1.0
const MAX_ALPHA := 0.22
const WIDTH := 1.0
## After firing, how long before a new charge can start.
const RECHARGE_TIME := 0.8

## A Sweep: the ship's own search. SRV-7's dish sends rings through a pulse of its own with
## this off - they light scrap up like any ring, but nobody was looking (ScrapNode.on_swept).
var sweep := true
## Off, a ring is only seen: no listener hears it, and neither `pulsed` nor
## EventBus.sonar_pulsed is told (a crew ship's ping, CrewShip: it finds no scrap for the
## pilot and wakes no puzzle).
var heard := true

## Set by Ship every physics tick: `action` held somewhere a ping is allowed.
var charging := false:
	set(value):
		charging = value
		if not charging:
			_held = 0.0  # fire() reads it first; anything else is a cancel
var _held := 0.0
## Seconds of recharge left (0: ready).
var _recharge := 0.0
## Sound "ping_ready" as the recharge ends: the player's own Sweep only (Ship turns it on).
var chimes_ready := false
## Where the rings leave from, global, if not this pulse's own place: the ship's PingArm's head.
var sender := Callable()
## Live rings (SonarRing: age, lifetime, radius, color, ...).
var _rings: Array[SonarRing] = []
## The realm this pulse rings in when it isn't the one it sits in: the ship's, while it flies
## inside a derelict (InteriorHost), is that interior. Null: realm_of(self).
var realm_override: Node = null
## Rings draw on their own layer above the station and planets (z RINGS_Z, absolute), so a
## ring is seen breaking against a hull rather than hidden under its art.
const RINGS_Z := 2
var _ring_layer: Node2D

## An exhausted pilot's sonar flickers (Ship sets this from the Cell's reserve): the arm's head and
## the rings drop in and out of sight. Only the picture: a ring still goes as far and
## finds what it finds. Rolled on its own RNG, never RNG.rng.
var flicker := false:
	set(value):
		flicker = value
		if not flicker:
			modulate.a = 1.0
## How often the flicker picks a new brightness, and how often (0..1) it drops out entirely.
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

## Every SonarSurface taking part in `realm` (null: the open world), brought up to date
## with where things are now. One whose outline the update emptied (a door just opened,
## its collision disabled) is left out.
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

## Whether `node` is out of the ship's layer round a body it can sink into (PlanetDescent):
## a piece out of reach (OrbitalNode.untouchable), a body far below (Planet.ghost) and what
## sits on it, or, while the ship is in a body's orbit, what that body holds up in deep space
## (its "deep_space" children: the station). Typed loosely: this class names no Planet.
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

## The realm this pulse rings in (SonarSurface.realm_of): null in the open world.
func realm() -> Node:
	if realm_override and is_instance_valid(realm_override):
		return realm_override
	return SonarSurface.realm_of(self) if is_inside_tree() else null

## Move this pulse into `into` (null: back to where it sits in the tree), dropping any rings
## still out and any charge: what rang on one side never reaches the other.
func enter_realm(into: Node) -> void:
	realm_override = into
	_rings.clear()
	charging = false
	queue_redraw()
	if _ring_layer:
		_ring_layer.queue_redraw()

## Every `sonar_listeners` node in `in_realm` (null: the open world).
static func listeners_in(tree: SceneTree, in_realm: Node = null) -> Array[Node]:
	var out: Array[Node] = []
	for node in tree.get_nodes_in_group("sonar_listeners"):
		if SonarSurface.realm_of(node) == in_realm and not out_of_layer(node):
			out.append(node)
	return out

## How long `action` has been held on this charge, in seconds.
func held() -> float:
	return _held

## How much of MIN_CHARGE this charge has, 0..1.
func charge_progress() -> float:
	return clampf(_held / MIN_CHARGE, 0.0, 1.0)

## Whether this charge has been held long enough to send a ring.
func is_charged() -> bool:
	return _held >= MIN_CHARGE

## Seconds until a new charge can start.
func recharge_left() -> float:
	return _recharge

## Whether a new charge has to wait: the last ring fired less than RECHARGE_TIME ago.
func is_recharging() -> bool:
	return _recharge > 0.0

## Let the charge go as one ring, as strong as it got, carrying `marks` if it is a Commit.
## Then RECHARGE_TIME before the next charge, unless `recharges` is off (Marks).
func fire(marks: Array[int] = [], recharges := true) -> void:
	var strength := strength_for(_held)
	var lines := lines_for(_held)
	charging = false
	_recharge = RECHARGE_TIME if recharges else 0.0
	send(strength, MAX_ALPHA, WIDTH, Colors.PRIMARY, marks)
	_rings.back().lines = lines

## Send one ring worth `strength` ordinary rings, drawn at `alpha` and `width` - the ship's
## own ring by default; SRV-7's dish sends a far bigger, brighter, Titan-purple one
## (CommDish.ping).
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

## `sender`'s place, or this pulse's own when something solid is between the two (the arm's
## head poked into a wall): a ring passes through whatever it starts inside.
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

## How finely the way out to the sender is looked over for something solid, px.
const SENDER_STEP := 2.0

## Drop the charge without a ring: the key was taken for something else.
func cancel() -> void:
	charging = false
	queue_redraw()

## How many ordinary rings' worth of reach a hold of `held` seconds buys.
static func strength_for(held_seconds: float) -> float:
	return 1.0 + maxf(held_seconds, 0.0) / CHARGE_TIME

## How many lines a ping held for `held_seconds` is drawn as: one, and another for each whole
## CHARGE_TIME, to MAX_LINES.
const MAX_LINES := 6
static func lines_for(held_seconds: float) -> int:
	return mini(1 + int(held_seconds / CHARGE_TIME), MAX_LINES)

## A ring reached a listener (SonarRing.hear): it hears it now. A listener freed meanwhile
## is simply skipped. A ring carrying Marks hands them to listeners that take a Procedure.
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

## The strength an answer from `distance` px off, past the reach of a ring of `strength`,
## is sent back with: enough that its ring (SonarEcho.answer_ping) comes back to the ship.
static func long_answer_strength(distance: float, strength := 1.0) -> float:
	return maxf(strength, distance / (END_RADIUS * SonarEcho.ANSWER_REACH))

## Seconds after leaving the ship that a ring of `strength` reaches `distance`; -1 if it
## never does.
static func time_to_reach(distance: float, strength := 1.0) -> float:
	var f := (distance - START_RADIUS) / (END_RADIUS * strength - START_RADIUS)
	if f > 1.0:
		return -1.0
	if f <= 0.0:
		return 0.0
	return (1.0 - sqrt(1.0 - f)) * LIFETIME * strength

## How many rings are in the air right now.
func ring_count() -> int:
	return _rings.size()

## The reach of the widest ring in the air (0 if none).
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
	# Rings stay where they were sent, in the world, whatever the ship does since
	canvas.draw_set_transform_matrix(canvas.get_global_transform().affine_inverse())
	for ring in _rings:
		ring.draw(canvas)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
