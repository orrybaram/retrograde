extends StaticBody2D
class_name MossCarrier

## MOSS's ship, the LUCKY KETTLE, drawn from the user's sketch (2026-12-09). It is a trader, not
## a hauler: a ship that turns up to sell general supplies while the crew is out, an optional
## third-party service SRV-7 doesn't depend on. MOSS (he/him) is a sketchy but lovable pirate who
## loves plants. Stern to bow: an engine block, two mast modules that don't match (an old riveted
## block and a newer pale one, bolted together through a striped adapter), each with an orange
## solar panel up and a sage radiator down, the greenhouse capsule, then the crew capsule with a
## pilot pad under it and a bowsprit. Its parts are SRV-7's (hard chamfered hulls, its solar
## array, radiators, rings, windows and pad, at its px) in MOSS's own paint. Stays run from the masts to the stern and to the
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
## its berth (CarrierBerth, on the pad under the crew capsule) takes the ship, and MOSS hails the pilot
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
## The old mast module ("01") and its panel, and the newer one and its panel: SRV-7's solar
## array (PowerModule), cut down and in MOSS's orange, on its yoke, joint and boom.
const MOD_OLD := Rect2(-136.0, -16.0, 38.0, 34.0)
const PANEL_OLD := Rect2(-136.0, -112.0, 38.0, 78.0)
const MOD_NEW := Rect2(-92.0, -14.0, 36.0, 28.0)
const PANEL_NEW := Rect2(-91.0, -110.0, 34.0, 76.0)
## Each module's radiator, down: SRV-7's (DriveModule) mount bar and two finned strips, in sage.
const RAD_OLD := Rect2(-137.0, 18.0, 40.0, 58.0)
const RAD_NEW := Rect2(-94.0, 14.0, 40.0, 56.0)
## The striped adapter that bolts the two modules together.
const ADAPTER := Rect2(-99.0, -13.0, 8.0, 26.0)
## The greenhouse capsule and the crew capsule, both chamfered like SRV-7's modules.
const GLASS := Rect2(-42.0, -24.0, 86.0, 50.0)
const CREW := Rect2(52.0, -32.0, 102.0, 62.0)
## SRV-7's module rings (CrewModule's RingAft/RingFore), at each end of the greenhouse and
## the crew capsule's bow.
const RINGS: Array[Rect2] = [Rect2(-47.2, -22.6, 5.2, 45.2), Rect2(44.0, -22.6, 5.2, 45.2)]
const COLLAR := Rect2(154.0, -22.6, 5.2, 45.2)
## The crew capsule's windows, SRV-7's size (StationLights.WINDOW, px), along one deck.
const WINDOW_ROW := "ooo.ooo"
const WINDOW_Y := -14.0
## The pilot pad under the crew capsule: SRV-7's own dock (SpacePort at PilotPad's 0.6),
## turned to face away from SRV-7, on a pedestal.
const PAD_SCALE := 0.6
const PEDESTAL := Rect2(90.0, 29.0, 22.0, 2.4)
## The bowsprit's two rails, and the stays (from, to).
const SPRIT := [Vector2(160.0, -24.0), Vector2(206.0, -46.0), Vector2(160.0, -19.0), Vector2(206.0, -41.0)]
const STAY_AFT := [Vector2(-136.0, -112.0), Vector2(-190.0, -22.0)]
const STAY_FORE := [Vector2(-56.0, -110.0), Vector2(204.0, -44.0)]
## The round red lights on the stays, stern to bow (they pulse in that order).
const STAY_LIGHTS: Array[Vector2] = [Vector2(-163.0, -67.0), Vector2(-20.0, -100.9),
	Vector2(30.0, -88.2), Vector2(80.0, -75.5), Vector2(130.0, -62.8)]
