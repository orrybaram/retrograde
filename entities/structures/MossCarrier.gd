extends StaticBody2D
class_name MossCarrier

## MOSS's ship, the LUCKY KETTLE, drawn from the user's sketch (2026-12-09). It is a trader, not
## a hauler: a ship that turns up to sell general supplies while the crew is out, an optional
## third-party service SRV-7 doesn't depend on. MOSS (he/him) is a sketchy but lovable pirate who
## loves plants. Stern to bow: an engine block, two mast modules that don't match (an old riveted
## block and a newer rounded pod, bolted together through a striped adapter), each with an orange
## solar panel up and a radiator down, the greenhouse capsule, then the crew capsule with the
## docking cradle under it and a bowsprit. Stays run from the masts to the stern and to the
## bowsprit's tip, lit with round red lights. Pirate marks: a sprout-and-crossbones pennant, a
## patched panel, a mismatched plate on the engine, and the name painted on the crew capsule.
## Design canvas: https://claude.ai/artifact/2QxaicTqQSAEGxeJvbHdM5 ("Your sketch").
##
## It holds station below SRV-7's container strip, on the side away from the cargo bay's hatch
## and the DORSAL ARM, and rides SRV-7's orbit as a part of the ship (a child of SRV-7's scene,
## like its port).
##
## It comes on its days (in_on): calendar day 2, then every 3rd day, while the prologue runs
## and before the storm. Nothing about it is saved: where it is follows from the day and the
## story. When a day of its starts (EventBus.day_started) it waits off out of sight until the
## pilot has left SRV-7 (off the berth and LEAVE_DISTANCE out: on day 2, gone with Dalla),
## then pulls in from off past the tower behind them. It is simply there on a load or a new
## game (EventBus.planets_restored), and is gone when the day ends. While it is in and parked,
## its berth (CarrierBerth, under the crew capsule) takes the ship, and MOSS hails the pilot
## once each visit the first time they come near (HELLO).
##
## Drawn in code in the station's palette, in design units (the sketch's, centred on the spine)
## scaled by SCALE. The plants' layout comes off its own RandomNumberGenerator with a fixed
## seed, never RNG.rng. Only the spine is solid: the ship flies past the panels and radiators.

## The one carrier, found by group.
const GROUP := &"moss_carrier"
## Its berth's group: a docked state asks this to know it is aboard the trader (LandedState).
const BERTH_GROUP := &"trader_berths"
## MOSS's callsign on the crew channel.
const CALLSIGN := "MOSS"
## The name painted on the crew capsule.
const HULL_NAME := "LUCKY KETTLE"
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

## Design units to px.
const SCALE := 1.15

## The ship's parts in design units, bow (+x) to stern, the spine along y = 0.
const ENGINE := Rect2(-190.0, -22.0, 40.0, 44.0)
const NOZZLES: Array[Rect2] = [Rect2(-204.0, -16.0, 14.0, 10.0), Rect2(-204.0, 6.0, 14.0, 10.0)]
## The necks between the modules, as one bar under them.
const SPINE := Rect2(-150.0, -8.0, 204.0, 16.0)
## The old mast module ("01") and its panel, mast and radiator.
const MOD_OLD := Rect2(-136.0, -16.0, 38.0, 34.0)
const PANEL_OLD := Rect2(-136.0, -106.0, 38.0, 78.0)
const RAD_OLD := Rect2(-132.0, 26.0, 30.0, 52.0)
## The striped adapter that bolts the two modules together.
const ADAPTER := Rect2(-99.0, -13.0, 8.0, 26.0)
## The newer mast module, its panel (three folding leaves, top to bottom) and its radiator.
const MOD_NEW := Rect2(-92.0, -14.0, 36.0, 28.0)
const PANEL_NEW: Array[Rect2] = [Rect2(-91.0, -110.0, 34.0, 24.0), Rect2(-91.0, -84.0, 34.0, 24.0),
	Rect2(-91.0, -58.0, 34.0, 24.0)]
