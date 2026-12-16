extends StaticBody2D
class_name MossCarrier

## MOSS's ship, the LUCKY KETTLE, drawn from the user's sketch (2026-12-09). It is a trader, not
## a hauler: a ship that turns up to sell general supplies while the crew is out, an optional
## third-party service SRV-7 doesn't depend on. MOSS (he/him) is a sketchy but lovable pirate who
## loves plants. Stern to bow: an engine block, two mast modules that don't match (an old olive
## block "03" with a short panel and an antenna, and a newer pale one with a tall panel), each
## with an orange solar panel up and a radiator down, the greenhouse capsule (a jungle under
## hazy glass), then the crew capsule with a pilot pad under it and a bowsprit. Every joint, and
## the bow, is the same standard coupling (SRV-7's DockingAdapter). Its parts are SRV-7's (hard chamfered
## hulls, its solar array, radiators, couplings, windows and pad, at its px) in MOSS's own paint.
## Stays run from the engine's anchor lug up to the antenna, across to the tall panel and down
## to the bowsprit's tip, lit with round red lights. Pirate marks: a sprout-and-crossbones
## painted on the bow, a solar cell missing from the old panel, a mismatched plate on the engine.
## Design canvas: https://claude.ai/artifact/2QxaicTqQSAEGxeJvbHdM5 ("As built").
##
## It holds station high over SRV-7, its berth straight up from the pilot's pad, and rides
## SRV-7's orbit as a part of the ship (a child of SRV-7's scene, like its port). It is above
## every way in to the two cargo bays and the DORSAL ARM, and above the lane the crew's tows
## come home along (CrewShip.BAY_APPROACH), so nobody hauling has to fly round it.
##
## It comes on its days (in_on): calendar day 2, then every 3rd day, while the prologue runs
## and before the storm. Nothing about it is saved: where it is follows from the day and the
## story. It comes and goes in the dark between days (EventBus.day_started, inside REST's fade):
## on its day it is already parked when the pilot wakes, as on a load or a new game
## (EventBus.planets_restored), and it is gone when the day ends. While it is in, its berth
## (CarrierBerth, on the pad under the crew capsule) takes the ship, and MOSS hails the pilot
## once each visit, the first time they are out and near (HELLO).
##
## The stone that held his hatch open, chunk STONE_3 of the Veld Gate, is put out off the berth
## once he has traded it for the seeds (ensure_stone). It hangs there whether he is in or not.
##
## Drawn in code in the station's palette, in design units (the canvas's, centred on the spine)
## scaled by SCALE, on three layers: the back (stays, modules, engine), the greenhouse (built
## once and never redrawn: its jungle is a few thousand leaves) and the front (couplings, crew
## capsule, lights, pad). The jungle's layout comes off its own RandomNumberGenerator with a
## fixed seed, never RNG.rng. Only the hulls are solid: the ship flies past the panels and
## radiators.

## The one carrier, found by group.
const GROUP := &"moss_carrier"
## Its berth's group: a docked state asks this to know it is aboard the trader (LandedState).
const BERTH_GROUP := &"trader_berths"
## MOSS's callsign on the crew channel.
const CALLSIGN := "MOSS"
## The calendar day it first comes, and how many days apart its visits are.
const FIRST_DAY := 2
const EVERY := 3

## How close the ship comes (px from the carrier's middle) before MOSS hails it: SRV-7's pads are
## inside it, so a pilot setting off hears from him while he is still off the top of the screen.
const GREET_DISTANCE := 900.0

## Design units to px.
const SCALE := 1.15

## The ship's parts in design units, bow (+x) to stern, the spine along y = 0.
const ENGINE := Rect2(-196.0, -22.0, 40.0, 44.0)
## Two thin, tall nozzles; their flames are FLAME_HALF tall either side of the nozzle's middle.
const NOZZLES: Array[Rect2] = [Rect2(-199.5, -18.0, 3.5, 14.0), Rect2(-199.5, 4.0, 3.5, 14.0)]
const FLAME_HALF := 4.5
## The anchor lug on the engine's top that the aft stay ties to, and its eye.
const LUG := Rect2(-188.5, -25.0, 5.0, 3.0)
const LUG_EYE := Vector2(-186.0, -26.0)
## The old mast module ("03") with its short panel, and the newer one with its tall panel:
## SRV-7's solar array (PowerModule), cut down and in MOSS's orange, on its yoke, joint and boom.
const MOD_OLD := Rect2(-144.0, -16.0, 38.0, 34.0)
const PANEL_OLD := Rect2(-144.0, -84.0, 38.0, 50.0)
const MOD_NEW := Rect2(-94.0, -14.0, 36.0, 28.0)
const PANEL_NEW := Rect2(-93.0, -112.0, 34.0, 78.0)
## Each module's radiator, down: SRV-7's (DriveModule) mount bar and two finned strips.
const RAD_OLD := Rect2(-145.0, 18.0, 40.0, 58.0)
const RAD_NEW := Rect2(-96.0, 14.0, 40.0, 76.0)
## The antenna on the old panel (SRV-7's: a thin mast with crossbars and a lamp at its tip):
## its x, foot and tip, its crossbars (y, half width), and the collar the stays tie to.
const ANTENNA_X := -125.0
const ANTENNA_FOOT := -84.0
const ANTENNA_TIP := -133.5
const ANTENNA_BARS: Array[Vector2] = [Vector2(-96.0, 3.6), Vector2(-107.0, 2.8),
	Vector2(-117.0, 2.4), Vector2(-129.0, 2.0)]
