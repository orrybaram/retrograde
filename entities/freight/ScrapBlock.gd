extends Freight
class_name ScrapBlock

## What the timed cuts fell a piece of scrap into: one block of salvage, too big for any
## hold, clamped and towed home like any Freight and let go at SRV-7's cargo bay. Its `value`
## (Stores) is what the cuts earned. Each cut still rolls the gems it would once have
## knocked loose (ScrapNode.drops_for_hit) and adds what they are worth (GemData), so the
## economy holds and clean cuts make a richer block. A trophy fells a bigger, heavier one.
##
## Saved like any Freight; its row carries `scrap_value`, `scrap_trophy` and `scrap_shape`
## (Freight.from_row turns such a row back into a block), `scrap_cuts` and `scrap_logs`.
## Drawn by ScrapArt as the pieces it was cut into (`logs`, their lengths), strapped together:
## each shows how clean its cut was, and their cut ends glow while fresh.
##
## The TALLOW's gate stone (`tallow`, make_tallow_stone) is one too, once it is towed out
## through the derelict's breach (InteriorHost.leave): chunk STONE_1 of the Veld Gate (below),
## shaped and drawn as it was in the hold, a Lug on each of its faces as it had aboard
## (GateChunks.face_point), and in the artifact group (TALLOW_GROUP) as it was aboard, which
## is what Dalla's lines key off (ArtifactJam). Its row carries `scrap_tallow` as well as
## `scrap_chunk`; an older save's row has only `scrap_tallow` (it was a can then), and loads
## as the stone.
##
## A chunk of the Veld Gate's ring (`chunk`, make_chunk: GateChunks) is one too: an artifact
## (no pay) the bay never takes. It is towed by one Lug on its outer face, its inner face
## leading, and let go of beside its own hole in the ring (GateHole), which draws it home.
## Its row carries `scrap_chunk` (the GateChunks id, -1 for any other block).
##
## A crate or can towed out of a derelict's hold (`crate_size`, make_crate) is one too: junk,
## worth what a debris block is (InteriorHost.roll_crate_value), drawn as the container it
## was, a Lug mid-side on each side. Its row carries `scrap_crate_w` and `scrap_crate_h`.
##
## The CALLOW's seed drawer (`seeds`, make_seeds) is one too: a steel cassette of sealed cells,
## a Lug mid-side on each side, out of the hauler's stores pod (CallowPod). Worth nothing, it
## never stacks, and the bay puts it by unpaid (ScrapIntake). Its row carries `scrap_seeds`. A
## hard knock on the nose rattles it (knocked) and is counted on it (`bumps`, its row's
## `scrap_bumps`): it never breaks, and the count is only ever the drawer's own, so a save
## holds the two as they were together.
##
## A part of the MALLOW's observation deck (`part`, make_part: GlobeParts) is one too: found adrift
## (MallowParts), worth nothing, the arm's work and never the beam's (ScrapIntake), one Lug on an
## end. Its row carries `scrap_part`.

const LABEL := "SCRAP BLOCK"
const TROPHY_LABEL := "TROPHY BLOCK"
## A third of the ship (3.0) at most for plain scrap: it tows easily. A trophy drags more.
const MASS := 1.0
const TROPHY_MASS := 1.6
## How much bigger a trophy's block is, every way.
const TROPHY_SCALE := 1.4
## How many cuts fell one (ScrapNode.NORMAL_HITS, TROPHY_HITS: copied, since ScrapNode
## names this class).
const CUTS := 3
const TROPHY_CUTS := 5