const RAD_NEW := Rect2(-88.0, 24.0, 28.0, 46.0)
## The greenhouse capsule (rounded) and the crew capsule.
const GLASS := Rect2(-42.0, -24.0, 86.0, 50.0)
const CREW := Rect2(52.0, -32.0, 102.0, 62.0)
const COLLAR := Rect2(152.0, -26.0, 8.0, 50.0)
## The docking cradle under the crew capsule; the berth is at its middle, underneath.
const CRADLE := Rect2(70.0, 30.0, 62.0, 8.0)
## The bowsprit's two rails, and the stays (from, to).
const SPRIT := [Vector2(160.0, -24.0), Vector2(206.0, -46.0), Vector2(160.0, -19.0), Vector2(206.0, -41.0)]
const STAY_AFT := [Vector2(-136.0, -106.0), Vector2(-190.0, -22.0)]
const STAY_FORE := [Vector2(-56.0, -110.0), Vector2(204.0, -44.0)]
## The round red lights on the stays, stern to bow (they pulse in that order).
const STAY_LIGHTS: Array[Vector2] = [Vector2(-163.0, -64.0), Vector2(-20.0, -100.9),
	Vector2(30.0, -88.2), Vector2(80.0, -75.5), Vector2(130.0, -62.8)]
## Everything drawn, in px about the carrier's middle (flame and pennant included).
const BOUNDS := Rect2(-214.0 * SCALE, -119.0 * SCALE, 422.0 * SCALE, 197.0 * SCALE)
## The berth in px, under the cradle, facing away from SRV-7.
const BERTH_AT := Vector2(101.0 * SCALE, 38.0 * SCALE)
## The plants' fixed seed: the same greenhouse every visit.
const PLANT_SEED := 7
## The pixel font for the painted name and the "01" stencil.
const FONT := preload("res://assets/fonts/kongtext.ttf")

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

## The spine is solid (engine, modules, greenhouse, crew capsule): the ship bumps it as it
## would SRV-7's hull. Panels and radiators are not: the ship flies past them.
func _build_shapes() -> void:
	var rects: Array[Rect2] = [ENGINE, SPINE, MOD_OLD, MOD_NEW, GLASS, CREW, COLLAR]
	for r in rects:
		var s := Rect2(r.position * SCALE, r.size * SCALE)
		var shape := CollisionPolygon2D.new()
		shape.polygon = PackedVector2Array([s.position, Vector2(s.end.x, s.position.y), s.end,
			Vector2(s.position.x, s.end.y)])
		add_child(shape)
		_shapes.append(shape)


## The berth under the cradle, turned to face away from SRV-7.
func _build_berth() -> void:
	_berth = preload("res://entities/structures/CarrierBerth.gd").new()
	_berth.name = "Berth"
	_berth.position = BERTH_AT
	_berth.rotation = PI
	_berth.add_to_group(Dockable.GROUP)
	_berth.add_to_group(BERTH_GROUP)
	add_child(_berth)


## The greenhouse's plants, one every few units along its trough.
func _grow_plants() -> void:
	var rng := RandomNumberGenerator.new()  # its own: never RNG.rng
	rng.seed = PLANT_SEED
	var x := GLASS.position.x + 8.0
	while x < GLASS.end.x - 8.0:
		var h := rng.randf_range(12.0, GLASS.size.y - 14.0)
		_plants.append([x, h, Colors.SIGNAL_GREEN if rng.randf() < 0.55 else Colors.SAGE])
		x += rng.randf_range(5.0, 9.0)


# --- Drawing ----------------------------------------------------------------------------

func _draw() -> void:
	var t := 1.0 - pow(1.0 - arrival, 3.0)
	draw_set_transform(ARRIVE_FROM * (1.0 - t), 0.0, Vector2(SCALE, SCALE))
	draw_line(STAY_AFT[0], STAY_AFT[1], Colors.HULL_LIGHT, 0.8)
	draw_line(STAY_FORE[0], STAY_FORE[1], Colors.HULL_LIGHT, 0.8)
	_draw_old_module()
	_draw_new_module()
	_draw_engine()
	_draw_greenhouse()
	_draw_crew()
	_draw_stay_lights()
	_draw_pennant()


## A plate: the fill, and a rim `w` wide.
func _plate(r: Rect2, fill: Color, rim: Color = Colors.HULL_LIGHT, w: float = 1.2) -> void:
	draw_rect(r, fill)
	draw_rect(r, rim, false, w)


## A rounded box's outline, corner radius `radius`.
func _rounded(r: Rect2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(r.end.x - radius, r.position.y + radius), -PI / 2.0],
		[Vector2(r.end.x - radius, r.end.y - radius), 0.0],
		[Vector2(r.position.x + radius, r.end.y - radius), PI / 2.0],
		[Vector2(r.position.x + radius, r.position.y + radius), PI],
	]
	for c in corners:
		for i in 7:
			pts.append(c[0] + Vector2.from_angle(c[1] + i * PI / 12.0) * radius)
	return pts


