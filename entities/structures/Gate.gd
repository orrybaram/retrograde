extends RigidBody2D
class_name Gate

## The dormant Gate in orbit around a planet. Powering it brings that planet's Module
## online; a Module never goes back offline, so a Gate is powered once and stays powered.
##
## Drawn in code: nine quarried blocks set in a ring, weathered at the edges, thick
## enough to throw a shadow on their outer face and to show a cut end where each one
## stops. The whole inner face is carved with a script nobody has read in a long time.
## A docking berth lies across the gap they leave at the bottom, braced to the two
## blocks either side of it.
##
## The block at the top is the keystone: wider than the rest, standing proud of the
## ring and carrying a sigil no other block does. It is what a pilot lines up on coming in.
##
## Powering the Module lights what is cut into the Gate, not the rock: the script wakes
## up and a reading head travels it, the sigil comes up, and the channel behind the
## blocks fills with the Titan's purple. The stone itself only catches the spill.
##
## Orbits its parent planet with the same OrbitalMotion component the station uses, and
## docks with the same rules as a port: the berth is the dock surface, the ship comes
## in slow and lined up, and GateDockedState clamps it there.
##
## Unidentified until flown to: it is an unnamed ring on the minimap until
## the ship gets inside Identifiable.RANGE of it, at which point the Guide says what it
## is and the chart names it. The Guide never points at one beforehand.
##
## One Gate in the system is not a planet's: the Core's Gate at the Sun Station, which
## waits on all five Modules rather than on Stores (`is_core`).
##
## The Veld Gate is `broken`: four chunks (GateChunks) broke clean out of its ring, and each
## is a bare jagged hole, nothing lit and nothing in it, with space showing through. A chunk
## let go of beside its own hole is drawn back in (GateHole) and is plain rock from then on,
## a faint crack round it (Progress.FITTED_STONES). Nothing lights per fit: with the fourth
## home the Module comes online for nothing, the ring powers up as any Gate's does, and
## Dalla says so (CrewLines.GATE_POWERED). A broken Gate takes no Stores.
##
## One chunk, the floater (GateChunks.FLOATER), drifts just outside its own hole until it is
## fitted, in every save, so the job reads at a glance: lodged to the Gate (Freight.lodge_in)
## so it keeps pace with the orbit, turning slowly where it hangs (FLOATER_SPIN) and shedding dust (ChunkDust), and found again, re-lodged or put back on every new game
## and load (ensure_floater, Mount.ensure_section's pattern). The magnet breaks it free like
## any lodged piece; let go of anywhere else, it stays there.
##
## Another, stone 2 (GateChunks.STONE_2), is buried in a boulder out past the ring (GateRock,
## a child of this Gate, so it rides the orbit), from the first day in every save until it is
## fitted: only the Burn tears it out. It is put back in the rock on every new game and load
## while still buried, or while no copy of it is anywhere (ensure_stone_2).

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")
const MSG_IDENTIFIED = preload("res://entities/Robot/radio/messages/gate_identified.tres")

## Ring radius, to the middle of the blocks; the Gate reads about 520 px across, big
## enough that the ship is small inside it.
const RADIUS := 230.0
## Blocks around the ring, and the mouth they leave open at the bottom.
const SEGMENTS := 9
const MOUTH_ANGLE := deg_to_rad(50.0)
## How thick a block is, radially.
const RING_WIDTH := 60.0
## The keystone: which block it is, how much wider than the others, and how far it
## stands out past the ring. SEGMENTS is odd so the middle block sits dead opposite
## the mouth, at the top: eight plain blocks and the keystone, about ten block widths
## round the ring.
const KEYSTONE := SEGMENTS / 2
const KEYSTONE_WIDE := 1.5
const KEYSTONE_PROUD := 13.0
## The open joint between two blocks, px along the ring.
const BLOCK_GAP := 8.0
## The script is laid out by arc length, so a wider block simply carries more of it.
const GLYPH_SPACING := 17.0
## How tall a character of the script stands, radially, before the keystone's boost.
const GLYPH_HEIGHT := Vector2(10.0, 14.0)
## How much of the ring the reading head lights behind it, as a share of the whole.
const READ_TAIL := 0.26
## Half the width of the docking berth laid across the mouth. Ship-sized, not
## ring-sized: the mouth is wider than the berth, and braces carry it to the blocks.
const BERTH_HALF := 44.0
## How close the ship has to be to the berth to dock (the port's range).
const DOCK_DISTANCE := 60.0
## Seconds for the ring to come up to full once the Module is online.
const POWER_UP_TIME := 1.6

## The Modules the Titan is made of, one per planet. The Core is a separate, final
## state, not a sixth Module.
const MODULE_COUNT := 5

## What the Titan asks for this Module, in Stores.
@export var power_cost: int = 600