## The panels' and radiators' colours: SRV-7's patterns, MOSS's paint.
const PANEL_FILL := Colors.ORANGE
const PANEL_LINE := Colors.MUSTARD_DARK
const RADIATOR := Color(0.501, 0.564, 0.395, 0.85)  # Colors.SAGE a quarter toward HULL_DARK, at SRV-7's 0.85
## Everything drawn, in px about the carrier's middle (flame and pennant included).
const BOUNDS := Rect2(-214.0 * SCALE, -119.0 * SCALE, 422.0 * SCALE, 197.0 * SCALE)
## The berth in px, under the cradle, facing away from SRV-7.
const BERTH_AT := Vector2(101.0 * SCALE, 38.0 * SCALE)
## SRV-7's px, in design units (line widths, window sizes, the panels' row pitch).
const PX := 1.0 / SCALE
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
# SRV-7's own parts (its .tscn modules) redrawn at its px: hard chamfered hulls, its solar
# array, radiators, rings, windows and pilot pad. MOSS's ship differs in its paint (orange
# panels, sage radiators) and in what it bolts on, not in how its parts are made.

func _draw() -> void:
	var t := 1.0 - pow(1.0 - arrival, 3.0)
	var off := ARRIVE_FROM * (1.0 - t)
	draw_set_transform(off, 0.0, Vector2(SCALE, SCALE))
	draw_line(STAY_AFT[0], STAY_AFT[1], Colors.HULL_LIGHT, PX)
	draw_line(STAY_FORE[0], STAY_FORE[1], Colors.HULL_LIGHT, PX)
	_draw_old_module()
	_draw_new_module()
	_draw_engine()
	_draw_greenhouse()
	_draw_crew()
	_draw_stay_lights()
	_draw_pennant()
	_draw_pad(off)


## A plate: the fill, and a rim `w` px wide.
func _plate(r: Rect2, fill: Color, rim: Color = Colors.HULL_LIGHT, w: float = 1.0) -> void:
	draw_rect(r, fill)
	draw_rect(r, rim, false, w * PX)


## A box with its corners cut `cut` in, as SRV-7's module hulls are.
func _chamfered(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + cut, r.position.y), Vector2(r.end.x - cut, r.position.y),
		Vector2(r.end.x, r.position.y + cut), Vector2(r.end.x, r.end.y - cut),
		Vector2(r.end.x - cut, r.end.y), Vector2(r.position.x + cut, r.end.y),
		Vector2(r.position.x, r.end.y - cut), Vector2(r.position.x, r.position.y + cut)])


## A chamfered plate: the fill and a rim `w` px wide.
func _chamfered_plate(r: Rect2, cut: float, fill: Color, rim: Color, w: float) -> void:
	var pts := _chamfered(r, cut)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, rim, w * PX)


## SRV-7's solar array (PowerModule's SolarArray) in MOSS's orange: rows every 13.64 px, a
## spine down the middle, a rim; then its yoke, round joint and boom down to `hull_y`.
func _solar(r: Rect2, hull_y: float) -> void:
	draw_rect(r, PANEL_FILL)
	var y := r.position.y + 13.64 * PX
	while y < r.end.y - 1.0:
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(PANEL_LINE, 0.9), PX)
		y += 13.64 * PX
	var mid := r.get_center().x
	draw_line(Vector2(mid, r.position.y), Vector2(mid, r.end.y), Color(Colors.HULL_LIGHT, 0.5), 1.5 * PX)
	draw_rect(r, PANEL_LINE, false, PX)
	_plate(Rect2(mid - 4.0 * PX, r.end.y + 10.0 * PX, 8.0 * PX, hull_y - r.end.y - 10.0 * PX), Colors.HULL_DARK)
	_plate(Rect2(r.position.x + 3.0 * PX, r.end.y, r.size.x - 6.0 * PX, 5.0 * PX), Colors.HULL_DARK)
	var joint := Vector2(mid, r.end.y + 6.0 * PX)
	draw_circle(joint, 6.0 * PX, Colors.HULL_DARK)
	draw_arc(joint, 6.0 * PX, 0.0, TAU, 12, Colors.HULL_LIGHT, 1.5 * PX)