const ANTENNA_COLLAR := Rect2(-126.5, -125.6, 3.0, 2.2)
## The standard coupling (SRV-7's DockingAdapter, scaled) at every joint and on the bow, where
## the bowsprit roots: where each starts.
const COUPLINGS: Array[float] = [-156.0, -106.0, -58.0, 40.0, 154.0]
const COUPLING := Vector2(12.0, 26.0)
## The greenhouse capsule and the crew capsule, both chamfered like SRV-7's modules.
const GLASS := Rect2(-46.0, -24.0, 86.0, 50.0)
const GLASS_CUT := 9.0
const CREW := Rect2(52.0, -32.0, 102.0, 62.0)
## The crew capsule's windows, SRV-7's size (StationLights.WINDOW, px), along one deck.
const WINDOW_ROW := "ooo.ooo"
const WINDOW_Y := -14.0
## The sprout-and-crossbones painted on the crew capsule's bow panel, and its scale.
const EMBLEM_AT := Vector2(137.0, 4.0)
const EMBLEM_SCALE := 0.6
## The pilot pad under the crew capsule: SRV-7's own dock (SpacePort at PilotPad's 0.6),
## turned to face down at SRV-7, on a pedestal.
const PAD_SCALE := 0.6
## The pad's solid box in its own px, as SpacePort.tscn's: a little inside what is drawn, so a
## docked ship's tail sits on the pad without pushing on it.
const PAD_SOLID := Vector2(100.0, 10.0)
## Half the pad's drawn depth, in its own px: its middle is this far in from BERTH_AT.
const PAD_HALF_DEPTH := 7.0
const PEDESTAL := Rect2(90.0, 29.0, 22.0, 2.4)
## The bowsprit's two rails, off the bow coupling's face, and the stays (from, to): engine lug to the
## antenna, the antenna across to the tall panel, the tall panel to the bowsprit's tip.
const SPRIT := [Vector2(166.0, -12.0), Vector2(206.0, -46.0), Vector2(166.0, -7.0), Vector2(206.0, -41.0)]
const STAYS := [
	[Vector2(-125.0, -124.5), Vector2(-186.0, -25.5)],
	[Vector2(-125.0, -124.5), Vector2(-93.0, -112.5)],
	[Vector2(-59.0, -112.0), Vector2(204.0, -44.0)],
]
## The round red lights on the stays, stern to bow (they pulse in that order).
const STAY_LIGHTS: Array[Vector2] = [Vector2(-145.33, -91.5), Vector2(-165.67, -58.5),
	Vector2(-20.0, -101.9), Vector2(30.0, -89.0), Vector2(80.0, -76.1), Vector2(130.0, -63.1)]
## The panels' and radiators' colours: SRV-7's patterns, MOSS's paint (the orange dulled).
const PANEL_FILL := Color(0.659, 0.439, 0.290)  # #A8704A
const PANEL_LINE := Colors.MUSTARD_DARK
const RADIATOR := Color(Colors.HULL_LIGHT, 0.85)  # SRV-7's
## Everything drawn, in px about the carrier's middle (idle flames and antenna lamp included).
const BOUNDS := Rect2(-210.0 * SCALE, -137.0 * SCALE, 418.0 * SCALE, 227.0 * SCALE)
## The berth in px, on the pad's outer face, facing down at SRV-7.
const BERTH_AT := Vector2(101.0 * SCALE, 38.0 * SCALE)
## Where his stone hangs once traded (px about the carrier's middle), and how it is turned: off
## the bow, beside the berth, its Lug down toward the way out. Clear of the hulls, the panels, the
## way out and the crew's towing lane below, and over 600 px from either of SRV-7's bays, so it is
## out of a bay's sight where it hangs.
const STONE_AT := Vector2(340.0, 40.0)
const STONE_TURN := -PI / 4.0
## SRV-7's px, in design units (line widths, window sizes, the panels' row pitch).
const PX := 1.0 / SCALE
## The jungle's fixed seed: the same greenhouse every visit.
const PLANT_SEED := 23
## The pixel font for the "03" stencil.
const FONT := preload("res://assets/fonts/kongtext.ttf")

## The jungle's greens, muted and hazy: back, mid, leaf dark/mid/light, sage, stems, trunks.
const J_BACK := Color(0.204, 0.282, 0.227)    # #34483A
const J_MIDD := Color(0.290, 0.388, 0.278)    # #4A6347
const J_MD := Color(0.431, 0.569, 0.388)      # #6E9163
const J_LT := Color(0.561, 0.686, 0.494)      # #8FAF7E
const J_SG := Color(0.557, 0.612, 0.471)      # #8E9C78
const J_STEM := Color(0.247, 0.416, 0.235)    # #3F6A3C
const J_TRUNK := Color(0.353, 0.290, 0.165)   # #5A4A2A
const J_SOIL := Color(0.227, 0.165, 0.102)    # #3A2A1A
const J_HAZE := Color(0.663, 0.733, 0.722)    # #A9BBB8
## Dusty flowers: rust, rose, bone.
const J_FLOWERS: Array[Color] = [Color(0.725, 0.502, 0.353), Color(0.710, 0.408, 0.353),
	Color(0.847, 0.796, 0.627)]
## The emblem's sprout.
const SPROUT_STEM := Color(0.369, 0.604, 0.333)  # #5E9A55

## A dev override on the schedule (the dev panel's MOSS row): AUTO keeps to in_on.
enum Force { AUTO, IN, OUT }
static var force := Force.AUTO

## In today (or forced in): shown, solid, and its berth open.
var present := false
## The calendar day MOSS last hailed the pilot on (-1: not yet).
var greeted_day := -1

var _berth: Node2D = null
var _shapes: Array[CollisionPolygon2D] = []
## Its trace on the minimap's chart (MossCarrierMinimapTarget), shown while it is in.
var _scope_target: MinimapTarget = null
## The drawing layers: back, greenhouse, front (_build_layers).
var _layers: Array[Node2D] = []
var _clock := 0.0
## The greenhouse's jungle, clipped to the glass, in drawing order: [&"poly", points, colour],
## [&"line", points, colour, width] or [&"dot", centre, radius, colour].
var _jungle: Array[Array] = []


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
	_build_layers()
	EventBus.day_started.connect(refresh.unbind(1))
	EventBus.planets_restored.connect(refresh)
	EventBus.planets_restored.connect(ensure_stone)
	_apply()
	refresh.call_deferred()
	_register_minimap.call_deferred()


func _exit_tree() -> void:
	var minimap := Minimap.get_instance(get_tree()) if is_inside_tree() else null
	if minimap and _scope_target:
		minimap.unregister_target(_scope_target)
	_scope_target = null