## The Core's Gate, beside the Sun Station: the Titan's sixth part rather than a
## planet's Module. It takes power only once all five Modules are online, it is never
## a transit destination, and powering it is the endgame — still to be designed, so
## for now it sits there inert.
@export var is_core: bool = false

## Chunks of the ring are missing (GateChunks): only the Veld Gate. Powered by fitting them
## all back (GateHole), never by Stores.
@export var broken := false

# Orbital parameters (passed to OrbitalMotion component)
@export var orbital_distance: float = 10000.0
@export var period_days: int = 0  # Whole days per lap (0 = holds still)
@export var retrograde: bool = false  # Laps the other way round
@export_range(0, 360) var initial_angle_degrees: float = 0.0
var initial_angle: float:
	get: return deg_to_rad(initial_angle_degrees)
@export var enable_orbiting: bool = true

## Geostationary station-keeping: a sibling body in the same orbit system (a moon,
## usually) that this Gate holds the line on. Set, the Gate runs that body's orbit's
## period and phase instead of its own, so on every day it sits on the line between the
## planet and that body — flown up to, the moon is dead ahead through the ring, and it
## never has to be chased round the planet. `orbital_distance` still says how far out
## the Gate rides, and wants to be inside the body it follows.
@export var geosync_with: NodePath

var parent_planet: Planet = null
var minimap_target: GateMinimapTarget = null

var _orbital_motion = null  # OrbitalMotion
## The stonework, cut once in _ready and drawn every frame after that.
var _blocks: Array[PackedVector2Array] = []
var _bounds: Array = []   # per block: {from, to, mid}
var _script_lines: Array = []  # per block: Array of {t, lines}
var _sigil := PackedVector2Array()
var _clock := 0.0
var _glow := 0.0  # 0 dormant, 1 fully powered; ramps on power-up
var _ship: Node2D = null  # cached for the identification check
## A broken Gate's holes, by chunk id, and the ring as cut by the ones still open: which
## chunks were open when it was last cut (_holes_key), the cutters, each block's pieces, and
## the channel's.
var _holes: Dictionary = {}
var _holes_key := ""
var _cutters: Array[PackedVector2Array] = []
var _cut_blocks: Array = []
var _cut_channel: Array[PackedVector2Array] = []
## The boulder stone 2 is buried in (GateRock): only on a broken Gate.
var rock: GateRock = null

## Get current orbital angle (delegates to OrbitalMotion)
var orbital_angle: float:
	get:
		return _orbital_motion.orbital_angle if _orbital_motion else 0.0

func _ready() -> void:
	add_to_group("gates")
	add_to_group("dockable")

	var parent := get_parent()
	if parent is Planet:
		parent_planet = parent as Planet
		lock_rotation = true
		_setup_orbital_motion(parent_planet)

	_cut_the_stone()
	_place_the_berth()
	if broken:
		_make_holes()
		_place_the_rock()
		EventBus.planets_restored.connect(_check_stones)
		EventBus.planets_restored.connect(ensure_floater)
		EventBus.planets_restored.connect(ensure_stone_2)
		_check_stones.call_deferred()
		_recut_holes()

	# A Gate powered in an earlier session is already lit when the world loads
	if is_powered():
		_glow = 1.0

	_register_with_minimap.call_deferred()

func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.new()
	_orbital_motion.auto_initialize = false
	_orbital_motion.orbital_distance = orbital_distance
	_orbital_motion.period_days = period_days
	_orbital_motion.retrograde = retrograde
	_orbital_motion.initial_angle = initial_angle
	_orbital_motion.eccentricity = 0.0  # circular
	_orbital_motion.enable_orbiting = enable_orbiting
	_orbital_motion.position_mode = OrbitalMotionClass.PositionMode.LOCAL
	add_child(_orbital_motion)
	_orbital_motion.initialize(body)
	# Deferred: the body being followed has to have built its own orbit first, and the
	# scene makes no promise about which of two siblings is ready before the other.
	_lock_to_geosync.call_deferred()

## Take the followed body's orbit as this Gate's angle source. A path that leads
## nowhere, or to something that doesn't orbit, leaves the Gate on its own orbit.
func _lock_to_geosync() -> void:
	if geosync_with.is_empty() or _orbital_motion == null:
		return
	var body := get_node_or_null(geosync_with)
	if body == null:
		push_warning("Gate %s: geosync_with points at nothing (%s)" % [name, geosync_with])
		return
	var source = body.get("_orbital_motion")
	if source == null:
		push_warning("Gate %s: %s has no orbit to hold station on" % [name, body.name])
		return
	_orbital_motion.angle_source = source
	_orbital_motion.place_for_day(Calendar.day)  # it was placed on its own angle until now

func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		minimap_target = GateMinimapTarget.new(self)
		minimap.register_target(minimap_target)

func _exit_tree() -> void:
	if minimap_target:
		var minimap := Minimap.get_instance(get_tree())
		if minimap:
			minimap.unregister_target(minimap_target)
		minimap_target = null