## The box the logs fill (ScrapArt.log_part), a flat end at -x for the Lug (as every Freight is).
const OUTLINE: Array[Vector2] = [Vector2(-15, -12), Vector2(16, -12), Vector2(17, 0), Vector2(16, 12), Vector2(-15, 12)]
## The body under a block of logs: clear, and gold only as it flashes on being clamped.
const NO_BODY := Color(Colors.SPACE, 0.0)
const LUG := Vector2(-16, 0)
## Which way each of a bale's Lugs faces, one to a side. The first is the one it is made with.
const LUG_SIDES: Array[Vector2] = [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]
## A load at least this long (px) is big: SRV-7's arm takes it, not the beam (ScrapIntake).
const BIG_LENGTH := 80.0
const ARTIFACT_LABEL := "ARTIFACT"
## The TALLOW's gate stone, as it was in the hold (HoldCrate's ARTIFACT: chunk STONE_1, and
## its mass; copied, so a block never names the hold's containers).
const TALLOW_MASS := 3.0
const TALLOW_LABEL := "ARTIFACT"
## ArtifactJam.GROUP (by name: a block is loaded early, before the crew's classes).
const TALLOW_GROUP := &"tallow_artifact"
## A chunk of the Veld Gate (make_chunk): about the TALLOW stone's weight.
const CHUNK_MASS := 3.0
## Unnamed on screen (Names.GATE_SHOWN), even in a save that kept an older label.
const CHUNK_LABEL := Names.GATE_SHOWN
## The show-once flag (RobotRadio.has_seen) of Bex refusing a chunk at the bay, which is where the
## pilot is told it goes back in the ring (CrewChatter.refuse).
const REFUSED_KEY := &"crew_chunk_refused"
## The CALLOW's seed drawer (make_seeds): its size, long side along x, and how far off (px) a
## Sweep still gets its answer (Freight.answer_range): from past the screen's edge.
const SEEDS_SIZE := Vector2(60, 24)
const SEEDS_MASS := 1.4
const SEEDS_LABEL := "SEED DRAWER"
const SEEDS_ANSWER_RANGE := 900.0
## Knocks on the seed drawer closer together than this (s) are one: a scrape along a hull is a
## single bump, however long it grinds on.
const KNOCK_GAP := 0.5
## How far off (px) a Sweep still gets an answer from a part of the MALLOW's deck (make_part).
const PART_ANSWER_RANGE := 1500.0
const SEEDS_STEEL := Color(0.435, 0.424, 0.376)
## Stores this block is worth, delivered.
var value := 0
var trophy := false
## Cut from dead plating (DebrisNode), not scrap a Sweep found.
var junk := false
## Read from an older save (`scrap_plating`): junk plating that drifted round stone 2's boulder,
## which GateRock.clear_old_plating takes away if it still hangs there. Never saved again.
var old_plating := false
## The prologue's buried artifact (BuriedArtifact), or the TALLOW's (`tallow`).
var artifact := false
## The TALLOW's gate stone, out of the derelict (make_tallow_stone).
var tallow := false
## Which chunk of the Veld Gate this is (GateChunks id), or -1 for any other block.
var chunk := -1
## A container out of a derelict's hold (make_crate): its size, long side along x; zero for
## any other block.
var crate_size := Vector2.ZERO
## The CALLOW's seed drawer (make_seeds). Saved (`scrap_seeds`).
var seeds := false
## How many hard knocks the seed drawer has taken on the nose (knocked). Saved (`scrap_bumps`).
var bumps := 0
var _knocked_at := -INF
## Which part of the MALLOW's observation deck this is (GlobeParts id), or "". Saved (`scrap_part`).
var part := ""
## Which of its scrap's shapes it was cut from (ScrapNode.shape_index).
var shape := 0
## The grade of each cut (HarvestTiming.Grade), in order. Empty for a crew ship's block.
var cuts: Array[int] = []
## How long each piece was (px) as it was cut off (ScrapCutFx.lengths), and the grade it was cut
## with: one more than `cuts`, the last cut leaving two. Empty for a block no cut made here.
var logs: Array[float] = []

var _cooled := ScrapArt.COOL_TIME

var _art_root: Node2D
var _crust: Node2D
var _art_flash: Tween

## A block worth `v`, shaped by `shape_index`, not yet in the tree (its body is built on
## entering it).
static func make(v: int, is_trophy: bool, shape_index := 0) -> ScrapBlock:
	var b := ScrapBlock.new()
	b.value = v
	b.trophy = is_trophy
	b.shape = shape_index
	var k := TROPHY_SCALE if is_trophy else 1.0
	var points := PackedVector2Array()
	for p: Vector2 in OUTLINE:
		points.append(p * k)
	b.outline = points
	b.lug_position = LUG * k
	b.lug_facing = Vector2.LEFT
	b.mass = TROPHY_MASS if is_trophy else MASS
	b.label = TROPHY_LABEL if is_trophy else LABEL
	b.art = "scrap"
	b.edge_color = NO_BODY
	return b