## On the minimap's chart as its own silhouette (MossCarrierMinimapTarget, chart_parts).
func _register_minimap() -> void:
	if not is_inside_tree() or _scope_target:
		return
	var minimap := Minimap.get_instance(get_tree())
	if minimap == null:
		return
	_scope_target = MossCarrierMinimapTarget.new(self, chart_parts())
	minimap.register_target(_scope_target)


## The solid hulls in px about its middle: engine, both mast modules, greenhouse, crew capsule.
static func hull_boxes() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in [ENGINE, MOD_OLD, MOD_NEW, GLASS, CREW]:
		out.append(Rect2(r.position * SCALE, r.size * SCALE))
	return out


## The band the couplings make along the spine, engine to bow coupling, in px.
static func spine_box() -> Rect2:
	var aft := ENGINE.position.x
	var fore := COUPLINGS[COUPLINGS.size() - 1] + COUPLING.x
	return Rect2(Vector2(aft, -COUPLING.y * 0.5) * SCALE, Vector2(fore - aft, COUPLING.y) * SCALE)


## What the charts trace, in px about its middle, each part touching one before it: the spine,
## the hulls, the panels up and the radiators down, the pad and the bowsprit. The gaps too small
## to read (the panels' booms, the slots between each pair) are closed, so it stays one shape.
## The antenna and the stays are left off: lines, not shape.
static func chart_parts() -> Array[PackedVector2Array]:
	var spine := spine_box()
	var units: Array[PackedVector2Array] = [
		TerminalDrawing.box(Rect2(spine.position / SCALE, spine.size / SCALE)),
		_chamfered(ENGINE, 5.0), TerminalDrawing.box(MOD_OLD), _chamfered(MOD_NEW, 5.0),
		_chamfered(GLASS, GLASS_CUT), _chamfered(CREW, 8.0 * PX),
	]
	# Each newer mast part is widened aft to meet the old one beside it
	for pair: Array in [[PANEL_OLD, PANEL_NEW], [RAD_OLD, RAD_NEW]]:
		var old: Rect2 = pair[0]
		var newer: Rect2 = pair[1]
		units.append(TerminalDrawing.box(old.expand(Vector2(old.end.x, 0.0))))
		units.append(TerminalDrawing.box(newer.expand(Vector2(old.end.x, 0.0))))
	var pad := Vector2(100.0 * PAD_SCALE / SCALE, 0.0)
	var berth := BERTH_AT / SCALE
	units.append(TerminalDrawing.box(Rect2(berth.x - pad.x * 0.5, CREW.end.y - 1.0, pad.x, berth.y - CREW.end.y + 1.0)))
	# Rooted a little inside the bow coupling, so it joins
	units.append(PackedVector2Array([SPRIT[0] - Vector2(1.0, 0.0), SPRIT[1], SPRIT[3], SPRIT[2] - Vector2(1.0, 0.0)]))
	var out: Array[PackedVector2Array] = []
	for part in units:
		out.append(Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, Vector2.ZERO) * part)
	return out


## What the charts trace it through, for the system map: null until the minimap has it.
func chart_target() -> MinimapTarget:
	return _scope_target


## Puts the carrier where today has it, in or out, at once.
func refresh() -> void:
	var want := is_in(Calendar.day, _progress())
	if want == present:
		return
	present = want
	if not want:
		_cast_off_ship()
		# A waypoint on him goes with him
		var tracked := NavSystem.get_target() as NodeTrackingTarget
		if tracked and tracked.node == self:
			NavSystem.clear()
	_apply()


## The berth (a Dockable), in or not.
func berth() -> Node2D:
	return _berth


## His stone is never lost: once he has traded it, while it is out of the Veld Gate's ring and no
## copy of it is anywhere in the world (just traded, or a save made before it was written down),
## one is put out at STONE_AT, lodged to the carrier, which is there in SRV-7's frame in or out, so
## it keeps pace with the orbit through every day. A copy put back from a save still lodged is
## lodged again, at STONE_AT wherever the save had it (he used to park under SRV-7). One the pilot has taken stays wherever it was left.
func ensure_stone() -> void:
	var progress := _progress()
	var id := GateChunks.STONE_3
	if progress == null or not progress.flagged(Progress.SEEDS_TRADED) \
			or progress.holds(Progress.FITTED_STONES, str(id)):
		return
	var piece := find_stone(get_tree())
	if piece == null:
		piece = ScrapBlock.make_chunk(id)
		var ship := get_tree().get_first_node_in_group("ship")
		(ship.get_parent() if ship else get_parent().get_parent()).add_child(piece)
		piece.lodged = true
	if piece.lodged:
		var at := global_transform * Transform2D(STONE_TURN, STONE_AT)
		piece.global_transform = at
		PhysicsServer2D.body_set_state(piece.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, at)
		piece.lodge_in(self, STONE_AT)
		# Off SRV-7, not off this: the carrier is hidden while MOSS is away
		ChunkDust.shed(get_parent() as Node2D, piece)


## Chunk STONE_3 anywhere in the world as Freight (loose, or on a nose), or null.
static func find_stone(tree: SceneTree) -> ScrapBlock:
	for node in tree.get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == GateChunks.STONE_3 and not block.is_queued_for_deletion():
			return block
	return null


## How many days before `day` the pilot has been aboard: a visit they skipped is not one.
static func met_before(progress: Progress, day: int) -> int:
	if progress == null:
		return 0
	return progress.count(Progress.MOSS_MET) - int(progress.holds(Progress.MOSS_MET, str(day)))


## What MOSS says when the pilot first comes near on a visit (CrewLines.MOSS_HELLO), by how
## many times they had `met` (met_before): each in turn, the last one from then on.
static func hello(met: int) -> String:
	return CrewLines.MOSS_HELLO[mini(met, CrewLines.MOSS_HELLO.size() - 1)]


## Shown, solid and taking ships only while in.
func _apply() -> void:
	visible = present
	set_process(present)
	for shape in _shapes:
		shape.set_deferred(&"disabled", not present)
	_update_layers()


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
	_clock += delta
	_greet()
	_update_layers()


