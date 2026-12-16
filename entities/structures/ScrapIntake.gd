extends Node2D
class_name ScrapIntake

## SRV-7's scrap intake: the container under the DORSAL ARM (DorsalClaw). The node sits on its
## hatch, in the station's own space. Once the station is running (its SpacePort.is_open:
## before its core starts nobody is there to take delivery) a ScrapBlock goes in one of two
## ways, let go of there or loose and pushed or drifting in (_physics_process):
##
## - A big one (ScrapBlock.is_big: the artifact) at the arm's drop point, the arm seated and
##   free: the claw takes it and sets it in the
##   container. The tracker heads there for one
##   (intake_point).
## - Within INTAKE_RANGE of the catch point just above the hatch: the tractor beam draws it
##   down over INTAKE_TIME. Always there, so a station with no arm still takes scrap.
##
## The artifact is no scrap: it pays nothing, counts toward no tally, and the arm sets it in a
## container of its own (DorsalClaw.locker_x). EventBus.artifact_stored fires once it is in.
##
## The CALLOW's seed drawer (ScrapBlock.seeds) is no scrap either: put by unpaid (_seat_seeds).
## Nor is a part of the MALLOW's observation deck (ScrapBlock.is_part, _seat_part): that is the
## arm's alone, let go of anywhere else it stays where it is.
##
## Any other block's `value` is added to GameState.stores (and the save) and the day's tally at
## once, but the pilot sees it paid only as the block disappears: then EventBus.credits_gained
## flies it into the HUD's readout as chips and EventBus.scrap_delivered fires. Until then the
## HUD holds it back (owed_in).
##
## The hatch is shut until a block comes near (OPEN_RANGE of either: on the
## pilot's nose, loose, or towed by a crew ship, group CREW_TOW): then its two leaves slide
## apart and a tractor beam stands up out of it, its bands running down into the bay. A
## block taken rides the beam down slowly (INTAKE_TIME), turning level, and fades as it
## passes the deck. A crew ship's block (take_crew) goes the same way but pays the pilot
## nothing. This is the third place CarryingState lets go into, after a Section's Mount and
## the Cradle: the same contract - `accepting`, `fits`, `seat`, `tracking_target` - and the
## prompt reads RELEASE in range before the hold starts. Only SRV-7 takes scrap. A chunk of
## the Veld Gate (ScrapBlock.is_chunk) is never taken: it goes back in its own hole (GateHole).
## The TALLOW's gate stone is one, so its job ends at the Gate now, not here (GateHole.seat).
##
## SRV-7 has two of these: the one under the arm on top of the strip, and one on its underside
## (`underside`, turned over so its hatch opens downward). A block goes to whichever is nearer
## (nearest), so the pilot comes in from either side and only that side's hatch opens. The
## underside one has no arm and never takes the artifact: that goes to the arm's locker on top.

## Close enough to go in: the block's centre this far from the catch point (catch_point),
## world px, at any angle. The mouth of the container.
const INTAKE_RANGE := 100.0
## The catch point, from the hatch, in the station's frame: up off the deck, so a block
## nosed down onto the bay is well inside.
const CATCH_OFFSET := Vector2(0.0, -80.0)
## The tracker goes quiet this close to the ship (px): a block in INTAKE_RANGE rides its
## length ahead of the ship, and the label would sit on the RELEASE prompt.
const TRACK_ARRIVAL := INTAKE_RANGE + 80.0
## How long the beam takes to draw a released block down into the bay: a slow pull, not a
## snap.
const INTAKE_TIME := 2.4
## What the block shrinks to as it goes below the deck.
const INTAKE_SCALE := 0.6
## A block this close to the catch point opens the hatch (px).
const OPEN_RANGE := 420.0
## Seconds for the hatch leaves to slide fully open, or shut.
const HATCH_TIME := 0.7
## Half the hatch's width (the bay, DorsalClaw.bay_left..bay_right) and its leaves' depth.
const HATCH_HALF := 40.0
const LEAF_DEPTH := 8.0
## How tall the beam stands above the hatch.
const BEAM_HEIGHT := 190.0
## The group a crew ship's towed block is in while it is on the crew ship's nose.
const CREW_TOW := &"crew_tow"
## A delivery worth this much (or more) is the big haul the "deliver" sound rises to.
const DELIVER_BIG_HAUL := 100.0
## What the tracker calls the port while a block is clamped.
const TRACK_LABEL := "CARGO BAY"