## The artifact (BuriedArtifact): a third of a Gate, towed by its back, heavier than plain scrap. Not yet in the tree.
static func make_artifact() -> ScrapBlock:
	var b := make(0, false)
	b.artifact = true
	b.outline = ScrapArt.third_outline()
	b.lug_position = ScrapArt.third_back()
	b.grip_length = ScrapArt.third_hollow().x
	b.edge_color = ScrapArt.STONE_SEAM
	b.mass = TROPHY_MASS
	b.label = ARTIFACT_LABEL
	b.art = "artifact"
	return b

## The TALLOW's gate stone, out in the world: chunk STONE_1 of the Veld Gate with a Lug on
## each face, held by the one on side `lug_side` (LUG_SIDES). Not yet in the tree.
static func make_tallow_stone(lug_side := 0) -> ScrapBlock:
	var b := make_chunk(GateChunks.STONE_1)
	b.tallow = true
	b.mass = TALLOW_MASS
	b.label = TALLOW_LABEL
	b.lug_position = b.lug_at(0)
	b.lug_facing = LUG_SIDES[0]
	b.take_lug(lug_side)
	return b

## HoldCrate.MOVABLE_TINT and CAN_MASS, copied: a block never names the hold's containers.
const CRATE_TINT := Color(0.624, 0.518, 0.137)
const CAN_MASS := 2.2
const CRATE_LABEL := "CRATE"
const CAN_LABEL := "CAN"

## A crate (or a can, `big`) of `size` out of a derelict's hold, worth `v` as junk, held by
## the Lug on side `lug_side` (LUG_SIDES). Not yet in the tree.
static func make_crate(size: Vector2, big: bool, v: int, lug_side := 0) -> ScrapBlock:
	var b := make(v, false)
	b.junk = true
	b.crate_size = size
	b.outline = _box_outline(size)
	b.mass = CAN_MASS if big else MASS
	b.label = CAN_LABEL if big else CRATE_LABEL
	b.art = ""
	b.lug_position = b.lug_at(0)
	b.lug_facing = LUG_SIDES[0]
	b.take_lug(lug_side)
	return b

## The CALLOW's seed drawer, held by the Lug on side `lug_side` (LUG_SIDES). Not yet in the
## tree.
static func make_seeds(lug_side := 0) -> ScrapBlock:
	var b := make(0, false)
	b.seeds = true
	b.outline = _box_outline(SEEDS_SIZE)
	b.mass = SEEDS_MASS
	b.label = SEEDS_LABEL
	b.art = ""
	b.answer_range = SEEDS_ANSWER_RANGE
	b.lug_position = b.lug_at(0)
	b.lug_facing = LUG_SIDES[0]
	b.take_lug(lug_side)
	return b

## Part `id` of the MALLOW's observation deck (GlobeParts), adrift. Not yet in the tree.
static func make_part(id: String) -> ScrapBlock:
	var b := make(0, false)
	b.part = id
	b.outline = GlobeParts.outline(id)
	b.lug_position = GlobeParts.lug(id)
	b.lug_facing = Vector2.LEFT
	b.mass = GlobeParts.MASSES[id]
	b.label = GlobeParts.LABELS[id]
	b.art = ""
	b.answer_range = PART_ANSWER_RANGE
	return b

static func _box_outline(size: Vector2) -> PackedVector2Array:
	var h := size * 0.5
	return PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])

## A container out of a derelict's hold (make_crate).
func is_crate() -> bool:
	return crate_size != Vector2.ZERO

## Chunk `id` of the Veld Gate's ring (GateChunks), out in the world: its outer face back,
## where its one Lug is, so the ship pushes it into the ring inner face first. Not yet in the
## tree.
static func make_chunk(id: int) -> ScrapBlock:
	var b := make(0, false)
	b.artifact = true
	b.chunk = id
	b.outline = GateChunks.outline(id)
	b.lug_position = Vector2(Freight.bounds(b.outline).position.x, 0.0)
	b.lug_facing = Vector2.LEFT
	b.edge_color = ScrapArt.STONE_SEAM
	b.mass = CHUNK_MASS
	b.label = CHUNK_LABEL
	b.art = ""
	return b