## MOSS hails the pilot once a visit, the first time they are out and near.
func _greet() -> void:
	if not present or greeted_day == Calendar.day:
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship == null or ship.global_position.distance_to(global_position) > GREET_DISTANCE \
			or not _can_hail(ship):
		return
	greeted_day = Calendar.day
	var gs := GameState.of(self)
	RobotRadio.crew(CALLSIGN, hello(met_before(gs.progress if gs else null, Calendar.day)))


## Whether the pilot can be hailed: SRV-7's pad is within GREET_DISTANCE, so not while they are
## docked there (asleep, or on the port's menu), nor over the ship's diagnostic or a lesson.
func _can_hail(ship: Node2D) -> bool:
	var port: Variant = ship.call("docked_port") if ship.has_method("docked_port") else null
	if port != null:
		return port == _berth
	return not CrewShip.diagnostic_owed(get_tree()) and not CrewShip.lesson_running(get_tree())


func _progress() -> Progress:
	if not is_inside_tree():
		return null
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	return gs.progress if gs else null



# --- Building ---------------------------------------------------------------------------

## The hulls and the pilot pad are solid (engine, couplings, modules, greenhouse, crew capsule): the
## ship bumps them as it would SRV-7's hull. Panels and radiators are not: it flies past them.
func _build_shapes() -> void:
	var rects: Array[Rect2] = [ENGINE, MOD_OLD, MOD_NEW, GLASS, CREW]
	for x in COUPLINGS:
		rects.append(Rect2(Vector2(x, -COUPLING.y * 0.5), COUPLING))
	var solid: Array[Rect2] = []
	for r in rects:
		solid.append(Rect2(r.position * SCALE, r.size * SCALE))
	var pad := PAD_SOLID * PAD_SCALE
	solid.append(Rect2(BERTH_AT - Vector2(0.0, PAD_HALF_DEPTH * PAD_SCALE) - pad * 0.5, pad))
	for s in solid:
		var shape := CollisionPolygon2D.new()
		shape.polygon = PackedVector2Array([s.position, Vector2(s.end.x, s.position.y), s.end,
			Vector2(s.position.x, s.end.y)])
		add_child(shape)
		_shapes.append(shape)


## The berth on the pad, turned to face down at SRV-7. It is at the pad's scale, as SRV-7's port
## is: LandedState seats a ship in the dock's own space, so unscaled it would hang off the pad.
func _build_berth() -> void:
	_berth = preload("res://entities/structures/CarrierBerth.gd").new()
	_berth.name = "Berth"
	_berth.position = BERTH_AT
	_berth.rotation = PI
	_berth.scale = Vector2(PAD_SCALE, PAD_SCALE)
	_berth.add_to_group(Dockable.GROUP)
	_berth.add_to_group(BERTH_GROUP)
	add_child(_berth)


## The three drawing layers, each in design units (scaled by SCALE). The greenhouse's is drawn once; the others redraw every frame.
func _build_layers() -> void:
	_build_jungle()
	for entry in [["Back", _draw_back], ["Greenhouse", _draw_greenhouse], ["Front", _draw_front]]:
		var layer := Node2D.new()
		layer.name = entry[0]
		layer.scale = Vector2(SCALE, SCALE)
		layer.draw.connect(entry[1])
		add_child(layer)
		_layers.append(layer)


## Redraws the layers with moving parts.
func _update_layers() -> void:
	_layers[0].queue_redraw()
	_layers[2].queue_redraw()


# --- The jungle -------------------------------------------------------------------------
# A jungle at ship scale: dark masses of small leaves filling the glass, leaning palms, mounded
# undergrowth, clustered flowers, tendrils and swags off the roof. Built once into _jungle as
# shapes already clipped to the glass, so drawing it is a plain loop.

## The jungle's ground line (the soil's top is 3 under it).
const _FLOOR := 19.0

var _rng := RandomNumberGenerator.new()
var _glass_poly := PackedVector2Array()
## The trough under the soil, clipped to the glass.
var _trough: Array[PackedVector2Array] = []


func _build_jungle() -> void:
	_rng.seed = PLANT_SEED  # its own: never RNG.rng
	_glass_poly = _chamfered(GLASS, GLASS_CUT)
	var left := GLASS.position.x
	_j_rect(Rect2(left + 6.0, _FLOOR - 3.0, 74.0, 4.0), J_SOIL)
	# The back: big dark masses filling the glass, more toward the bottom
	for i in 26:
		var cx := left + _rng.randf_range(2.0, 84.0)
		var cy := _rng.randf_range(-18.0, 16.0) - _rng.randf() * 4.0
		_j_mass(cx, cy, _rng.randf_range(5.0, 10.0), 26, [J_BACK, J_BACK, J_MIDD], Vector2(3.0, 5.5))
	# Palms: thin trunks that lean, uneven heights
	for p in [[-27.0, 31.0, 3.0, 11.0], [-5.0, 36.0, -2.0, 12.0], [17.0, 27.0, 4.0, 10.0], [33.0, 19.0, -2.0, 8.0]]:
		_j_palm(left + 42.0 + p[0], p[1], p[2], p[3])
	# The middle: masses at uneven heights, mixed greens
	for i in 22:
		var cx := left + _rng.randf_range(4.0, 82.0)
		var cy := _FLOOR - 3.0 - absf(_rng.randfn(0.0, 1.0)) * 12.0
		_j_mass(cx, cy, _rng.randf_range(3.0, 7.0), 18, [J_MIDD, J_MD, J_MD], Vector2(2.4, 4.6))
	# The front: bright lumpy undergrowth hugging the soil, mounds of different heights
	var x := left + 4.0
	while x < left + 84.0:
		var h := _rng.randf_range(2.0, 9.0)
		_j_mass(x, _FLOOR - 2.0 - h * 0.5, _rng.randf_range(2.5, 5.0), int(10.0 + h * 2.0),
			[J_MD, J_LT, J_LT, J_SG], Vector2(2.0, 3.8))
		x += _rng.randf_range(3.0, 6.0)
	# Small flowers, clustered not spaced: [x, y, colour]
	for f in [[-15, 5, 0], [-13, 7, 0], [8, 9, 1], [24, 1, 0], [26, 3, 0], [-30, 10, 2], [-3, 12, 1],
			[34, 8, 2], [35, 10, 2]]:
		var at := Vector2(left + 42.0 + f[0], f[1])
		var petal: Color = J_FLOWERS[f[2]]
		for k in 5:
			_jungle.append([&"dot", at + Vector2.from_angle(k * TAU / 5.0) * 0.7, 0.6, petal])
		_jungle.append([&"dot", at, 0.4, J_FLOWERS[0] if f[2] == 2 else J_FLOWERS[2]])
	# Vines that wander off the roof, and swags hung between roof points
	for i in 14:
		_j_tendril(left + _rng.randf_range(4.0, 82.0), _rng.randf_range(8.0, 32.0))
	# The trough the soil sits in, cut to the glass's chamfer
	var trough := Rect2(left + 6.0, _FLOOR + 1.0, 74.0, 4.0)
	_trough = Geometry2D.intersect_polygons(PackedVector2Array([trough.position,
		Vector2(trough.end.x, trough.position.y), trough.end, Vector2(trough.position.x, trough.end.y)]), _glass_poly)
	for s in [[-36.0, -12.0, 9.0], [-16.0, 10.0, 6.0], [4.0, 30.0, 11.0], [22.0, 42.0, 7.0]]:
		_j_swag(left + 42.0 + s[0], left + 42.0 + s[1], s[2])