## The berth's collision sits across the mouth wherever the ring puts it, so the scene
## never carries its own copy of RADIUS.
func _place_the_berth() -> void:
	var berth := get_node_or_null("Berth") as CollisionShape2D
	if berth:
		berth.position = Vector2(0, RADIUS)

# --- State -------------------------------------------------------------------

## What it reads as up close (Readout, undecipherable for now): what it would say once the
## ship can make it out.
func readout_rows() -> Array[ReadoutRow]:
	return [ReadoutRow.make("STATE", "POWERED" if is_powered() else "DORMANT"),
		ReadoutRow.make("MODULE", "ONLINE" if is_powered() else "OFFLINE")]

## Where the lock closes when it is read (ReadoutLock): the ring it draws.
func readout_bounds() -> Rect2:
	var r := RADIUS * global_scale.x
	return Rect2(global_position - Vector2(r, r), Vector2(r, r) * 2.0)

## The planet whose Module this Gate powers; the key both are saved under.
func save_key() -> String:
	return parent_planet.save_key() if parent_planet else ""

func _game_state() -> GameState:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("game_state") as GameState

## True once this Gate's Module is online.
func is_powered() -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.holds(Progress.POWERED_GATES, save_key())

## True once the Guide has named this Gate. Until then the minimap reads `? ? ?`.
func is_identified() -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.holds(Progress.IDENTIFIED_GATES, save_key())

## Names the Gate. The Guide's line is `once` per save, so only the first Gate the
## player ever reaches gets a word about it; every later one flips silently.
## Returns true when this call is what identified it.
func identify() -> bool:
	var gs := _game_state()
	if gs == null or not gs.progress.mark(Progress.IDENTIFIED_GATES, save_key()):
		return false
	EventBus.radio_message_requested.emit(MSG_IDENTIFIED)
	return true

## Identifies the Gate once the ship is close enough to make it out, and not before.
func identify_if_near(ship_position: Vector2) -> bool:
	if is_identified() or not Identifiable.in_range(ship_position, global_position):
		return false
	return identify()

## Whether the player can pay for it right now.
func can_afford(gs: GameState) -> bool:
	return gs != null and gs.stores >= power_cost

## True once every Module is online, which is all the Core's Gate is waiting for. A
## planet's Gate only ever waits on Stores.
func modules_ready(gs: GameState) -> bool:
	return gs != null and gs.titan_influence() >= MODULE_COUNT

## Whether this Gate can be reached through the network once it is powered. The Core's
## Gate is the endgame, never somewhere to travel to.
func offers_transit() -> bool:
	return not is_core

## Pay the cost and bring this planet's Module online. Returns false if it is already
## online or the Stores aren't there; nothing is charged in that case.
func power(gs: GameState) -> bool:
	# The Core is not a Module, and what happens when it comes online is a later
	# endgame issue: its Gate charges nothing and brings nothing online yet. A broken
	# Gate is powered by its chunks, not Stores (chunk_home).
	if is_core or broken:
		return false
	var key := save_key()
	if gs == null or key == "" or gs.progress.holds(Progress.POWERED_GATES, key) or not can_afford(gs):
		return false
	gs.stores -= power_cost
	gs.progress.mark(Progress.POWERED_GATES, key)
	_glow = 0.0
	return true

# --- The broken ring -----------------------------------------------------------

func _make_holes() -> void:
	for id in GateChunks.COUNT:
		var hole := GateHole.new()
		hole.name = "Hole%d" % id
		hole.chunk_id = id
		hole.transform = GateChunks.seated(id)
		add_child(hole)
		_holes[id] = hole

## Whether chunk `id` is back in this broken Gate's ring (in the ledger; it may still be on
## its way in).
func is_chunk_fitted(id: int) -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.holds(Progress.FITTED_STONES, str(id))

## How many chunks are back in the ring.
func fitted_count() -> int:
	var n := 0
	for id in GateChunks.COUNT:
		if is_chunk_fitted(id):
			n += 1
	return n

## The chunks still out of a broken Gate's ring, by id; none for a whole Gate.
func unfitted_chunks() -> Array[int]:
	var out: Array[int] = []
	if not broken:
		return out
	for id in GateChunks.COUNT:
		if not is_chunk_fitted(id):
			out.append(id)
	return out

## Where chunk `id` sits once home, world space: its own frame (Lug outboard) in the ring.
func chunk_pose(id: int) -> Transform2D:
	return global_transform * GateChunks.seated(id)

## The hole chunk `id` goes into, or null on a whole Gate.
func hole_for(id: int) -> GateHole:
	return _holes.get(id) as GateHole

## How far outside its hole a loose chunk sits (loose_pose): past half its own depth, this
## much more (px, Gate frame).
const LOOSE_GAP := 60.0
## And turned this far off its seated angle (rad), so it reads as loose, not seated.
const LOOSE_TURN := 0.25
## The floater turns slowly where it hangs (rad/s): about two and a half minutes a turn.
const FLOATER_SPIN := 0.04