## The arm that takes blocks, when it can.
@export var claw: NodePath
## The second bay, on SRV-7's underside: no arm, no artifact, and not the one `find` gives.
@export var underside := false

var _tracking: NodeTrackingTarget
var _claw: DorsalClaw
var _drop: Node2D
## The pulls in progress (_take).
var _beams: Array[Tween] = []
## Blocks on their way in.
var _taking: Array[Node2D] = []
## What the paid blocks on their way in are worth: block -> value. Paid, not yet shown.
var _owed: Dictionary = {}
## How far open the hatch is (0 shut, 1 open).
var hatch := 0.0
var _clock := 0.0
## Above-deck mask: a block the beam pulls in is put under it, so it is cut off at the deck
## line and goes down behind the container rather than drawing over it (as DorsalClaw._well).
var _well: Polygon2D

func _ready() -> void:
	add_to_group("scrap_intakes")
	z_index = 2  # over the claw's pad and the containers
	_claw = get_node_or_null(claw) as DorsalClaw
	if _claw:
		_claw.takes_scrap = func(f: Freight) -> bool: return takes(f) and (f as ScrapBlock).is_big() and is_open()
	EventBus.planets_restored.connect(_let_go_all)
	_drop = Node2D.new()
	_drop.name = "Catch"
	add_child(_drop)
	_well = Polygon2D.new()
	_well.name = "Well"
	_well.polygon = PackedVector2Array([Vector2(-2000, -4000), Vector2(2000, -4000), Vector2(2000, 0), Vector2(-2000, 0)])
	_well.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	# Back down to the hull's layer, so the hatch leaves and the beam still draw over the block
	_well.z_index = -1
	add_child(_well)

## SRV-7's main intake in `tree`, the one under the arm (not the underside's), or null.
static func find(tree: SceneTree) -> ScrapIntake:
	var any: ScrapIntake = null
	for node in tree.get_nodes_in_group("scrap_intakes"):
		var intake := node as ScrapIntake
		if intake and not intake.underside:
			return intake
		if any == null:
			any = intake
	return any

## The intake `block` is bound for: of those that would take it, the one whose catch point is
## nearest it. Which side of the station the pilot comes from picks the bay.
static func nearest(tree: SceneTree, block: Node2D) -> ScrapIntake:
	var best: ScrapIntake = null
	var best_d := INF
	for node in tree.get_nodes_in_group("scrap_intakes"):
		var intake := node as ScrapIntake
		if intake == null or not intake.takes_here(block):
			continue
		var d := block.global_position.distance_squared_to(intake.catch_point())
		if d < best_d:
			best = intake
			best_d = d
	return best

## The intake `f` would go into if let go of right now, or null.
static func accepting(tree: SceneTree, f: Freight) -> ScrapIntake:
	if not takes(f):
		return null
	var intake := nearest(tree, f)
	return intake if intake and intake.fits(f) else null

## Whether `f` is a scrap block the arm or the beam could take now, at a station that is
## running.
func fits(f: Freight) -> bool:
	if not takes_here(f) or not is_open():
		return false
	if (f as ScrapBlock).is_part():
		return _arm_reaches(f)
	return _arm_reaches(f) or f.global_position.distance_to(catch_point()) <= INTAKE_RANGE

## Whether `f` is anything the bay takes at all: a ScrapBlock, but never a chunk of the Veld
## Gate (ScrapBlock.is_chunk), which goes back in its own hole (GateHole).
static func takes(f: Node) -> bool:
	return f is ScrapBlock and not (f as ScrapBlock).is_chunk()

## Whether this bay takes `f` at all: the underside's never takes the artifact or a part of
## the MALLOW's deck, which are the arm's to put away.
func takes_here(f: Node) -> bool:
	return takes(f) and not (underside and ((f as ScrapBlock).artifact or (f as ScrapBlock).is_part()))

## Whether the arm would take `f` where it is.
func _arm_reaches(f: Freight) -> bool:
	return _claw != null and f is ScrapBlock and (f as ScrapBlock).is_big() and _claw.in_reach(f)

## Whether the arm takes blocks now, busy or not: it is seated and SRV-7's core runs.
func has_arm() -> bool:
	return _claw != null and _claw.is_working()

## Whether the arm is still putting the last load away: a crew ship waits for it.
func is_arm_busy() -> bool:
	return has_arm() and _claw.is_full()