## A leaf: a kite from its base at (bx, by), `length` along `angle`, `width` across.
func _j_leaf(bx: float, by: float, angle: float, length: float, width: float, color: Color) -> void:
	var d := Vector2.from_angle(angle)
	var n := Vector2(-d.y, d.x) * width * 0.5
	var b := Vector2(bx, by)
	_j_poly(PackedVector2Array([b, b + d * length * 0.35 + n, b + d * length, b + d * length * 0.35 - n]), color)


## A stem through `points`, clipped to the glass.
func _j_stem(points: PackedVector2Array, color: Color, width: float) -> void:
	for part in Geometry2D.intersect_polyline_with_polygon(points, _glass_poly):
		if part.size() >= 2:
			_jungle.append([&"line", part, color, width])


## A filled shape, clipped to the glass (dropped if nothing of it is left).
func _j_poly(points: PackedVector2Array, color: Color) -> void:
	var inside := true
	for p in points:
		if not Geometry2D.is_point_in_polygon(p, _glass_poly):
			inside = false
			break
	var parts: Array = [points] if inside else Geometry2D.intersect_polygons(points, _glass_poly)
	for part in parts:
		if Polygons.unsigned_area(part) > 0.01:
			_jungle.append([&"poly", part, color])


func _j_rect(r: Rect2, color: Color) -> void:
	_j_poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
		Vector2(r.position.x, r.end.y)]), color)


## A clump of small leaves about (cx, cy), radiating out, with a ragged edge.
func _j_mass(cx: float, cy: float, r: float, count: int, colors: Array, size: Vector2) -> void:
	for i in count:
		var angle := _rng.randf_range(0.0, TAU)
		var d := r * sqrt(_rng.randf())
		_j_leaf(cx + cos(angle) * d, cy + sin(angle) * d * 0.8, angle + _rng.randf_range(-0.8, 0.8),
			_rng.randf_range(size.x, size.y), _rng.randf_range(1.3, 2.4), colors[_rng.randi() % colors.size()])


## A palm: a thin trunk `h` tall leaning `lean`, seven drooping fronds about `frond` long.
func _j_palm(x: float, h: float, lean: float, frond: float) -> void:
	var top := Vector2(x + lean, _FLOOR - h)
	_j_stem(PackedVector2Array([Vector2(x, _FLOOR - 2.0), Vector2(x + lean * 0.3, _FLOOR - h * 0.55), top]), J_TRUNK, 1.0)
	for j in 7:
		var angle := -PI + 0.25 + j * (PI - 0.5) / 6.0 + _rng.randf_range(-0.2, 0.2)
		var length := frond * _rng.randf_range(0.75, 1.05)
		var pts := PackedVector2Array()
		for i in 9:
			var t := i / 8.0
			pts.append(top + Vector2(cos(angle), sin(angle)) * length * t + Vector2(0.0, t * t * _rng.randf_range(4.0, 7.0)))
		_j_stem(pts, J_STEM, 0.5)
		for i in range(1, 9):
			var sz := 2.6 * (1.0 - i / 12.0)
			_j_leaf(pts[i].x, pts[i].y, angle + 1.4, sz, 1.0, J_MD)
			_j_leaf(pts[i].x, pts[i].y, angle - 1.4, sz, 1.0, J_LT if i % 2 else J_MD)


## A tendril off the roof at `x`, wandering down about `length`, a leaf on every other step.
func _j_tendril(x: float, length: float) -> void:
	var p := Vector2(x, GLASS.position.y)
	var pts := PackedVector2Array([p])
	var vx := _rng.randf_range(-0.5, 0.5)
	for i in int(length / 1.6):
		vx = clampf(vx + _rng.randf_range(-0.35, 0.35), -0.9, 0.9)
		p += Vector2(vx, 1.6)
		pts.append(p)
	_j_stem(pts, J_STEM, 0.45)
	for i in range(1, pts.size()):
		if i % 2:
			_j_leaf(pts[i].x, pts[i].y, _rng.randf_range(0.0, PI), _rng.randf_range(1.8, 2.8),
				_rng.randf_range(1.3, 1.9), J_LT if _rng.randf() < 0.6 else J_MD)


## A vine hung between two roof points, sagging `sag`.
func _j_swag(x1: float, x2: float, sag: float) -> void:
	var pts := PackedVector2Array()
	for i in 15:
		var t := i / 14.0
		pts.append(Vector2(lerpf(x1, x2, t), GLASS.position.y + 1.0 + sin(PI * t) * sag))
	_j_stem(pts, J_STEM, 0.45)
	for i in range(1, pts.size() - 1):
		_j_leaf(pts[i].x, pts[i].y, _rng.randf_range(0.3, 2.8), _rng.randf_range(1.8, 2.6),
			_rng.randf_range(1.2, 1.8), J_LT if _rng.randf() < 0.5 else J_MD)