## A chunk of the Veld Gate (make_chunk).
func is_chunk() -> bool:
	return chunk >= 0

## A part of the MALLOW's observation deck (make_part).
func is_part() -> bool:
	return part != ""

## A story piece as well: an artifact, the TALLOW's stone, a Gate chunk, the seed drawer or a
## part of the MALLOW's deck.
func is_essential() -> bool:
	return super() or artifact or tallow or is_chunk() or seeds or is_part()

func _ready() -> void:
	super._ready()
	if tallow:
		add_to_group(TALLOW_GROUP)
	elif is_chunk():
		label = CHUNK_LABEL

## Spawn a block worth `v` into `world` at `pos`, turned to `rot`, moving at `velocity`.
static func spawn_block(world: Node, v: int, is_trophy: bool, shape_index: int, pos: Vector2,
		rot := 0.0, velocity := Vector2.ZERO, cut_grades: Array[int] = []) -> ScrapBlock:
	var b := make(v, is_trophy, shape_index)
	b.cuts = cut_grades.duplicate()
	world.add_child(b)
	b.global_position = pos
	b.global_rotation = rot
	b.linear_velocity = velocity
	return b

## A saved block's row, back as a blank block (Freight.from_row fills in the rest).
static func blank_from_row(row: Dictionary) -> ScrapBlock:
	var id := int(row.get("scrap_chunk", -1))
	if bool(row.get("scrap_tallow", false)):
		return make_tallow_stone(int(row.get("scrap_lug", 0)))
	if GateChunks.exists(id):
		return make_chunk(id)
	if bool(row.get("scrap_seeds", false)):
		var drawer := make_seeds(int(row.get("scrap_lug", 0)))
		drawer.bumps = maxi(int(row.get("scrap_bumps", 0)), 0)
		return drawer
	if GlobeParts.exists(str(row.get("scrap_part", ""))):
		return make_part(str(row["scrap_part"]))
	if bool(row.get("scrap_artifact", false)):
		return make_artifact()
	if row.has("scrap_crate_w"):
		var size := Vector2(float(row["scrap_crate_w"]), float(row.get("scrap_crate_h", 0.0)))
		return make_crate(size, str(row.get("label", "")) == CAN_LABEL, int(row.get("scrap_value", 0)),
			int(row.get("scrap_lug", 0)))
	var b := make(int(row.get("scrap_value", 0)), bool(row.get("scrap_trophy", false)),
		int(row.get("scrap_shape", 0)))
	b.junk = bool(row.get("scrap_junk", false))
	b.old_plating = bool(row.get("scrap_plating", false))
	b.take_lug(int(row.get("scrap_lug", 0)))
	for grade in row.get("scrap_cuts", []):
		b.cuts.append(int(grade))
	for length in row.get("scrap_logs", []):
		b.logs.append(float(length))
	return b

## The seed drawer rattles: one more bump, the sound of it, and a puff of specks. Only the first
## of a run of knocks counts (KNOCK_GAP).
func knocked(velocity: Vector2) -> void:
	if not seeds:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var fresh := now - _knocked_at >= KNOCK_GAP
	_knocked_at = now
	if not fresh:
		return
	bumps += 1
	Sfx.play(&"seed_rattle")
	var ship := get_parent()
	if is_inside_tree() and ship.get_parent():
		SeedSpecks.puff(ship.get_parent(), global_transform, SEEDS_SIZE, velocity)

## Whether this is too big for the cargo bay's beam: work for the arm.
func is_big() -> bool:
	var size := Freight.bounds(outline).size
	return maxf(size.x, size.y) >= BIG_LENGTH

func _art_scale() -> float:
	return TROPHY_SCALE if trophy else 1.0

## How many pieces it is made of: one more than the cuts that fell it.
func _log_count() -> int:
	return logs.size() if not logs.is_empty() else (TROPHY_CUTS if trophy else CUTS) + 1

## A block of logs, not an artifact, a chunk, a crate, the seed drawer or a part.
func _is_logs() -> bool:
	return not (artifact or is_chunk() or is_crate() or seeds or is_part())