func _rounded_plate(r: Rect2, radius: float, fill: Color, rim: Color, w: float) -> void:
	var pts := _rounded(r, radius)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, rim, w)


## A panel of cells `cell` apart, in the junk-sail orange.
func _cells(r: Rect2, cell: Vector2, line: Color, w: float) -> void:
	draw_rect(r, Colors.ORANGE)
	var x := r.position.x + cell.x
	while x < r.end.x - 0.5:
		draw_rect(Rect2(x, r.position.y, w, r.size.y), line)
		x += cell.x
	var y := r.position.y + cell.y
	while y < r.end.y - 0.5:
		draw_rect(Rect2(r.position.x, y, r.size.x, w), line)
		y += cell.y


## The old block: olive and riveted, a heavy two-column panel with struts on a square mast,
## upright radiator ribs, "01" stencilled on.
func _draw_old_module() -> void:
	_cells(PANEL_OLD, Vector2(6.0, 7.0), Colors.MUSTARD_DARK, 0.8)
	draw_rect(Rect2(PANEL_OLD.position.x + 18.0, PANEL_OLD.position.y, 2.0, PANEL_OLD.size.y), Colors.HULL_LIGHT)
	for y in [-80.0, -54.0]:
		draw_rect(Rect2(PANEL_OLD.position.x, y, PANEL_OLD.size.x, 1.6), Colors.HULL_LIGHT)
	# The patch, stitched over a dead cell
	draw_rect(Rect2(-132.0, -78.0, 12.0, 10.0), Colors.MUSTARD_PALE)
	draw_rect(Rect2(-132.0, -78.0, 12.0, 10.0), Colors.MUSTARD_DARK, false, 0.6)
	draw_rect(PANEL_OLD, Colors.HULL_LIGHT, false, 1.8)
	# The mast, top and bottom, with its square joints
	draw_rect(Rect2(-121.0, -28.0, 8.0, 12.0), Colors.HULL_LIGHT)
	_plate(Rect2(-123.0, -26.0, 12.0, 5.0), Colors.HULL_MID, Colors.HULL_LIGHT, 0.8)
	draw_rect(Rect2(-121.0, 18.0, 8.0, 8.0), Colors.HULL_LIGHT)
	_plate(Rect2(-123.0, 20.0, 12.0, 4.0), Colors.HULL_MID, Colors.HULL_LIGHT, 0.8)
	_plate(RAD_OLD, Colors.HULL_DARK, Colors.HULL_LIGHT, 1.6)
	for x in [-127.0, -121.0, -115.0, -109.0]:
		draw_rect(Rect2(x, RAD_OLD.position.y + 2.0, 1.4, RAD_OLD.size.y - 4.0), Color(Colors.ORANGE, 0.55))
	_plate(MOD_OLD, Colors.MUSTARD_DARK, Colors.HULL_LIGHT, 1.6)
	draw_rect(Rect2(MOD_OLD.position.x + 2.0, 10.0, MOD_OLD.size.x - 4.0, 6.0), Colors.HULL_DARK)
	draw_rect(Rect2(-128.0, -8.0, 6.0, 4.0), Color(Colors.YELLOW, 0.85))
	for p in [Vector2(-134.0, -14.0), Vector2(-101.2, -14.0), Vector2(-134.0, 7.0), Vector2(-101.2, 7.0)]:
		draw_rect(Rect2(p, Vector2(1.2, 1.2)), Colors.HULL_LIGHT)
	draw_string(FONT, Vector2(-117.0, 6.0), "01", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Colors.MUSTARD_PALE)