# --- Drawing ----------------------------------------------------------------------------
# SRV-7's own parts (its .tscn modules) redrawn at its px: hard chamfered hulls, its solar
# array, radiators, docking adapters, windows and pilot pad. MOSS's ship differs in its paint
# (orange panels) and in what it bolts on, not in how its parts are made. Each layer's draw
# sets _ci, and every helper draws on it.

var _ci: CanvasItem = self


## The back: the stays, both mast modules and the engine.
func _draw_back() -> void:
	_ci = _layers[0]
	for stay in STAYS:
		_ci.draw_line(stay[0], stay[1], Colors.HULL_LIGHT, PX)
	_draw_old_module()
	_draw_new_module()
	_draw_engine()


## The greenhouse: the glass, the jungle under its haze, the trough and the frame.
func _draw_greenhouse() -> void:
	_ci = _layers[1]
	_ci.draw_rect(Rect2(GLASS.position.x + 8.0, GLASS.position.y - 4.0, 70.0, 3.0), Colors.MUSTARD_DARK)
	_ci.draw_colored_polygon(_glass_poly, Colors.BLUE_DARK)
	_ci.draw_rect(Rect2(GLASS.position.x + 10.0, GLASS.position.y + 1.0, 66.0, 5.0), Color(Colors.YELLOW, 0.2))
	for op in _jungle:
		match op[0]:
			&"poly":
				_ci.draw_colored_polygon(op[1], op[2])
			&"line":
				_ci.draw_polyline(op[1], op[2], op[3])
			&"dot":
				_ci.draw_circle(op[1], op[2], op[3])
	var haze := PackedColorArray()
	for p in _glass_poly:
		haze.append(Color(J_HAZE, lerpf(0.38, 0.14, (p.y - GLASS.position.y) / GLASS.size.y)))
	_ci.draw_polygon(_glass_poly, haze)
	for part in _trough:
		_ci.draw_colored_polygon(part, Colors.MUSTARD_DARK)
	for x in [-22.0, 0.0, 22.0]:
		_ci.draw_rect(Rect2(GLASS.position.x + 42.0 + x, GLASS.position.y, 1.5, GLASS.size.y), Color(Colors.HULL_LIGHT, 0.55))
	_ci.draw_line(Vector2(GLASS.position.x + 12.0, 8.0), Vector2(GLASS.position.x + 24.0, -16.0), Color(Colors.CREAM, 0.18), 1.6)
	var rim := _glass_poly.duplicate()
	rim.append(rim[0])
	_ci.draw_polyline(rim, Colors.HULL_LIGHT, 2.0 * PX)


## The front: the couplings, the crew capsule and its emblem, the bowsprit, the stays' lights
## and the pad.
func _draw_front() -> void:
	_ci = _layers[2]
	for x in COUPLINGS:
		_coupling(x)
	_draw_crew()
	_draw_stay_lights()
	_draw_emblem()
	_draw_pad()


## A plate: the fill, and a rim `w` px wide.
func _plate(r: Rect2, fill: Color, rim: Color = Colors.HULL_LIGHT, w: float = 1.0) -> void:
	_ci.draw_rect(r, fill)
	_ci.draw_rect(r, rim, false, w * PX)


## A box with its corners cut `cut` in, as SRV-7's module hulls are.
static func _chamfered(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + cut, r.position.y), Vector2(r.end.x - cut, r.position.y),
		Vector2(r.end.x, r.position.y + cut), Vector2(r.end.x, r.end.y - cut),
		Vector2(r.end.x - cut, r.end.y), Vector2(r.position.x + cut, r.end.y),
		Vector2(r.position.x, r.end.y - cut), Vector2(r.position.x, r.position.y + cut)])


## A chamfered plate: the fill and a rim `w` px wide.
func _chamfered_plate(r: Rect2, cut: float, fill: Color, rim: Color, w: float) -> void:
	var pts := _chamfered(r, cut)
	_ci.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	_ci.draw_polyline(pts, rim, w * PX)


## SRV-7's solar array (PowerModule's SolarArray) in MOSS's orange: rows every 13.64 px, a
## spine down the middle, a rim; then its yoke, round joint and boom down to `hull_y`.
func _solar(r: Rect2, hull_y: float) -> void:
	_ci.draw_rect(r, PANEL_FILL)
	var y := r.position.y + 13.64 * PX
	while y < r.end.y - 1.0:
		_ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(PANEL_LINE, 0.9), PX)
		y += 13.64 * PX
	var mid := r.get_center().x
	_ci.draw_line(Vector2(mid, r.position.y), Vector2(mid, r.end.y), Color(Colors.HULL_LIGHT, 0.5), 1.5 * PX)
	_ci.draw_rect(r, PANEL_LINE, false, PX)
	_plate(Rect2(mid - 4.0 * PX, r.end.y + 10.0 * PX, 8.0 * PX, hull_y - r.end.y - 10.0 * PX), Colors.HULL_DARK)
	_plate(Rect2(r.position.x + 3.0 * PX, r.end.y, r.size.x - 6.0 * PX, 5.0 * PX), Colors.HULL_DARK)
	var joint := Vector2(mid, r.end.y + 6.0 * PX)
	_ci.draw_circle(joint, 6.0 * PX, Colors.HULL_DARK)
	_ci.draw_arc(joint, 6.0 * PX, 0.0, TAU, 12, Colors.HULL_LIGHT, 1.5 * PX)


## SRV-7's radiator (DriveModule's): a dark mount bar on the hull, then two fin strips 20 px
## wide with a rib every 20 px.
func _radiator(r: Rect2) -> void:
	var mount := 14.0 * PX
	_ci.draw_rect(Rect2(r.position, Vector2(r.size.x, mount)), Colors.HULL_DARK)
	var w := 20.0 * PX
	for x in [r.position.x, r.end.x - w]:
		var strip := Rect2(x, r.position.y + mount, w, r.size.y - mount)
		_ci.draw_rect(strip, RADIATOR)
		var y := strip.position.y + 20.0 * PX
		while y < strip.end.y - 1.0:
			_ci.draw_line(Vector2(strip.position.x, y), Vector2(strip.end.x, y), Color(Colors.HULL_DARK, 0.6), PX)
			y += 20.0 * PX