## A chunk of the Veld Gate (the TALLOW's stone too) is the ring's own rock out here.
func body_tint() -> Color:
	if is_crate():
		return CRATE_TINT
	if seeds:
		return SEEDS_STEEL
	if _is_logs() or is_part():
		return NO_BODY  # the logs, or the part's own art, are all there is to see
	return ScrapArt.CHUNK_STONE if is_chunk() else super.body_tint()

func _details() -> Array[Node2D]:
	var out: Array[Node2D] = []
	if is_chunk():
		var carving := Node2D.new()
		carving.name = "Carving"
		var id := chunk
		carving.draw.connect(func() -> void: ScrapArt.draw_gate_chunk(carving, id))
		out.append(carving)
		if tallow:
			out.append_array(_brackets(2.0, Colors.HULL_MID))
		return out
	if seeds:
		var cells := Node2D.new()
		cells.name = "Cells"
		cells.draw.connect(func() -> void: ScrapArt.draw_seed_drawer(cells, SEEDS_SIZE))
		out.append(cells)
		out.append_array(_brackets(2.0, Colors.HULL_MID))
		return out
	if is_part():
		_art_root = Node2D.new()
		_art_root.name = "Part"
		_art_root.rotation = GlobeParts.turn(part)
		_art_root.position = GlobeParts.middle(part)
		_art_root.draw.connect(func() -> void: GlobeParts.draw(_art_root, part, true))
		out.append(_art_root)
		return out
	if is_crate():
		var ribs := Node2D.new()
		ribs.name = "Ribs"
		var size := crate_size
		ribs.draw.connect(func() -> void: ScrapArt.draw_can(ribs, size, 4 if size.x > size.y * 1.5 else 2, false))
		out.append(ribs)
		out.append_array(_brackets(2.0, Colors.HULL_MID))
		return out
	if artifact:
		_art_root = ScrapArt.third()
		out.append(_art_root)
		if not handled:
			_crust = ScrapArt.crust()
			out.append(_crust)
		return out
	_art_root = Node2D.new()
	_art_root.name = "Logs"
	_art_root.draw.connect(func() -> void:
		ScrapArt.draw_logs(_art_root, ScrapArt.log_parts(_log_count(), logs, cuts, _art_scale()), 2, _art_scale(), _cooled))
	out.append(_art_root)
	return out

## The bracket on every side's Lug, under the one it is held by. (A block of logs shows only
## the one: four would box its cut ends in.)
func _brackets(width: float, color: Color) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for i in LUG_SIDES.size():
		var bracket := Line2D.new()
		bracket.points = _bracket(i)
		bracket.width = width
		bracket.default_color = color
		out.append(bracket)
	return out

## Scrap and the TALLOW's can wear a bracket; the buried artifact the plain flange.
func _lug_shape() -> PackedVector2Array:
	return super._lug_shape() if _one_lug() else _bracket(maxi(LUG_SIDES.find(lug_facing), 0))

## The buried artifact, a chunk and a part have only their own Lug; the TALLOW's stone has four, as
## it had aboard.
func _one_lug() -> bool:
	return (artifact and not tallow) or is_part()

## Where the Lug on side `i` (LUG_SIDES) sits.
func lug_at(i: int) -> Vector2:
	if tallow:
		return GateChunks.face_point(chunk, LUG_SIDES[i])
	if is_crate():
		return LUG_SIDES[i] * crate_size * 0.5
	if seeds:
		return LUG_SIDES[i] * SEEDS_SIZE * 0.5
	if i == 0:
		return LUG * _art_scale()
	var box := Freight.bounds(outline)
	var side := LUG_SIDES[i]
	if side.x > 0.0:
		return Vector2(box.end.x, 0.0)
	return Vector2(0.0, box.end.y if side.y > 0.0 else box.position.y)

func _bracket(i: int) -> PackedVector2Array:
	var k := _art_scale()
	var side := LUG_SIDES[i]
	var at := lug_at(i)
	var across := side.orthogonal() * 8.0 * k
	var back := -side * 4.0 * k
	return PackedVector2Array([at + across + back, at + across, at - across, at - across + back])

## The Lug on side `i` is the one a ship takes hold of. The artifact has only its own.
func take_lug(i: int) -> void:
	if _one_lug() or i < 0 or i >= LUG_SIDES.size() or lug_facing == LUG_SIDES[i]:
		return
	lug_position = lug_at(i)
	lug_facing = LUG_SIDES[i]
	_redraw_lug()

