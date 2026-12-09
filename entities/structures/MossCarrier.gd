extends StaticBody2D
class_name MossCarrier

## MOSS's carrier: a small tug towing three cargo pods on a cable, the last pod a greenhouse
## with his plants showing through the glass. MOSS (he/him) is the trader: an old hauler who
## loves plants. The carrier holds station off SRV-7's container strip, alongside it on the
## side away from the cargo bay's hatch and the DORSAL ARM, and rides SRV-7's orbit as a part
## of the ship (a child of SRV-7's scene, like its port).
##
## It comes on its days (in_on): calendar day 2, then every 3rd day, while the prologue runs
## and before the storm. Nothing about it is saved: where it is follows from the day and the
## story. When a day of its starts (EventBus.day_started) it waits off out of sight until the
## pilot has left SRV-7 (off the berth and LEAVE_DISTANCE out: on day 2, gone with Dalla),
## then pulls in from off past the tower behind them. It is simply there on a load or a new
## game (EventBus.planets_restored), and is gone when the day ends. While it is in and parked, its berth (CarrierBerth, under the middle pod) takes
## the ship, and MOSS hails the pilot once each visit the first time they come near (HELLO).
##
## Drawn in code in the station's palette; the plants' layout comes off its own
## RandomNumberGenerator with a fixed seed, never RNG.rng.

## The one carrier, found by group.
const GROUP := &"moss_carrier"
## Its berth's group: a docked state asks this to know it is aboard the trader (LandedState).
const BERTH_GROUP := &"trader_berths"
## MOSS's callsign on the crew channel.
const CALLSIGN := "MOSS"
## The calendar day it first comes, and how many days apart its visits are.
const FIRST_DAY := 2
const EVERY := 3

## How long it takes to pull in from ARRIVE_FROM when its day starts (s), and how far off
## (in SRV-7's space) it sets out: out past the tower, low enough to pass under it.
const ARRIVE_TIME := 7.0
const ARRIVE_FROM := Vector2(-1500.0, 320.0)
## How far out (px from the carrier's middle), off any berth, the pilot has to be before the
## carrier pulls in on its day.
const LEAVE_DISTANCE := 900.0
## How close the ship comes (px from the carrier's middle) before MOSS hails it.
const GREET_DISTANCE := 600.0

## The train's parts in its own space, bow (+x) to stern: the tug, the three pods, the last
## one glass. The cable runs along y = 0 from TAIL_X to the tug's hitch.
const TUG := Rect2(170.0, -22.0, 72.0, 44.0)
const CAB := Rect2(194.0, -32.0, 42.0, 10.0)
const NOSE := Rect2(242.0, -12.0, 8.0, 24.0)
const PODS: Array[Rect2] = [
	Rect2(40.0, -26.0, 108.0, 52.0),
	Rect2(-90.0, -26.0, 108.0, 52.0),
	Rect2(-220.0, -26.0, 108.0, 52.0),
]
## Which of PODS is the greenhouse.
const GREENHOUSE := 2
const TAIL_X := -232.0
const HITCH_X := 164.0
## The berth: under the middle pod, facing away from SRV-7.
const BERTH_AT := Vector2(-36.0, 28.0)
## The plants' fixed seed: the same greenhouse every visit.
const PLANT_SEED := 7

## A dev override on the schedule (the dev panel's MOSS row): AUTO keeps to in_on.
enum Force { AUTO, IN, OUT }
static var force := Force.AUTO

## In today (or forced in): shown, solid, and its berth open once parked.
var present := false
## How far the pull-in has got, 0 (at ARRIVE_FROM) to 1 (parked).
var arrival := 1.0
## Its day has started and it is holding off until the pilot leaves (pilot_gone).
var due := false
## The calendar day MOSS last hailed the pilot on (-1: not yet).
var greeted_day := -1

var _berth: Node2D = null
var _shapes: Array[CollisionPolygon2D] = []
var _clock := 0.0
## Each plant in the greenhouse: [x, height, leaf colour].
var _plants: Array[Array] = []


## Whether the carrier is in on calendar `day` with the story at `progress`: day 2, 5, 8 ...,
## while the prologue runs and the storm hasn't hit. The one rule; everything asks this.
static func in_on(day: int, progress: Progress) -> bool:
	if progress == null or not progress.in_prologue() or progress.flagged(Progress.STORM_HIT):
		return false
	return day >= FIRST_DAY and (day - FIRST_DAY) % EVERY == 0