## SRV-7's radiator (DriveModule's): a dark mount bar on the hull, then two fin strips 20 px
## wide with a rib every 20 px, in sage.
func _radiator(r: Rect2) -> void:
	var mount := 14.0 * PX
	draw_rect(Rect2(r.position, Vector2(r.size.x, mount)), Colors.HULL_DARK)
	var w := 20.0 * PX
	for x in [r.position.x, r.end.x - w]:
		var strip := Rect2(x, r.position.y + mount, w, r.size.y - mount)
		draw_rect(strip, RADIATOR)
		var y := strip.position.y + 20.0 * PX
		while y < strip.end.y - 1.0:
			draw_line(Vector2(strip.position.x, y), Vector2(strip.end.x, y), Color(Colors.HULL_DARK, 0.6), PX)
			y += 20.0 * PX


## The old block: olive and riveted, a patched panel, "01" stencilled on.
func _draw_old_module() -> void:
	_solar(PANEL_OLD, MOD_OLD.position.y)
	# The patch, stitched over a dead cell
	draw_rect(Rect2(-132.0, -84.0, 12.0, 10.0), Colors.MUSTARD_PALE)
	draw_rect(Rect2(-132.0, -84.0, 12.0, 10.0), PANEL_LINE, false, 0.6)
	_radiator(RAD_OLD)
	_plate(MOD_OLD, Colors.MUSTARD_DARK, Colors.HULL_LIGHT, 1.5)
	draw_rect(Rect2(MOD_OLD.position.x + 2.0, 10.0, MOD_OLD.size.x - 4.0, 6.0), Colors.HULL_DARK)
	draw_rect(Rect2(-128.0, -8.0, 6.0, 4.0), Color(Colors.YELLOW, 0.85))
	for p in [Vector2(-134.0, -14.0), Vector2(-101.2, -14.0), Vector2(-134.0, 7.0), Vector2(-101.2, 7.0)]:
		draw_rect(Rect2(p, Vector2(1.2, 1.2)), Colors.HULL_LIGHT)
	draw_string(FONT, Vector2(-117.0, 6.0), "01", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Colors.MUSTARD_PALE)


## The newer module: pale and chamfered, and the striped adapter where it meets the old one.
func _draw_new_module() -> void:
	_solar(PANEL_NEW, MOD_NEW.position.y)
	_radiator(RAD_NEW)
	# The necks under both modules, then the module
	_plate(SPINE, Colors.HULL_DARK, Colors.HULL_LIGHT, 1.0)
	_chamfered_plate(MOD_NEW, 5.0, Colors.HULL_LIGHT, Colors.MUSTARD_PALE, 1.5)
	draw_rect(Rect2(MOD_NEW.position.x + 1.0, 5.0, MOD_NEW.size.x - 2.0, 4.0), Colors.HULL_MID)
	draw_line(Vector2(MOD_NEW.position.x + 12.0, MOD_NEW.position.y), Vector2(MOD_NEW.position.x + 12.0, 5.0), Colors.HULL_MID, 1.5 * PX)
	draw_line(Vector2(MOD_NEW.end.x - 12.0, MOD_NEW.position.y), Vector2(MOD_NEW.end.x - 12.0, 5.0), Colors.HULL_MID, 1.5 * PX)
	_plate(ADAPTER, Colors.HULL_DARK, Colors.HULL_LIGHT, 1.0)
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
		_plate(n, Colors.HULL_DARK, Colors.HULL_LIGHT, 1.0)
	_chamfered_plate(ENGINE, 5.0, Colors.HULL_MID, Colors.HULL_LIGHT, 2.0)
	draw_rect(Rect2(ENGINE.position.x + 2.0, 12.0, ENGINE.size.x - 4.0, 6.0), Colors.HULL_DARK)
	draw_rect(Rect2(-184.0, -18.0, 16.0, 12.0), Colors.MUSTARD_DARK)
	for p in [Vector2(-183.0, -17.0), Vector2(-170.0, -17.0), Vector2(-183.0, -8.0), Vector2(-170.0, -8.0)]:
		draw_rect(Rect2(p, Vector2.ONE), Colors.HULL_LIGHT)