## A plain block stacks (Ship.stack): not an artifact, not the seed drawer, not too big for the
## beam, not stuck in the ground.
func stacks() -> bool:
	return not artifact and not seeds and not is_chunk() and not is_big() and not is_buried()

## The Lug opposite the one it is held by.
func front_lug() -> Vector2:
	if _one_lug():
		return lug_position
	return lug_at(posmod(maxi(LUG_SIDES.find(lug_facing), 0) + 2, LUG_SIDES.size()))

## Any of its four sides will do: the Lug nearest `nose`. The seed drawer still in its pod has
## only the one sticking out of it.
func offer_lug(nose: Vector2) -> void:
	if _one_lug() or (seeds and lodged):
		return
	var best := 0
	for i in LUG_SIDES.size():
		if to_global(lug_at(i)).distance_squared_to(nose) < to_global(lug_at(best)).distance_squared_to(nose):
			best = i
	take_lug(best)

## Built out of the pieces `fx` cut (ScrapCutFx): they fly in and stack up where the block lies,
## and it shows itself once they are strapped. It is solid, and can be taken in tow, all along.
func build_from(fx: ScrapCutFx) -> void:
	logs = fx.lengths.duplicate()
	_visual.visible = false
	fx.built.connect(func() -> void:
		_visual.visible = true
		glow_fresh())
	fx.build_into(self, _art_scale())

## Just felled: the cut ends glow and cool.
func glow_fresh() -> void:
	if _art_root == null or not _is_logs():
		return
	var cool := func(t: float) -> void:
		_cooled = t
		_art_root.queue_redraw()
	_art_root.create_tween().tween_method(cool, 0.0, ScrapArt.COOL_TIME, ScrapArt.COOL_TIME)

## The art lights with the body, and the artifact's crust breaks off.
func flash_clamped() -> void:
	super.flash_clamped()
	if _art_root:
		if _art_flash:
			_art_flash.kill()
		_art_root.modulate = Color(1.5, 1.4, 1.1)
		_art_flash = _visual.create_tween()
		_art_flash.tween_property(_art_root, "modulate", Color.WHITE, CLAMP_FLASH_TIME)
	if _crust:
		ScrapArt.shed(_crust)
		_crust = null

## Where a clamped block is headed: SRV-7's scrap intake (ScrapIntake), by group so this
## class never names it (the intake names this one). A chunk of the Veld Gate heads for its
## own hole (GateHole), the same way. All but the TALLOW's stone: nothing says where that one
## goes until Bex has (REFUSED_KEY), so till then it heads home like any find.
func destination() -> TrackingTarget:
	if is_chunk():
		var told := chunk != GateChunks.STONE_1 or RobotRadio.has_seen(REFUSED_KEY)
		var hole := _own_hole() if told else null
		return hole.call("tracking_target") if hole else super.destination()
	var intake := get_tree().get_first_node_in_group("scrap_intakes") if is_inside_tree() else null
	if intake:
		return intake.call("tracking_target", self)
	return super.destination()

## This chunk's hole in the Veld Gate (GateHole, by group), or null.
func _own_hole() -> Node:
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group(&"gate_holes"):
		if int(node.get("chunk_id")) == chunk:
			return node
	return null

func to_row() -> Dictionary:
	var row := super.to_row()
	row["scrap_chunk"] = chunk
	row["scrap_value"] = value
	row["scrap_trophy"] = trophy
	if is_part():
		row["scrap_part"] = part
	if artifact:
		row["scrap_artifact"] = true
	if tallow:
		row["scrap_tallow"] = true
	row["scrap_shape"] = shape
	row["scrap_junk"] = junk
	row["scrap_lug"] = LUG_SIDES.find(lug_facing)
	row["scrap_cuts"] = cuts.duplicate()
	row["scrap_logs"] = logs.duplicate()
	if is_crate():
		row["scrap_crate_w"] = crate_size.x
		row["scrap_crate_h"] = crate_size.y
	if seeds:
		row["scrap_seeds"] = true
		row["scrap_bumps"] = bumps
	return row