## Where `block` is brought, world space: the beam's catch point, or the arm's drop point for
## one too big for the beam (ScrapBlock.is_big).
func intake_point(block: ScrapBlock = null) -> Vector2:
	return _claw.drop_world() if has_arm() and block != null and block.is_big() else catch_point()

## Where the beam catches a block, world space: above the hatch (CATCH_OFFSET).
func catch_point() -> Vector2:
	return to_global(CATCH_OFFSET)

## Where a block goes down, world space: the hatch itself.
func hatch_point() -> Vector2:
	return global_position

## Whether anyone is there to take delivery: SRV-7's port is open.
func is_open() -> bool:
	var port := _port()
	return port == null or port.is_open()

## The port of the station this sits on, or null.
func _port() -> SpacePort:
	var station := get_parent()
	if station == null:
		return null
	for node in get_tree().get_nodes_in_group("space_ports"):
		if node is SpacePort and station.is_ancestor_of(node):
			return node
	return null

## A loose block pushed or drifting into the bay goes in as if let go of there. One still
## on the nose waits for the release (CarryingState).
func _physics_process(_dt: float) -> void:
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.is_loose() and not block in _taking and fits(block):
			seat(block)

func _process(delta: float) -> void:
	_clock += delta
	_drop.global_position = _bay_point(_carried())
	var want := 1.0 if wants_open() else 0.0
	var was := hatch
	hatch = move_toward(hatch, want, delta / HATCH_TIME)
	if hatch != was or hatch > 0.0:
		queue_redraw()

## Whether the hatch should stand open: the station running and a block on its way in, or
## one near (a clamped or loose ScrapBlock, or a crew ship's tow) that is bound here and not
## for the other bay (nearest).
func wants_open() -> bool:
	for block in _taking:
		if not _bound_for_locker(block):
			return true
	if not is_open():
		return false
	if _claw and _claw.piece and is_instance_valid(_claw.piece) and not _bound_for_locker(_claw.piece):
		return true
	var over := catch_point()
	var drop := intake_point(_carried())
	for group in [&"freight", CREW_TOW]:
		for node in get_tree().get_nodes_in_group(group):
			if not takes(node) or _bound_for_locker(node) or nearest(get_tree(), node) != self:
				continue
			var at := (node as Node2D).global_position
			if minf(at.distance_to(over), at.distance_to(drop)) <= OPEN_RANGE:
				return true
	return false

## Whether the arm will put `block` in its own container, so this hatch stays shut for it.
func _bound_for_locker(block: Node) -> bool:
	return has_arm() and block is ScrapBlock and (block as ScrapBlock).artifact

## Take `f`, which has just been let go of within `fits`: the Stores are the player's now
## (and in the save), and the block rides the beam down and is freed.
func seat(f: Freight, wait := 0.0) -> void:
	var block := f as ScrapBlock
	if block == null or not takes(block) or block in _taking:
		return
	if block.seeds:
		_seat_seeds(block, wait)
		return
	if block.is_part():
		_seat_part(block, wait)
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		if block.artifact:
			gs.progress.record_artifact()
			gs.write_log(ShipLog.SYS, "ARTIFACT", "STORED", ShipLog.INFO, false)
		else:
			gs.stores += block.value
			gs.progress_delivery(block.value)
			_owed[block] = block.value
	_take(block, true, wait)
	if gs:
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()

## The CALLOW's seed drawer, let go of within `fits`: it rides the beam down like any block, but
## it is put by, not delivered. No pay, no tally, no scrap_delivered: nothing that counts
## blocks hears of it. The ledger holds it, its bumps with it, from this moment
## (Progress.hold_seeds), and the save loses its row in the same step, so quitting with it
## still in the beam neither loses it nor brings it back. EventBus.seeds_stored fires once it is in.
func _seat_seeds(drawer: ScrapBlock, wait: float) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.hold_seeds(drawer.bumps)
	_take(drawer, false, wait)
	if gs:
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()

## A part of the MALLOW's observation deck, let go of at the arm: no pay, no tally, no
## scrap_delivered. The ledger holds it from this moment (Progress.GLOBE_PARTS_IN) and the save
## loses its row in the same step, so it is never lost in the claw and never comes back. The crew
## put it up overnight (MallowParts). EventBus.globe_part_stored fires once it is below.
func _seat_part(piece: ScrapBlock, wait: float) -> void:
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.mark(Progress.GLOBE_PARTS_IN, piece.part)
		gs.write_log(ShipLog.SYS, piece.label, "STORED", ShipLog.INFO, false)
	_take(piece, false, wait)
	if gs:
		Save.save_delivery(gs.stores, get_tree())
	NavSystem.clear()