## Where chunk `id` drifts just outside its own hole, in the Gate's frame: its seated pose
## pushed out along the hole's radial, past the ring's outer face, and turned a little.
func loose_pose(id: int) -> Transform2D:
	var seated := GateChunks.seated(id)
	var depth := Freight.bounds(GateChunks.outline(id)).size.x
	var out := Vector2.from_angle(GateChunks.mid(id))
	return Transform2D(seated.get_rotation() + LOOSE_TURN, seated.origin + out * (depth * 0.5 + LOOSE_GAP))

## Chunk `id` loose in the world (a ScrapBlock still in the freight group), or null.
func find_chunk(id: int) -> ScrapBlock:
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.chunk == id and not block.is_queued_for_deletion():
			return block
	return null

## Where a chunk spawned for this Gate goes: beside the ship, as any Freight is.
func _world() -> Node:
	var ship := get_tree().get_first_node_in_group("ship")
	if ship:
		return ship.get_parent()
	return parent_planet.get_parent() if parent_planet and parent_planet.get_parent() else get_parent()

## Spawn chunk `id` loose at loose_pose (in the world, not lodged).
func spawn_loose_chunk(id: int) -> ScrapBlock:
	var block := ScrapBlock.make_chunk(id)
	_world().add_child(block)
	block.global_transform = global_transform * loose_pose(id)
	return block

## The floater is never lost: while it is out of the ring and no copy of it is anywhere in the
## world (a new game, or a save from before chunks), one is put back drifting beside its hole,
## lodged to the Gate. A copy put back from a save still lodged is lodged to the Gate again.
## One let go of elsewhere stays where it is. A loose copy of any chunk already fitted (a dev
## edit) is freed.
func ensure_floater() -> void:
	if not broken or not is_inside_tree() or _game_state() == null:
		return
	for id in GateChunks.COUNT:
		if is_chunk_fitted(id):
			var stale := find_chunk(id)
			while stale:
				var carrier := stale.get_parent()  # untyped: a Ship's states name this class
				if carrier and carrier.has_method("discard_freight"):
					carrier.call("discard_freight")
				stale.remove_from_group("freight")
				stale.queue_free()
				stale = find_chunk(id)
	var floater_id := GateChunks.FLOATER
	if is_chunk_fitted(floater_id):
		return
	var piece := find_chunk(floater_id)
	var pose := loose_pose(floater_id)
	if piece == null:
		piece = spawn_loose_chunk(floater_id)
		piece.lodge_in(self, pose.origin)
	elif piece.lodged:
		piece.lodge_in(self, piece.lodged_offset)
	if piece.lodged:
		piece.lodged_spin = FLOATER_SPIN
		ChunkDust.shed(self, piece)

## The boulder stone 2 is buried in, out along its hole (GateRock.home), and the grit it shed on
## the way there (StoneTrail).
func _place_the_rock() -> void:
	rock = GateRock.new()
	rock.name = "Rock"
	rock.position = GateRock.home()
	add_child(rock)
	var trail := StoneTrail.new()
	trail.name = "StoneTrail"
	trail.lay_toward(rock.position, GateRock.RADIUS)
	add_child(trail)

## Stone 2 is never lost: while it is out of the ring and no copy of it is anywhere in the
## world (a new game, or a save from before it), one is buried in the rock (GateRock.bury). A
## copy put back from a save still buried is sunk in the rock again where it was. One torn out
## stays wherever it is. The rock's junk plating is put out once a save, too
## (GateRock.ensure_plating).
func ensure_stone_2() -> void:
	var id := GateChunks.STONE_2
	if not broken or rock == null or not is_inside_tree() or _game_state() == null:
		return
	rock.ensure_plating(_game_state().progress, _world())
	if is_chunk_fitted(id):
		return
	var piece := find_chunk(id)
	if piece == null:
		piece = ScrapBlock.make_chunk(id)
		_world().add_child(piece)
		piece.buried = true
	if piece.is_buried():
		rock.bury(piece)

## A chunk has been drawn all the way in (GateHole): with the last one home, power up. Either
## way the fit is announced (EventBus.stone_fitted), for the crew to react to one that powered
## nothing (CrewChatter).
func chunk_home(id: int) -> void:
	var was_powered := is_powered()
	_check_stones()
	EventBus.stone_fitted.emit(id, is_powered() and not was_powered)

## Every chunk home and the Module not yet online: it comes online for nothing, the ring
## powers up as any Gate's does (_glow from 0), and Dalla says so, once (the mark is the
## once: a reload finds it powered and says nothing).
func _check_stones() -> void:
	var gs := _game_state()
	if not broken or gs == null or save_key() == "":
		return
	_settle_old_save(gs)
	if fitted_count() < GateChunks.COUNT:
		return
	for id in _holes:
		if (_holes[id] as GateHole).is_seating():
			return  # the last one isn't home yet: chunk_home comes back here
	if not gs.progress.mark(Progress.POWERED_GATES, save_key()):
		return
	_glow = 0.0
	# Placeholder lines (CrewLines.GATE_POWERED): the user is rewriting them
	for line in CrewLines.GATE_POWERED:
		RobotRadio.crew(line[0], line[1])