## The glass capsule: plants in a trough under grow lamps, the frame over the glass, and a
## ring at each end.
func _draw_greenhouse() -> void:
	draw_rect(Rect2(-34.0, -28.0, 70.0, 3.0), Colors.MUSTARD_DARK)
	draw_colored_polygon(_chamfered(GLASS, 9.0), Colors.BLUE_DARK)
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
	var rim := _chamfered(GLASS, 9.0)
	rim.append(rim[0])
	draw_polyline(rim, Colors.HULL_LIGHT, 2.0 * PX)
	for ring in RINGS:
		_plate(ring, Colors.HULL_DARK, Colors.HULL_LIGHT, 1.5)


## The crew capsule (SRV-7's CrewModule: chamfered, dark seams), a deck of SRV-7-sized windows
## burning, the painted name, the bow ring and the bowsprit.
func _draw_crew() -> void:
	_chamfered_plate(CREW, 8.0 * PX, Colors.HULL_MID, Colors.HULL_LIGHT, 2.0)
	var seam := Color(Colors.HULL_DARK)
	for x in [CREW.position.x + CREW.size.x / 3.0, CREW.position.x + CREW.size.x * 2.0 / 3.0]:
		draw_line(Vector2(x, CREW.position.y), Vector2(x, WINDOW_Y - 6.0), seam, 1.5 * PX)
		draw_line(Vector2(x, 0.0), Vector2(x, CREW.end.y), seam, 1.5 * PX)
	draw_line(Vector2(CREW.position.x, 17.0), Vector2(CREW.end.x, 17.0), seam, 1.5 * PX)
	var pitch := (CREW.size.x - 20.0) / float(WINDOW_ROW.length() - 1)
	var size := Vector2(5.0, 6.0) * PX
	for i in WINDOW_ROW.length():
		var at := Vector2(CREW.position.x + 10.0 + i * pitch, WINDOW_Y)
		var r := Rect2(at - size * 0.5, size)
		if WINDOW_ROW[i] == "o":
			draw_rect(r.grow(4.0 * PX), Color(Colors.SUN, 0.08))
			draw_rect(r.grow(1.5 * PX), Color(Colors.SUN, 0.2))
			draw_rect(r, Color(Colors.SUN, 0.9))
		else:
			draw_rect(r, Colors.SPACE_BG)
	draw_string(FONT, Vector2(60.0, 12.0), HULL_NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Colors.MUSTARD_PALE)
	_plate(COLLAR, Colors.HULL_DARK, Colors.HULL_LIGHT, 1.5)
	draw_line(SPRIT[0], SPRIT[1], Colors.HULL_LIGHT, 1.5 * PX)
	draw_line(SPRIT[2], SPRIT[3], Colors.HULL_LIGHT, 1.5 * PX)
	draw_rect(Rect2(204.0, -48.0, 4.0, 9.0), Colors.HULL_LIGHT)
	_plate(PEDESTAL, Colors.HULL_DARK, Colors.HULL_LIGHT, 1.0)


## SRV-7's pilot pad (SpacePort.tscn at PilotPad's 0.6), drawn in px about the berth and turned
## with it: the pad, its five chevrons, and the red and green lamps blinking as a port's do.
func _draw_pad(off: Vector2) -> void:
	var pad_mid := BERTH_AT - Vector2(0.0, 7.0 * PAD_SCALE)
	draw_set_transform(off + pad_mid, PI, Vector2(PAD_SCALE, PAD_SCALE))
	draw_rect(Rect2(-50.0, -7.0, 100.0, 14.0), Colors.HULL_MID)
	var chevron := PackedVector2Array([Vector2(-1, -1), Vector2(-12, 11), Vector2(-5, 11), Vector2(6, -1)])
	for x in [-28.0, -12.0, 4.0, 20.0, 36.0]:
		var pts := PackedVector2Array()
		for q in chevron:
			pts.append(q + Vector2(x, -5.0))
		draw_colored_polygon(pts, Colors.MUSTARD)
	var red := SpacePort.lamp_level(_clock, 1.0)
	var green := SpacePort.lamp_level(_clock, SpacePort.RIGHT_PERIOD)
	draw_rect(Rect2(-54.0, -4.0, 8.0, 8.0), Color(Colors.RUST_RED, red))
	draw_rect(Rect2(46.0, -4.0, 8.0, 8.0), Color(Colors.SAGE, green))
	draw_set_transform(off, 0.0, Vector2(SCALE, SCALE))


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