## The standard coupling at `x`: SRV-7's DockingAdapter, a dark block with two bands and a seam.
func _coupling(x: float) -> void:
	var r := Rect2(Vector2(x, -COUPLING.y * 0.5), COUPLING)
	_ci.draw_rect(r, Colors.HULL_DARK)
	for at in [0.094, 0.75]:
		_ci.draw_rect(Rect2(x + r.size.x * at, r.position.y, r.size.x * 0.156, r.size.y), Colors.HULL_MID)
	_ci.draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y), Colors.HULL_LIGHT, PX)
	_ci.draw_rect(r, Colors.HULL_LIGHT, false, 1.5 * PX)


## The old block: olive and riveted, a short panel with a cell gone, "03" stencilled on, and
## the antenna the stays tie to.
func _draw_old_module() -> void:
	_solar(PANEL_OLD, MOD_OLD.position.y)
	_draw_antenna()
	# The missing cell: the left column's 2nd row, space through the frame, a bare brace across
	var row := 13.64 * PX
	var top := PANEL_OLD.position.y + row
	var cell_w := PANEL_OLD.size.x * 0.5
	_ci.draw_rect(Rect2(PANEL_OLD.position.x + PX, top + PX * 0.5, cell_w - 1.5 * PX, row - PX), Colors.SPACE_BG)
	_ci.draw_line(Vector2(PANEL_OLD.position.x, top + row * 0.5), Vector2(PANEL_OLD.position.x + cell_w, top + row * 0.5),
		Color(PANEL_LINE, 0.8), 0.6)
	_radiator(RAD_OLD)
	_plate(MOD_OLD, Colors.MUSTARD_DARK, Colors.HULL_LIGHT, 1.5)
	var x := MOD_OLD.position.x
	_ci.draw_rect(Rect2(x + 2.0, 10.0, MOD_OLD.size.x - 4.0, 6.0), Colors.HULL_DARK)
	_ci.draw_rect(Rect2(x + 8.0, -8.0, 6.0, 4.0), Color(Colors.YELLOW, 0.85))
	for p in [Vector2(x + 2.0, -14.0), Vector2(MOD_OLD.end.x - 3.2, -14.0), Vector2(x + 2.0, 7.0), Vector2(MOD_OLD.end.x - 3.2, 7.0)]:
		_ci.draw_rect(Rect2(p, Vector2(1.2, 1.2)), Colors.HULL_LIGHT)
	_ci.draw_string(FONT, Vector2(x + 19.0, 6.0), "03", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Colors.MUSTARD_PALE)


## SRV-7's antenna on the old panel: a thin mast, its crossbars, the collar the stays tie to,
## and a yellow lamp blinking at its tip.
func _draw_antenna() -> void:
	_ci.draw_line(Vector2(ANTENNA_X, ANTENNA_FOOT), Vector2(ANTENNA_X, ANTENNA_TIP + 0.5), Colors.HULL_LIGHT, 1.1)
	for bar in ANTENNA_BARS:
		_ci.draw_line(Vector2(ANTENNA_X - bar.y, bar.x), Vector2(ANTENNA_X + bar.y, bar.x), Colors.HULL_LIGHT, 0.8)
	_plate(ANTENNA_COLLAR, Colors.HULL_DARK)
	var blink := 0.65 + 0.35 * cos(_clock * TAU / 1.4)
	_ci.draw_circle(Vector2(ANTENNA_X, ANTENNA_TIP), 2.6, Color(Colors.YELLOW, 0.25 * blink))
	_ci.draw_circle(Vector2(ANTENNA_X, ANTENNA_TIP), 1.2, Colors.YELLOW)


## The newer module: pale and chamfered, with the tall panel.
func _draw_new_module() -> void:
	_solar(PANEL_NEW, MOD_NEW.position.y)
	_radiator(RAD_NEW)
	_chamfered_plate(MOD_NEW, 5.0, Colors.HULL_LIGHT, Colors.MUSTARD_PALE, 1.5)
	_ci.draw_rect(Rect2(MOD_NEW.position.x + 1.0, 5.0, MOD_NEW.size.x - 2.0, 4.0), Colors.HULL_MID)
	for x in [MOD_NEW.position.x + 12.0, MOD_NEW.end.x - 12.0]:
		_ci.draw_line(Vector2(x, MOD_NEW.position.y), Vector2(x, 5.0), Colors.HULL_MID, 1.5 * PX)


## The engine block, its two thin nozzles idling, the stay's
## anchor lug on top and the mismatched plate bolted on.
func _draw_engine() -> void:
	var flame := 7.0 + 1.5 * sin(_clock * 23.0) + 0.5 * sin(_clock * 7.0)
	for n in NOZZLES:
		var mid := n.get_center().y
		_ci.draw_colored_polygon(PackedVector2Array([Vector2(n.position.x, mid - FLAME_HALF),
			Vector2(n.position.x - flame, mid), Vector2(n.position.x, mid + FLAME_HALF)]),
			Color(Colors.ORANGE, 0.6))
		_ci.draw_rect(Rect2(n.position.x - flame * 0.4, mid - 1.0, flame * 0.4, 2.0), Colors.YELLOW)
		_plate(n, Colors.HULL_DARK)
	_chamfered_plate(ENGINE, 5.0, Colors.HULL_MID, Colors.HULL_LIGHT, 2.0)
	_plate(LUG, Colors.HULL_DARK)
	_ci.draw_arc(LUG_EYE, 1.3, 0.0, TAU, 12, Colors.HULL_LIGHT, 0.8)
	var x := ENGINE.position.x
	_ci.draw_rect(Rect2(x + 2.0, 12.0, ENGINE.size.x - 4.0, 6.0), Colors.HULL_DARK)
	_ci.draw_rect(Rect2(x + 6.0, -18.0, 16.0, 12.0), Colors.MUSTARD_DARK)
	for p in [Vector2(x + 7.0, -17.0), Vector2(x + 20.0, -17.0), Vector2(x + 7.0, -8.0), Vector2(x + 20.0, -8.0)]:
		_ci.draw_rect(Rect2(p, Vector2.ONE), Colors.HULL_LIGHT)