## Take a whole stack let go of in the bay (Ship.let_go_all), front first: each is paid
## for at once, as `seat` does, and the beam draws them down one after another, STACK_GAP apart.
func seat_all(blocks: Array) -> void:
	var wait := 0.0
	for f in blocks:
		if f is ScrapBlock and is_instance_valid(f) and not f in _taking:
			seat(f, wait)
			wait += STACK_GAP

## Between two blocks of a stack going down the beam, s.
const STACK_GAP := 0.8

## Take a crew ship's block (CrewShip's tow): taken in like any other, but the
## pilot is paid nothing and nothing hears of it.
func take_crew(block: ScrapBlock, wait := 0.0) -> void:
	if block == null or block in _taking:
		return
	_take(block, false, wait, true)

## `crew`: a crew ship's block, which goes in without the clunk's sound and bump (only the
## pilot's deliveries are felt).
func _take(block: ScrapBlock, paid: bool, wait := 0.0, crew := false) -> void:
	var value := block.value
	var artifact := block.artifact
	var tallow := block.tallow
	# From here it is the station's: no saves, marks or Sweep answers, no physics
	block.handled = false
	block.remove_from_group("freight")
	block.remove_from_group("sonar_listeners")
	block.remove_from_group(CREW_TOW)
	block.process_mode = Node.PROCESS_MODE_DISABLED
	_taking.append(block)
	if _arm_reaches(block):
		_claw.take_scrap(block, _swallowed.bind(block, value, paid, artifact, false, tallow), crew)
		return
	block.reparent(_well, true)
	# Freight draws a layer up (Freight._ready), which would lift it out of the well's clip
	block.z_index = 0
	var from := block.global_position
	var turn := block.global_rotation
	# Level with the deck, right side up: the underside's hatch is turned over
	var level := global_rotation + (PI if underside else 0.0)
	var size := block.scale
	# The beam's pull: easing off the catch, steady down the shaft, settling into the hatch
	var draw_in := func(t: float) -> void:
		if not is_instance_valid(block):
			return
		# The hum climbs as the block comes in (the recipe's mod: pitch and level)
		Sfx.hold_at(&"tractor", self, t)
		var e := t * t * (3.0 - 2.0 * t)
		block.global_position = from.lerp(hatch_point(), e)
		block.global_rotation = lerp_angle(turn, level, minf(t * 1.6, 1.0))
		var below := clampf((t - 0.75) / 0.25, 0.0, 1.0)
		block.scale = size.lerp(size * INTAKE_SCALE, below)
		block.modulate = Color(1, 1, 1, 1.0 - below).lerp(Color(Colors.PRIMARY, 1.0 - below), t * 0.5)
	var tween := create_tween()
	_beams.append(tween)
	tween.finished.connect(func() -> void: _beams.erase(tween))
	if wait > 0.0:
		tween.tween_interval(wait)  # a stack's blocks wait their turn where they were let go
	tween.tween_method(draw_in, 0.0, 1.0, INTAKE_TIME)
	tween.tween_callback(_swallowed.bind(block, value, paid, artifact, true, tallow, crew))

func _swallowed(block: Node2D, value: int, paid := true, artifact := false, clunk := true, tallow := false, crew := false) -> void:
	_taking.erase(block)
	var owed: int = _owed.get(block, 0)
	_owed.erase(block)
	if clunk:
		Mount.clunk(self, Vector2.ZERO, not crew)
	var gone_at := get_global_transform_with_canvas().origin
	if is_instance_valid(block):
		gone_at = block.get_global_transform_with_canvas().origin
		if block is ScrapBlock and (block as ScrapBlock).seeds:
			EventBus.seeds_stored.emit()
		elif block is ScrapBlock and (block as ScrapBlock).is_part():
			EventBus.globe_part_stored.emit((block as ScrapBlock).part)
		block.queue_free()
	if owed > 0:
		EventBus.credits_gained.emit(owed, gone_at)
	if artifact:
		Sfx.play(&"artifact")
		EventBus.artifact_stored.emit(tallow)
	elif paid:
		Sfx.play(&"deliver", clampf(value / DELIVER_BIG_HAUL, 0.0, 1.0))
		EventBus.scrap_delivered.emit(value)

## Stores are already paid for a block on its way in: if the station goes, or a load or a new
## game puts the world back, the block goes rather than staying frozen and half drawn in.
func _exit_tree() -> void:
	_let_go_all()