## Which visit `day` is: 0 for the first (day 2), 1 for day 5, and so on.
static func visit(day: int) -> int:
	return maxi(0, (day - FIRST_DAY) / EVERY)


## in_on, with the dev panel's override on top.
static func is_in(day: int, progress: Progress) -> bool:
	match force:
		Force.IN:
			return true
		Force.OUT:
			return false
	return in_on(day, progress)


## The carrier in `tree`, or null.
static func find(tree: SceneTree) -> MossCarrier:
	return tree.get_first_node_in_group(GROUP) as MossCarrier


func _ready() -> void:
	add_to_group(GROUP)
	z_index = 1
	_build_shapes()
	_build_berth()
	_grow_plants()
	EventBus.day_started.connect(_on_day_started)
	EventBus.planets_restored.connect(refresh)
	_apply(false)
	refresh.call_deferred()


## Puts the carrier where today has it: in or out, at once (a load, a new game, the dev panel).
func refresh() -> void:
	due = false
	_set_present(is_in(Calendar.day, _progress()), false)


## Parked off the strip: in, done pulling in, and taking ships.
func is_parked() -> bool:
	return present and arrival >= 1.0


## Skips the rest of a pull-in, parking it now.
func settle() -> void:
	if present and arrival < 1.0:
		arrival = 1.0
		_apply(true)


## The berth (a Dockable), in or not.
func berth() -> Node2D:
	return _berth


## What MOSS says on `day`'s visit when the pilot first comes near (CrewLines.MOSS_HELLO):
## one per visit in turn, the last one from then on.
static func hello(day: int) -> String:
	return CrewLines.MOSS_HELLO[mini(visit(day), CrewLines.MOSS_HELLO.size() - 1)]


func _on_day_started(_day: int) -> void:
	var want := is_in(Calendar.day, _progress())
	due = want and not present and not pilot_gone()
	if not due:
		_set_present(want, true)
	set_process(present or due)


## Whether the pilot is out: off every berth and LEAVE_DISTANCE from here (no ship: out).
func pilot_gone() -> bool:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship == null:
		return true
	if ship.has_method("docked_port") and ship.call("docked_port") != null:
		return false
	return ship.global_position.distance_to(global_position) > LEAVE_DISTANCE


func _set_present(want: bool, pull_in: bool) -> void:
	if want == present:
		return
	present = want
	arrival = 0.0 if want and pull_in else 1.0
	if not want:
		_cast_off_ship()
	_apply(is_parked())


## Shown while in; solid and taking ships only once parked.
func _apply(solid: bool) -> void:
	visible = present
	set_process(present or due)
	for shape in _shapes:
		shape.set_deferred(&"disabled", not solid)
	queue_redraw()


## Leaving with the ship still on the berth (only a dev day jump does that: REST isn't
## offered aboard): the ship is let go where it is.
func _cast_off_ship() -> void:
	if not is_inside_tree():
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship == null or not ship.has_method("docked_port") or ship.call("docked_port") != _berth:
		return
	var machine: Object = ship.get("state_machine")
	if machine and machine.has_method("change_state"):
		machine.change_state("FlyingState")


func _process(delta: float) -> void:
	if due:
		if not pilot_gone():
			return
		due = false
		_set_present(true, true)
	_clock += delta
	if arrival < 1.0:
		arrival = minf(1.0, arrival + delta / ARRIVE_TIME)
		if arrival >= 1.0:
			_apply(true)
	_greet()
	queue_redraw()


## MOSS hails the pilot once a visit, the first time they come near while it is parked.
func _greet() -> void:
	if not is_parked() or greeted_day == Calendar.day:
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship == null or ship.global_position.distance_to(global_position) > GREET_DISTANCE:
		return
	greeted_day = Calendar.day
	RobotRadio.crew(CALLSIGN, hello(Calendar.day))


func _progress() -> Progress:
	if not is_inside_tree():
		return null
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs.progress if gs else null


# --- Building ---------------------------------------------------------------------------