## The crew capsule (SRV-7's CrewModule: chamfered, dark seams), a deck of SRV-7-sized windows
## burning, and the bowsprit.
func _draw_crew() -> void:
	_chamfered_plate(CREW, 8.0 * PX, Colors.HULL_MID, Colors.HULL_LIGHT, 2.0)
	var seam := Color(Colors.HULL_DARK)
	for x in [CREW.position.x + CREW.size.x / 3.0, CREW.position.x + CREW.size.x * 2.0 / 3.0]:
		_ci.draw_line(Vector2(x, CREW.position.y), Vector2(x, WINDOW_Y - 6.0), seam, 1.5 * PX)
		_ci.draw_line(Vector2(x, 0.0), Vector2(x, CREW.end.y), seam, 1.5 * PX)
	_ci.draw_line(Vector2(CREW.position.x, 17.0), Vector2(CREW.end.x, 17.0), seam, 1.5 * PX)
	var pitch := (CREW.size.x - 20.0) / float(WINDOW_ROW.length() - 1)
	var size := Vector2(5.0, 6.0) * PX
	for i in WINDOW_ROW.length():
		var at := Vector2(CREW.position.x + 10.0 + i * pitch, WINDOW_Y)
		var r := Rect2(at - size * 0.5, size)
		if WINDOW_ROW[i] == "o":
			_ci.draw_rect(r.grow(4.0 * PX), Color(Colors.SUN, 0.08))
			_ci.draw_rect(r.grow(1.5 * PX), Color(Colors.SUN, 0.2))
			_ci.draw_rect(r, Color(Colors.SUN, 0.9))
		else:
			_ci.draw_rect(r, Colors.SPACE_BG)
	_ci.draw_line(SPRIT[0], SPRIT[1], Colors.HULL_LIGHT, 1.5 * PX)
	_ci.draw_line(SPRIT[2], SPRIT[3], Colors.HULL_LIGHT, 1.5 * PX)
	_ci.draw_rect(Rect2(204.0, -48.0, 4.0, 9.0), Colors.HULL_LIGHT)
	_plate(PEDESTAL, Colors.HULL_DARK)


## The sprout-and-crossbones painted small on the crew capsule's bow panel.
func _draw_emblem() -> void:
	_ci.draw_set_transform(EMBLEM_AT, 0.0, Vector2(EMBLEM_SCALE, EMBLEM_SCALE))
	var bone := Color(Colors.CREAM, 0.85)
	for b in [[Vector2(-9.0, -3.0), Vector2(9.0, 9.0)], [Vector2(-9.0, 9.0), Vector2(9.0, -3.0)]]:
		_ci.draw_line(b[0], b[1], bone, 2.2)
		for end in b:
			_ci.draw_circle(end + Vector2(0.0, -1.0), 1.4, bone)
			_ci.draw_circle(end + Vector2(0.0, 1.0), 1.4, bone)
	_ci.draw_line(Vector2(0.0, 2.5), Vector2(0.0, -3.5), SPROUT_STEM, 1.4)
	for leaf in [[Vector2(0.0, -1.5), -2.6], [Vector2(0.0, -3.0), -0.5]]:
		var d := Vector2.from_angle(leaf[1])
		var n := Vector2(-d.y, d.x) * 1.7
		var b: Vector2 = leaf[0]
		_ci.draw_colored_polygon(PackedVector2Array([b, b + d * 2.1 + n, b + d * 6.0, b + d * 2.1 - n]), Colors.SIGNAL_GREEN)
	_ci.draw_set_transform(Vector2.ZERO)


## SRV-7's pilot pad (SpacePort.tscn at PilotPad's 0.6), drawn in its px about the berth and
## turned with it: the pad, its five chevrons, and the red and green lamps blinking as a port's do.
func _draw_pad() -> void:
	var k := PAD_SCALE / SCALE
	_ci.draw_set_transform(BERTH_AT / SCALE - Vector2(0.0, PAD_HALF_DEPTH * k), PI, Vector2(k, k))
	_ci.draw_rect(Rect2(-50.0, -7.0, 100.0, 14.0), Colors.HULL_MID)
	var chevron := PackedVector2Array([Vector2(-1, -1), Vector2(-12, 11), Vector2(-5, 11), Vector2(6, -1)])
	for x in [-28.0, -12.0, 4.0, 20.0, 36.0]:
		var pts := PackedVector2Array()
		for q in chevron:
			pts.append(q + Vector2(x, -5.0))
		_ci.draw_colored_polygon(pts, Colors.MUSTARD)
	var red := SpacePort.lamp_level(_clock, 1.0)
	var green := SpacePort.lamp_level(_clock, SpacePort.RIGHT_PERIOD)
	_ci.draw_rect(Rect2(-54.0, -4.0, 8.0, 8.0), Color(Colors.RUST_RED, red))
	_ci.draw_rect(Rect2(46.0, -4.0, 8.0, 8.0), Color(Colors.SAGE, green))
	_ci.draw_set_transform(Vector2.ZERO)


## The stays' round red lights, pulsing one after another from stern to bow.
func _draw_stay_lights() -> void:
	for i in STAY_LIGHTS.size():
		var p := STAY_LIGHTS[i]
		var phase := fposmod(_clock - i * 0.3, 2.2) / 2.2
		var glow := 0.5 + 0.5 * maxf(0.0, 1.0 - absf(phase - 0.12) / 0.3)
		_ci.draw_circle(p, 5.0, Color(Colors.RUST_RED, 0.3 * glow))
		_ci.draw_circle(p, 2.4, Color(Colors.RUST_RED, glow))
		_ci.draw_circle(p, 0.8, Colors.YELLOW)