## A save from before the chunks, put right silently (no crew line): a Veld Gate already
## powered with Stores is whole, all four chunks in; one whose day 3 is done (DAY_3_DONE) had
## its stone (STONE_1) taken in at SRV-7's cargo bay, so that one is home. ensure_floater (after this on
## a load) frees any loose copy of a chunk marked here.
func _settle_old_save(gs: GameState) -> void:
	if gs.progress.holds(Progress.POWERED_GATES, save_key()):
		for id in GateChunks.COUNT:
			gs.progress.mark(Progress.FITTED_STONES, str(id))
		return
	if gs.progress.flagged(Progress.DAY_3_DONE) and not is_chunk_fitted(GateChunks.STONE_1) and find_chunk(GateChunks.STONE_1) == null:
		gs.progress.mark(Progress.FITTED_STONES, str(GateChunks.STONE_1))

## Which holes are open (not fitted, or a chunk still on its way in), as a key.
func _open_holes_key() -> String:
	var key := ""
	for id in GateChunks.COUNT:
		var hole := _holes.get(id) as GateHole
		if not is_chunk_fitted(id) or (hole and hole.is_seating()):
			key += str(id)
	return key

## Cut the open holes out of the blocks and the channel: clean through, so there is only
## space where a chunk was. Only when which holes are open changes.
func _recut_holes() -> void:
	var key := _open_holes_key() if broken else ""
	if key == _holes_key and not _cut_blocks.is_empty():
		return
	_holes_key = key
	_cutters.clear()
	for c in key:
		_cutters.append(_cutter(int(c)))
	_cut_blocks.clear()
	for i in SEGMENTS:
		_cut_blocks.append(_cut_all([_blocks[i]]))
	_cut_channel.assign(_cut_all([_channel_polygon()]))
	for lines in _script_lines:
		for rune in lines:
			var pts: PackedVector2Array = rune["lines"]
			rune["cut"] = _in_hole((pts[0] + pts[1]) * 0.5)