## The tug and each pod are solid: the ship bumps them as it would SRV-7's hull.
func _build_shapes() -> void:
	var rects: Array[Rect2] = [TUG.merge(CAB)]
	rects.append_array(PODS)
	for r in rects:
		var shape := CollisionPolygon2D.new()
		shape.polygon = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(r.position.x, r.end.y)])
		add_child(shape)
		_shapes.append(shape)


## The berth under the middle pod, turned to face away from SRV-7.
func _build_berth() -> void:
	_berth = preload("res://entities/structures/CarrierBerth.gd").new()
	_berth.name = "Berth"
	_berth.position = BERTH_AT
	_berth.rotation = PI
	_berth.add_to_group(Dockable.GROUP)
	_berth.add_to_group(BERTH_GROUP)
	add_child(_berth)


## The greenhouse's plants, one every few px along its trough, taller toward the middle.
func _grow_plants() -> void:
	var rng := RandomNumberGenerator.new()  # its own: never RNG.rng
	rng.seed = PLANT_SEED
	var glass := _glass()
	var x := glass.position.x + 5.0
	while x < glass.end.x - 4.0:
		var h := rng.randf_range(10.0, glass.size.y - 6.0)
		_plants.append([x, h, Colors.SIGNAL_GREEN if rng.randf() < 0.6 else Colors.SAGE])
		x += rng.randf_range(6.0, 10.0)


func _glass() -> Rect2:
	var pod := PODS[GREENHOUSE]
	return Rect2(pod.position.x + 6.0, pod.position.y + 5.0, pod.size.x - 12.0, pod.size.y - 15.0)


# --- Drawing ----------------------------------------------------------------------------

func _draw() -> void:
	var t := 1.0 - pow(1.0 - arrival, 3.0)
	draw_set_transform(ARRIVE_FROM * (1.0 - t))
	# The cable first, under everything, from the stern pod's tail to the tug's hitch
	draw_rect(Rect2(TAIL_X, -1.0, HITCH_X - TAIL_X, 2.0), Colors.HULL_LIGHT)
	for i in PODS.size():
		_draw_pod(PODS[i], i)
	_draw_tug()
	_draw_berth()


## A hull box: a light rim, the fill, and a dark band along its underside.
func _box(r: Rect2, fill: Color) -> void:
	draw_rect(r, Colors.HULL_LIGHT)
	draw_rect(r.grow(-2.0), fill)
	draw_rect(Rect2(r.position.x + 2.0, r.end.y - 8.0, r.size.x - 4.0, 6.0), Colors.HULL_DARK)


func _draw_pod(r: Rect2, i: int) -> void:
	# Couplers at both ends, where the cable takes hold
	draw_rect(Rect2(r.position.x - 5.0, -5.0, 5.0, 10.0), Colors.HULL_MID)
	draw_rect(Rect2(r.end.x, -5.0, 5.0, 10.0), Colors.HULL_MID)
	if i == GREENHOUSE:
		_draw_greenhouse(r)
		return
	_box(r, Colors.HULL_MID if i == 0 else Colors.HULL_DARK)
	var rib := Colors.HULL_DARK if i == 0 else Colors.HULL_MID
	var x := r.position.x + 14.0
	while x < r.end.x - 8.0:
		draw_rect(Rect2(x, r.position.y + 4.0, 2.0, r.size.y - 12.0), rib)
		x += 18.0
	# A stencilled number plate, and a lamp on the top corner
	draw_rect(Rect2(r.position.x + 6.0, r.position.y + 6.0, 6.0, 4.0), Colors.MUSTARD_DARK)
	draw_rect(Rect2(r.end.x - 8.0, r.position.y - 3.0, 3.0, 3.0), Color(Colors.ORANGE, _blink(1.7 + i * 0.4)))