func _let_go_all() -> void:
	for tween in _beams:
		tween.kill()
	_beams.clear()
	for block in _taking:
		if is_instance_valid(block):
			block.queue_free()
	_taking.clear()
	_owed.clear()

## The block on the pilot's nose, or null.
func _carried() -> ScrapBlock:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not is_instance_valid(ship.freight):
		return null
	return ship.freight as ScrapBlock

## Credits paid for blocks still on their way in, at every intake in `tree`: the HUD's
## readout leaves them out until the block is in.
static func owed_in(tree: SceneTree) -> int:
	var sum := 0
	for node in tree.get_nodes_in_group("scrap_intakes"):
		for v in (node as ScrapIntake)._owed.values():
			sum += int(v)
	return sum

## Blocks still on their way in.
func is_taking() -> bool:
	return not _taking.is_empty()

## Where a clamped ScrapBlock is headed (ScrapBlock.destination): the tracker points here.
## There is one, the main bay's (find), whichever bay asks: it follows the pilot to the bay
## nearer them as they come round (_bay_point).
func tracking_target(block: ScrapBlock = null) -> NodeTrackingTarget:
	var main := find(get_tree()) if underside and is_inside_tree() else null
	if main and main != self:
		return main.tracking_target(block)
	if _tracking == null:
		_tracking = NodeTrackingTarget.new(_drop, TRACK_LABEL, TRACK_ARRIVAL)
	_drop.global_position = _bay_point(block)
	return _tracking

## Where `block` would be brought, world space: this bay's intake point, or the other bay's if
## that one is nearer it (nearest).
func _bay_point(block: ScrapBlock) -> Vector2:
	var bay := nearest(get_tree(), block) if block and is_inside_tree() else null
	return bay.intake_point(block) if bay and bay != self else intake_point(block)

# --- Drawing -------------------------------------------------------------------------------

## The hatch leaves, sliding apart from the middle as `hatch` opens, and the beam standing
## up out of the gap, its bands running down into the bay. In the station's frame, from the
## hatch's middle at the deck line.
func _draw() -> void:
	var open := hatch * hatch * (3.0 - 2.0 * hatch)
	if open > 0.0 and not (_claw and _claw.piece and is_instance_valid(_claw.piece)):
		_draw_beam(open)
	var leaf := HATCH_HALF * (1.0 - open)
	if leaf <= 0.5:
		return
	for side in [-1.0, 1.0]:
		var outer: float = side * HATCH_HALF
		var inner: float = outer - side * leaf
		var r := Rect2(minf(outer, inner), 0.0, absf(outer - inner), LEAF_DEPTH)
		draw_rect(r, Colors.HULL_MID)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), Colors.HULL_LIGHT)
		# Hazard ticks on the leading edge
		var edge: float = inner - side * minf(10.0, leaf)
		var ticks := Rect2(minf(edge, inner), 2.0, absf(inner - edge), LEAF_DEPTH - 2.0)
		draw_rect(ticks, Colors.PRIMARY * Color(1, 1, 1, 0.55))
		for i in 3:
			var x := ticks.position.x + ticks.size.x * (i + 0.5) / 3.0
			draw_line(Vector2(x - 1.5, 2.0), Vector2(x + 1.5, LEAF_DEPTH), Colors.HULL_DARK, 1.0)

func _draw_beam(open: float) -> void:
	var glow := Colors.PRIMARY
	var pulling := 1.0 if not _taking.is_empty() else 0.6
	var half := HATCH_HALF * open
	var base := glow * Color(1, 1, 1, 0.16 * open * pulling)
	var gone := glow * Color(1, 1, 1, 0.0)
	draw_polygon(PackedVector2Array([
		Vector2(-half, 0.0), Vector2(half, 0.0),
		Vector2(half + 14.0, -BEAM_HEIGHT), Vector2(-half - 14.0, -BEAM_HEIGHT),
	]), PackedColorArray([base, base, gone, gone]))
	# Bands of light running down the shaft: the pull
	var bands := 5
	for i in bands:
		var f := fposmod(float(i) / bands + _clock * 0.45, 1.0)
		var y := -BEAM_HEIGHT * (1.0 - f)
		var w := lerpf(half, half + 14.0, 1.0 - f)
		var a := 0.22 * open * pulling * (1.0 - f) * f * 4.0
		draw_line(Vector2(-w, y), Vector2(w, y), glow * Color(1, 1, 1, a), 2.0)