## Chunk `id`'s outline, its outer and inner faces pushed well past the rock's weathered
## edges so the hole goes clean through, leaving no lip of stone across it.
func _cutter(id: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in GateChunks.gate_polygon(id):
		var r := p.length()
		var at := p
		if r >= RADIUS + RING_WIDTH / 2.0 - 4.0:
			at = p.normalized() * (r + 30.0)
		elif r <= RADIUS - RING_WIDTH / 2.0 + 4.0:
			at = p.normalized() * (r - 30.0)
		out.append(at)
	return out

## `polys` less every open hole. Slivers left between a hole and a joint are dropped.
func _cut_all(polys: Array) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	pieces.assign(polys)
	for cutter in _cutters:
		var next: Array[PackedVector2Array] = []
		for piece in pieces:
			for left in Geometry2D.clip_polygons(piece, cutter):
				if not Geometry2D.is_polygon_clockwise(left) and _area(left) >= MIN_PIECE_AREA:
					next.append(left)
		pieces = next
	return pieces

## The smallest piece of a cut block that is still drawn (px²).
const MIN_PIECE_AREA := 60.0

static func _area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	for i in poly.size():
		sum += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(sum) * 0.5

func _in_hole(at: Vector2) -> bool:
	for cutter in _cutters:
		if Geometry2D.is_point_in_polygon(at, cutter):
			return true
	return false

## The channel behind the blocks, as a polygon to cut.
func _channel_polygon() -> PackedVector2Array:
	var half := (RING_WIDTH - 16.0) / 2.0
	var pts := PackedVector2Array()
	var steps := 160
	for s in steps + 1:
		pts.append(_polar(_arc_start() + _arc_span() * s / steps, RADIUS + half))
	for s in range(steps, -1, -1):
		pts.append(_polar(_arc_start() + _arc_span() * s / steps, RADIUS - half))
	return pts

# --- Dockable ----------------------------------------------------------------

## The berth sits across the mouth at the bottom of the ring, so a docked ship
## rests inside it.
func get_dock_position() -> Vector2:
	return to_global(Vector2(0, RADIUS))

func get_dock_rotation() -> float:
	return global_rotation

func get_dock_distance() -> float:
	return DOCK_DISTANCE

func get_dock_velocity() -> Vector2:
	return linear_velocity

## A Gate's berth always takes a ship.
func accepts_docking() -> bool:
	return true

## The berth's own frame: the docked ship is held just above its origin.
func get_dock_transform() -> Transform2D:
	return Transform2D(global_rotation, get_dock_position())

# --- Drawing -----------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	if is_powered():
		_glow = minf(_glow + delta / POWER_UP_TIME, 1.0)
	else:
		# A Module never goes offline mid-run, but a new game clears every one of them
		# under Gates that are already lit. The ring follows the state back down rather
		# than carrying the last run's light into the new one.
		_glow = 0.0
	_watch_for_the_ship()
	if broken:
		_recut_holes()
	queue_redraw()

## The only trigger for identification: the player flying within reach of the thing.
func _watch_for_the_ship() -> void:
	if is_identified():
		return
	if not is_instance_valid(_ship):
		_ship = get_tree().get_first_node_in_group("ship") as Node2D
	if is_instance_valid(_ship):
		identify_if_near(_ship.global_position)

func _draw() -> void:
	var stone := _stone()
	# The channel behind the blocks. Dead rock while dormant, and the way the Module's
	# light gets out once it is running. Not where a hole is: that is clean through.
	var channel := Colors.SPACE_BG.lerp(Colors.TITAN, _glow * 0.6)
	if _cutters.is_empty():
		draw_arc(Vector2.ZERO, RADIUS, _arc_start(), _arc_start() + _arc_span(), 160,
			channel, RING_WIDTH - 16.0, true)
	else:
		for piece in _cut_channel:
			draw_colored_polygon(piece, channel)

	for i in SEGMENTS:
		_draw_block(i, stone)
	if broken:
		_draw_fitted(stone)
	for i in SEGMENTS:
		_draw_script(i)

	_draw_halo()
	_draw_sigil(stone)
	_draw_berth(stone)

# --- The stonework -----------------------------------------------------------

## Cut the blocks and carve them, once. The weathering is random but stable: a Gate
## looks the same every time you fly back to it, and two Gates don't look alike.
##
## The generator is this Gate's own. Drawing never touches the RNG autoload — that one
## rolls gameplay, and taking numbers out of it here would shift what the game hands
## the player.
func _cut_the_stone() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash("gate:" + save_key())

	var gap := BLOCK_GAP / RADIUS
	var total := float(SEGMENTS - 1) + KEYSTONE_WIDE
	var cursor := _arc_start()
	for i in SEGMENTS:
		var arc: float = _arc_span() * (KEYSTONE_WIDE if i == KEYSTONE else 1.0) / total
		var from := cursor
		var to := cursor + arc - gap
		cursor += arc
		_bounds.append({"from": from, "to": to, "mid": (from + to) / 2.0})
		_blocks.append(_cut_block(r, from, to, i == KEYSTONE))
		_script_lines.append(_carve_script(r, from, to, i == KEYSTONE))

	# The keystone's sigil: one character, larger than the script and barred top and
	# bottom, set into the block above the writing.
	var mid: float = _bounds[KEYSTONE]["mid"]
	var strokes := _rune(r, 28.0)
	strokes.append(PackedVector2Array([Vector2(-10, 15), Vector2(10, 15)]))
	strokes.append(PackedVector2Array([Vector2(-7, -16), Vector2(7, -16)]))
	_sigil = _lay_flat(strokes, mid, RADIUS + 3.0)

## One block: both edges walked with a slow wander, so the rock reads as split and
## weathered rather than turned on a lathe.
func _cut_block(r: RandomNumberGenerator, from: float, to: float, key: bool) -> PackedVector2Array:
	var proud: float = KEYSTONE_PROUD if key else 0.0
	var outer := RADIUS + RING_WIDTH / 2.0 + proud
	var inner := RADIUS - RING_WIDTH / 2.0 - proud * 0.35
	var out_wander := _wander(r, 6.0)
	var in_wander := _wander(r, 4.0)
	var pts := PackedVector2Array()
	var steps := 10
	for s in steps + 1:
		var t := float(s) / steps
		pts.append(_polar(lerpf(from, to, t), outer + _wander_at(out_wander, t)))
	for s in range(steps, -1, -1):
		var t := float(s) / steps
		pts.append(_polar(lerpf(from, to, t), inner + _wander_at(in_wander, t)))
	return pts

## The writing along one block's inner face. Every character is laid flat against the
## ring here and kept as finished line pairs, so drawing it is just lines and a colour.
func _carve_script(r: RandomNumberGenerator, from: float, to: float, key: bool) -> Array:
	var band := RADIUS - RING_WIDTH / 2.0 + 16.0
	var count := int((to - from) * RADIUS / GLYPH_SPACING)
	var out: Array = []
	for g in count:
		var a: float = lerpf(from, to, (float(g) + 0.5) / count)
		var height := r.randf_range(GLYPH_HEIGHT.x, GLYPH_HEIGHT.y) * (1.15 if key else 1.0)
		out.append({
			"t": (a - _arc_start()) / _arc_span(),
			"key": key,
			"lines": _lay_flat(_rune(r, height), a, band),
		})
	return out

## One character of the script: a stem with a few branches, and sometimes a bar across
## the head.
func _rune(r: RandomNumberGenerator, height: float) -> Array:
	var strokes: Array = []
	strokes.append(PackedVector2Array([Vector2(0, -height / 2.0), Vector2(0, height / 2.0)]))
	for i in r.randi_range(1, 3):
		var y := r.randf_range(-height / 2.0 + 1.0, height / 2.0 - 1.0)
		var w := height * r.randf_range(0.28, 0.5) * (1.0 if r.randf() < 0.5 else -1.0)
		strokes.append(PackedVector2Array([Vector2(0, y), Vector2(w, y + r.randf_range(-2.5, 2.5))]))
	if r.randf() < 0.4:
		strokes.append(PackedVector2Array([
			Vector2(-height * 0.3, -height / 2.0 - 1.5),
			Vector2(height * 0.3, -height / 2.0 - 1.5)]))
	return strokes

## Turn a character's strokes into point pairs sitting on the ring at `angle`, facing
## the centre.
func _lay_flat(strokes: Array, angle: float, radius: float) -> PackedVector2Array:
	var at := _polar(angle, radius)
	var out := PackedVector2Array()
	for stroke in strokes:
		out.append(at + (stroke[0] as Vector2).rotated(angle + PI / 2.0))
		out.append(at + (stroke[1] as Vector2).rotated(angle + PI / 2.0))
	return out

## Three harmonics with random phase. Sampled along an edge this gives rock that has
## weathered — long swells, the odd chip — where per-point randomness only ever gives
## sawtooth noise.
func _wander(r: RandomNumberGenerator, amplitude: float) -> Array:
	var out: Array = []
	for i in 3:
		out.append({
			"a": amplitude * r.randf_range(0.35, 1.0) / (i + 1.0),
			"f": (i + 1) * r.randf_range(1.6, 3.4),
			"p": r.randf() * TAU,
		})
	return out

func _wander_at(w: Array, t: float) -> float:
	var v := 0.0
	for h in w:
		v += h["a"] * sin(h["f"] * t * TAU + h["p"])
	return v

static func _polar(angle: float, radius: float) -> Vector2:
	return Vector2(cos(angle), sin(angle)) * radius

func _arc_span() -> float:
	return TAU - MOUTH_ANGLE

func _arc_start() -> float:
	return PI / 2.0 + MOUTH_ANGLE / 2.0

## Quarried rock. The stone only ever catches the spill of the Module's light; what
## actually lights up is what was cut into it.
func _stone() -> Color:
	return Colors.HULL_MID.darkened(0.18).lerp(
		Colors.HULL_MID.darkened(0.12).lerp(Colors.TITAN, 0.18), _glow)

# --- The parts ---------------------------------------------------------------

## One block: the rock, the shadow it throws outward, the lip that catches light on the
## inside, and the cut ends that show how thick it is.
func _draw_block(i: int, stone: Color) -> void:
	var b: Dictionary = _bounds[i]
	var from: float = b["from"]
	var to: float = b["to"]
	var key := i == KEYSTONE
	var proud: float = KEYSTONE_PROUD if key else 0.0

	if _cutters.is_empty():
		draw_colored_polygon(_blocks[i], stone.lightened(0.07) if key else stone)
		draw_polyline(_blocks[i], stone.darkened(0.55), 2.4, true)
	else:
		# Cut by a hole: each piece left, its broken faces outlined like its own edges
		for piece: PackedVector2Array in _cut_blocks[i]:
			draw_colored_polygon(piece, stone.lightened(0.07) if key else stone)
			var edge := piece.duplicate()
			edge.append(piece[0])
			draw_polyline(edge, stone.darkened(0.55), 2.4, true)
	_draw_arc_cut(RADIUS + RING_WIDTH / 2.0 + proud - 4.0, from, to, stone.darkened(0.42), 8.0)
	_draw_arc_cut(RADIUS - RING_WIDTH / 2.0 + 5.0, from, to, stone.lightened(0.14 if key else 0.1), 3.5)
	for a in [from, to]:
		if _in_hole(_polar(a, RADIUS)):
			continue
		draw_line(_polar(a, RADIUS - RING_WIDTH / 2.0 - proud * 0.35),
			_polar(a, RADIUS + RING_WIDTH / 2.0 + proud), stone.darkened(0.5), 3.5)

## An arc along a block, broken off wherever an open hole is.
func _draw_arc_cut(radius: float, from: float, to: float, color: Color, width: float) -> void:
	if _cutters.is_empty():
		draw_arc(Vector2.ZERO, radius, from, to, 48, color, width, true)
		return
	var run := PackedVector2Array()
	for s in 49:
		var at := _polar(lerpf(from, to, s / 48.0), radius)
		if _in_hole(at):
			if run.size() >= 2:
				draw_polyline(run, color, width, true)
			run.clear()
		else:
			run.append(at)
	if run.size() >= 2:
		draw_polyline(run, color, width, true)

## The chunks back in a broken Gate's ring: plain rock like the rest of it, with a faint
## crack round each. Nothing lights for a fit; once the ring is powered the crack carries a
## trace of the light.
func _draw_fitted(stone: Color) -> void:
	for id in GateChunks.COUNT:
		if str(id) in _holes_key or not is_chunk_fitted(id):
			continue
		var poly := GateChunks.gate_polygon(id)
		draw_colored_polygon(poly, stone)
		var crack := poly.duplicate()
		crack.append(poly[0])
		draw_polyline(crack, Color(stone.darkened(0.6), 0.5).lerp(Color(Colors.TITAN, 0.5), _glow), 1.2, true)

## The script on one block. Powered, a reading head runs the whole ring and each
## character lights as it passes, fading out behind it. Dormant, nothing runs and the
## carving is barely there at all.
func _draw_script(i: int) -> void:
	var head := fmod(_clock * 0.16, 1.0)
	for rune in _script_lines[i]:
		if rune.get("cut", false):
			continue
		var behind: float = fposmod(head - rune["t"], 1.0)
		var read: float = clampf(1.0 - behind / READ_TAIL, 0.0, 1.0)
		var carve := Color(Colors.PRIMARY, 0.1 if rune["key"] else 0.07)
		var color := carve.lerp(Color(Colors.TITAN, 0.3 + 0.7 * read), _glow)
		var width := 1.3 + _glow * read * 1.2
		var lines: PackedVector2Array = rune["lines"]
		var j := 0
		while j + 1 < lines.size():
			draw_line(lines[j], lines[j + 1], color, width)
			j += 2

## The sigil on the keystone, and the light behind it. It is the one character that is
## lit while the Gate is dead, and only faintly.
func _draw_sigil(stone: Color) -> void:
	var mid: float = _bounds[KEYSTONE]["mid"]
	var at := _polar(mid, RADIUS + 3.0)
	var breath := 0.75 + 0.25 * sin(_clock * 1.2)
	if _glow > 0.0:
		draw_circle(at, 28.0, Color(Colors.TITAN, _glow * 0.16 * breath))
		draw_circle(at, 15.0, Color(Colors.TITAN, _glow * 0.2 * breath))
	var color := Color(Colors.PRIMARY, 0.16 * breath).lerp(
		Color(Colors.TITAN, 0.55 + 0.45 * breath), _glow)
	var j := 0
	while j + 1 < _sigil.size():
		draw_line(_sigil[j], _sigil[j + 1], color, 2.2 + _glow * 1.0)
		j += 2
	# A cut frame down both sides, so the sigil reads as set into the block.
	var b: Dictionary = _bounds[KEYSTONE]
	var inset := 9.0 / RADIUS
	for edge in [b["from"] + inset, b["to"] - inset]:
		draw_line(_polar(edge, RADIUS - 20.0), _polar(edge, RADIUS + 26.0),
			stone.darkened(0.45), 2.0)

## The Module's light, bled out past the rock.
func _draw_halo() -> void:
	if _glow <= 0.0:
		return
	for i in 3:
		draw_arc(Vector2.ZERO, RADIUS + RING_WIDTH / 2.0 + i * 7.0,
			_arc_start(), _arc_start() + _arc_span(), 128,
			Color(Colors.TITAN, _glow * 0.22 / (i + 1.0)), 5.0, true)

## The berth across the mouth: a cut stone braced to the cut ends of the two blocks
## either side of it, with the ship resting on it. The lit line along its head is the
## same light the script runs on.
func _draw_berth(stone: Color) -> void:
	for horn in [_bounds[0]["from"], _bounds[SEGMENTS - 1]["to"]]:
		var side := signf(cos(horn))
		var brace := PackedVector2Array([
			Vector2(side * (BERTH_HALF - 4), RADIUS - 6),
			_polar(horn, RADIUS - 6.0),
			_polar(horn, RADIUS + 18.0),
			Vector2(side * (BERTH_HALF - 4), RADIUS + 12),
		])
		draw_colored_polygon(brace, stone.darkened(0.3))
		draw_polyline(brace, stone.darkened(0.55), 2.0, true)
	var slab := PackedVector2Array([
		Vector2(-BERTH_HALF - 10, RADIUS - 8), Vector2(BERTH_HALF + 9, RADIUS - 9),
		Vector2(BERTH_HALF + 12, RADIUS + 8), Vector2(-BERTH_HALF - 13, RADIUS + 7),
	])
	draw_colored_polygon(slab, stone.lightened(0.05))
	draw_polyline(slab, stone.darkened(0.55), 2.4, true)
	draw_line(Vector2(-BERTH_HALF, RADIUS - 4), Vector2(BERTH_HALF, RADIUS - 4),
		Color(Colors.PRIMARY, 0.12).lerp(Color(Colors.TITAN, 0.8), _glow), 2.0)