## The newer pod: rounded and pale, a fine-celled panel that folds in three on a thin boom
## and a round gimbal, a finned radiator, and the striped adapter where it meets the old one.
func _draw_new_module() -> void:
	for leaf in PANEL_NEW:
		_cells(leaf, Vector2(4.0, 4.0), Colors.MUSTARD_PALE, 0.5)
		draw_rect(leaf, Colors.MUSTARD_PALE, false, 0.6)
	draw_rect(Rect2(PANEL_NEW[0].position, Vector2(PANEL_NEW[0].size.x, 1.2)), Colors.CREAM)
	for y in [-86.0, -60.0]:
		for x in [-87.0, -64.0]:
			draw_rect(Rect2(x, y, 3.0, 2.0), Colors.CREAM)
	draw_rect(Rect2(-75.0, -34.0, 2.0, 20.0), Colors.MUSTARD_PALE)
	draw_rect(Rect2(-75.0, 14.0, 2.0, 10.0), Colors.MUSTARD_PALE)
	draw_circle(Vector2(-74.0, -27.0), 3.5, Colors.SPACE)
	draw_arc(Vector2(-74.0, -27.0), 3.5, 0.0, TAU, 16, Colors.MUSTARD_PALE, 1.0)
	draw_circle(Vector2(-74.0, -27.0), 1.2, Colors.CREAM)
	draw_circle(Vector2(-74.0, 19.0), 2.2, Colors.SPACE)
	draw_arc(Vector2(-74.0, 19.0), 2.2, 0.0, TAU, 12, Colors.MUSTARD_PALE, 0.8)
	_rounded_plate(RAD_NEW, 3.0, Colors.HULL_DARK, Colors.MUSTARD_PALE, 0.8)
	var y := RAD_NEW.position.y + 5.0
	while y < RAD_NEW.end.y - 4.0:
		draw_rect(Rect2(RAD_NEW.position.x + 3.0, y, RAD_NEW.size.x - 6.0, 0.8), Color(Colors.ORANGE, 0.55))
		y += 5.0
	# The necks under both modules, then the pod
	_plate(SPINE, Colors.HULL_DARK, Colors.HULL_LIGHT, 0.6)
	_rounded_plate(MOD_NEW, 9.0, Colors.HULL_LIGHT, Colors.MUSTARD_PALE, 0.8)
	draw_rect(Rect2(MOD_NEW.position.x + 1.0, 5.0, MOD_NEW.size.x - 2.0, 4.0), Colors.HULL_MID)
	draw_rect(Rect2(MOD_NEW.position.x, -7.0, MOD_NEW.size.x, 1.6), Colors.CREAM)
	for x in [-82.0, -66.0]:
		draw_circle(Vector2(x, -1.0), 2.4, Colors.BLUE_DARK)
		draw_arc(Vector2(x, -1.0), 2.4, 0.0, TAU, 12, Colors.HULL_MID, 0.6)
	_plate(ADAPTER, Colors.HULL_DARK, Colors.HULL_LIGHT, 0.6)
	for i in 5:
		draw_rect(Rect2(ADAPTER.position.x + 0.5, ADAPTER.position.y + 2.0 + i * 5.0, 7.0, 2.0), Color(Colors.MUSTARD, 0.85))


## The engine block, its two nozzles burning while it pulls in and idling after, and the
## mismatched plate bolted on it.
func _draw_engine() -> void:
	var burn := 1.0 - arrival
	var flame := 6.0 + burn * 18.0 + 2.0 * sin(_clock * 23.0) + sin(_clock * 7.0)
	for n in NOZZLES:
		var mid := n.get_center().y
		draw_colored_polygon(PackedVector2Array([Vector2(n.position.x, mid - 3.0),
			Vector2(n.position.x - flame, mid), Vector2(n.position.x, mid + 3.0)]),
			Color(Colors.ORANGE, 0.55 + 0.4 * burn))
		draw_rect(Rect2(n.position.x - flame * 0.4, mid - 1.0, flame * 0.4, 2.0), Colors.YELLOW)
		_plate(n, Colors.HULL_DARK, Colors.HULL_LIGHT, 0.6)
	_plate(ENGINE, Colors.HULL_MID, Colors.HULL_LIGHT, 1.5)
	draw_rect(Rect2(ENGINE.position.x + 2.0, 12.0, ENGINE.size.x - 4.0, 8.0), Colors.HULL_DARK)
	draw_rect(Rect2(-184.0, -18.0, 16.0, 12.0), Colors.MUSTARD_DARK)
	for p in [Vector2(-183.0, -17.0), Vector2(-170.0, -17.0), Vector2(-183.0, -8.0), Vector2(-170.0, -8.0)]:
		draw_rect(Rect2(p, Vector2.ONE), Colors.HULL_LIGHT)