func _draw_greenhouse(r: Rect2) -> void:
	_box(r, Colors.HULL_MID)
	var glass := _glass()
	draw_rect(glass, Colors.BLUE_DARK)
	# Grow lamps: a warm wash along the top of the glass
	draw_rect(Rect2(glass.position, Vector2(glass.size.x, 6.0)), Color(Colors.YELLOW, 0.12))
	var floor_y := glass.end.y
	var stem := Colors.mix(Colors.SAGE, Colors.HULL_DARK, 0.45)
	for p in _plants:
		var x: float = p[0]
		var h: float = p[1]
		var leaf: Color = p[2]
		draw_rect(Rect2(x, floor_y - h, 1.5, h), stem)
		var y := 3.0
		var side := -1.0
		while y < h:
			draw_rect(Rect2(x + (2.0 if side > 0.0 else -3.0), floor_y - y - 2.0, 3.0, 2.5), leaf)
			side = -side
			y += 4.0
		draw_rect(Rect2(x - 1.0, floor_y - h - 2.0, 3.5, 3.0), leaf)
	# The trough the plants stand in
	draw_rect(Rect2(glass.position.x, floor_y - 3.0, glass.size.x, 3.0), Colors.MUSTARD_DARK)
	# The frame over the glass, and a glint across it
	var x := glass.position.x + 24.0
	while x < glass.end.x - 4.0:
		draw_rect(Rect2(x, glass.position.y, 2.0, glass.size.y), Color(Colors.HULL_LIGHT, 0.55))
		x += 24.0
	draw_line(glass.position + Vector2(8.0, glass.size.y * 0.55), glass.position + Vector2(22.0, 2.0),
		Color(Colors.CREAM, 0.18), 2.0)


func _draw_tug() -> void:
	# The thrusters aft, above and below the hitch, burning while it pulls in and idling after
	var burn := 1.0 - arrival
	var flame := 4.0 + burn * 16.0 + 2.0 * sin(_clock * 23.0) + sin(_clock * 7.0)
	for y in [-18.0, 10.0]:
		draw_rect(Rect2(TUG.position.x - 8.0, y, 8.0, 8.0), Colors.HULL_DARK)
		draw_rect(Rect2(TUG.position.x - 8.0 - flame, y + 2.0, flame, 4.0), Color(Colors.ORANGE, 0.55 + 0.4 * burn))
		draw_rect(Rect2(TUG.position.x - 8.0 - flame * 0.4, y + 3.0, flame * 0.4, 2.0), Colors.YELLOW)
	draw_rect(Rect2(HITCH_X, -3.0, TUG.position.x - HITCH_X, 6.0), Colors.HULL_LIGHT)
	_box(TUG, Colors.HULL_MID)
	_box(CAB, Colors.HULL_MID)
	draw_rect(NOSE, Colors.HULL_LIGHT)
	# The cab's windows, lit, and a row of ports along the hull
	var x := CAB.position.x + 5.0
	while x < CAB.end.x - 6.0:
		draw_rect(Rect2(x, CAB.position.y + 3.0, 5.0, 3.0), Colors.YELLOW)
		x += 8.0
	x = TUG.position.x + 10.0
	while x < TUG.end.x - 6.0:
		draw_rect(Rect2(x, -6.0, 3.0, 2.0), Color(Colors.YELLOW, 0.8))
		x += 9.0
	# Running lights at the bow, red over green
	draw_rect(Rect2(NOSE.position.x - 3.0, TUG.position.y - 2.0, 3.0, 3.0), Color(Colors.RUST_RED, _blink(1.1)))
	draw_rect(Rect2(NOSE.position.x - 3.0, TUG.end.y - 1.0, 3.0, 3.0), Color(Colors.SIGNAL_GREEN, _blink(1.3)))


## The docking collar under the middle pod, with a port's red and green lamps.
func _draw_berth() -> void:
	draw_rect(Rect2(BERTH_AT.x - 18.0, BERTH_AT.y - 3.0, 36.0, 5.0), Colors.HULL_LIGHT)
	for i in 4:
		draw_rect(Rect2(BERTH_AT.x - 14.0 + i * 8.0, BERTH_AT.y - 2.0, 4.0, 3.0), Colors.MUSTARD)
	draw_rect(Rect2(BERTH_AT.x - 22.0, BERTH_AT.y - 3.0, 4.0, 4.0), Color(Colors.RUST_RED, _blink(1.0)))
	draw_rect(Rect2(BERTH_AT.x + 18.0, BERTH_AT.y - 3.0, 4.0, 4.0), Color(Colors.SAGE, _blink(1.23)))


## A lamp `period` s to a blink, at the carrier's clock: 0.35 to 1.
func _blink(period: float) -> float:
	return lerpf(0.35, 1.0, 0.5 + 0.5 * cos(_clock * TAU / period))