## The glass capsule: plants in a trough under grow lamps, the frame over the glass, and the
## sunshade rail above it.
func _draw_greenhouse() -> void:
	draw_rect(Rect2(-36.0, -28.0, 74.0, 3.0), Colors.MUSTARD_DARK)
	_rounded_plate(GLASS, 14.0, Colors.BLUE_DARK, Colors.BLUE_DARK, 0.1)
	draw_rect(Rect2(GLASS.position.x + 10.0, GLASS.position.y + 1.0, GLASS.size.x - 20.0, 5.0), Color(Colors.YELLOW, 0.2))
	var floor_y := GLASS.end.y - 7.0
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
	draw_rect(Rect2(GLASS.position.x + 6.0, floor_y, GLASS.size.x - 12.0, 5.0), Colors.MUSTARD_DARK)
	for x in [-22.0, 0.0, 22.0]:
		draw_rect(Rect2(x, GLASS.position.y, 1.5, GLASS.size.y), Color(Colors.HULL_LIGHT, 0.55))
	draw_line(Vector2(-30.0, 8.0), Vector2(-18.0, -16.0), Color(Colors.CREAM, 0.18), 1.6)
	var rim := _rounded(GLASS, 14.0)
	rim.append(rim[0])
	draw_polyline(rim, Colors.HULL_LIGHT, 1.8)


## The crew capsule: portholes, the painted name, the bow collar and bowsprit, and the
## docking cradle under it with a port's red and green lamps.
func _draw_crew() -> void:
	_rounded_plate(CREW, 18.0, Colors.HULL_MID, Colors.HULL_LIGHT, 1.8)
	draw_rect(Rect2(62.0, 18.0, 82.0, 8.0), Colors.HULL_DARK)
	for p in [Vector2(70.0, -16.0), Vector2(82.0, -16.0), Vector2(102.0, -8.0), Vector2(114.0, -8.0), Vector2(126.0, -8.0)]:
		draw_circle(p, 3.5, Colors.YELLOW)
	draw_string(FONT, Vector2(60.0, 14.0), HULL_NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Colors.MUSTARD_PALE)
	draw_rect(COLLAR, Colors.HULL_LIGHT)
	draw_rect(COLLAR.grow_individual(-2.0, -4.0, -2.0, -4.0), Colors.HULL_DARK)
	draw_line(SPRIT[0], SPRIT[1], Colors.HULL_LIGHT, 1.6)
	draw_line(SPRIT[2], SPRIT[3], Colors.HULL_LIGHT, 1.6)
	draw_rect(Rect2(204.0, -48.0, 4.0, 9.0), Colors.HULL_LIGHT)
	draw_rect(CRADLE, Colors.HULL_MID)
	var x := CRADLE.position.x + 2.0
	while x < CRADLE.end.x - 2.0:
		draw_line(Vector2(x, CRADLE.end.y), Vector2(x + 6.0, CRADLE.position.y), Colors.HULL_LIGHT, 1.2)
		x += 5.0
	draw_rect(CRADLE, Colors.HULL_LIGHT, false, 0.8)
	draw_circle(Vector2(66.0, 36.0), 3.5, Color(Colors.RUST_RED, _blink(1.4)))
	draw_circle(Vector2(136.0, 36.0), 3.5, Color(Colors.SAGE, _blink(1.9)))


## The stays' round red lights, pulsing one after another from stern to bow.
func _draw_stay_lights() -> void:
	for i in STAY_LIGHTS.size():
		var p := STAY_LIGHTS[i]
		var phase := fposmod(_clock - i * 0.3, 2.2) / 2.2
		var glow := 0.5 + 0.5 * maxf(0.0, 1.0 - absf(phase - 0.12) / 0.3)
		draw_circle(p, 5.0, Color(Colors.RUST_RED, 0.3 * glow))
		draw_circle(p, 2.4, Color(Colors.RUST_RED, glow))
		draw_circle(p, 0.8, Colors.YELLOW)


## The sprout-and-crossbones pennant atop the newer mast.
func _draw_pennant() -> void:
	draw_line(Vector2(-74.0, -110.0), Vector2(-74.0, -119.0), Colors.HULL_LIGHT, 1.2)
	var flag := PackedVector2Array([Vector2(-73.0, -119.0), Vector2(-52.0, -117.0),
		Vector2(-55.0, -113.0), Vector2(-52.0, -109.0), Vector2(-73.0, -110.0)])
	draw_colored_polygon(flag, Colors.HULL_DARK)
	draw_line(Vector2(-69.0, -111.0), Vector2(-61.0, -115.0), Colors.CREAM, 1.0)
	draw_line(Vector2(-69.0, -115.0), Vector2(-61.0, -111.0), Colors.CREAM, 1.0)
	draw_circle(Vector2(-65.0, -116.6), 1.3, Colors.SIGNAL_GREEN)


## A lamp `period` s to a blink, at the carrier's clock: 0.35 to 1.
func _blink(period: float) -> float:
	return lerpf(0.35, 1.0, 0.5 + 0.5 * cos(_clock * TAU / period))
