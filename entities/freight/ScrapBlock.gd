extends Freight
class_name ScrapBlock

## What the timed cuts fell a piece of scrap into: one block of salvage, too big for any
## hold, clamped and towed home like any Freight and let go at SR-7's cargo bay. Its `value`
## (Stores) is what the cuts earned. Each cut still rolls the gems it would once have
## knocked loose (ScrapNode.drops_for_hit) and adds what they are worth (GemData), so the
## economy holds and clean cuts make a richer block. A trophy fells a bigger, heavier one.
##
## Saved like any Freight; its row carries `scrap_value`, `scrap_trophy` and `scrap_shape`
## (Freight.from_row turns such a row back into a block), and `scrap_cuts`.
## Drawn by ScrapArt: the bale shows how clean its cuts were, and they glow while fresh.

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

## Crushed bales, laid along x with a flat end at -x for the Lug (as every Freight is), in
## ScrapArt.Bale order. Which one a block takes follows the scrap's shape.
const OUTLINES := [
	[Vector2(-15, -11), Vector2(-6, -12), Vector2(4, -10.5), Vector2(15, -12), Vector2(17, -5),
		Vector2(16, 3), Vector2(17, 11), Vector2(6, 12), Vector2(-4, 10.5), Vector2(-15, 11)],
	[Vector2(-15, -12), Vector2(16, -12), Vector2(17, 0), Vector2(16, 12), Vector2(-15, 12)],
	[Vector2(-15, -11), Vector2(-11, -13), Vector2(-8, -9.5), Vector2(-4, -13), Vector2(2, -13),
		Vector2(6, -9.5), Vector2(10, -13), Vector2(16, -11), Vector2(18, -3), Vector2(16, 2),
		Vector2(18, 9), Vector2(11, 13), Vector2(6, 9.5), Vector2(2, 13), Vector2(-4, 13),
		Vector2(-8, 9.5), Vector2(-12, 13), Vector2(-15, 10)],
]
const LUG := Vector2(-16, 0)
## A load at least this long (px) is big: SR-7's arm takes it, not the beam (ScrapIntake).
const BIG_LENGTH := 80.0
const ARTIFACT_LABEL := "ARTIFACT"
const ARTIFACT_VALUE := 40
## Stores this block is worth, delivered.
var value := 0
var trophy := false
## The prologue's buried artifact (BuriedArtifact).
var artifact := false
## Index into OUTLINES.
var shape := 0
## The grade of each cut (HarvestTiming.Grade), in order. Empty for a crew ship's block.
var cuts: Array[int] = []

var _art_root: Node2D
var _crust: Node2D
var _art_flash: Tween

## A block worth `v`, shaped by `shape_index`, not yet in the tree (its body is built on
## entering it).
static func make(v: int, is_trophy: bool, shape_index := 0) -> ScrapBlock:
	var b := ScrapBlock.new()
	b.value = v
	b.trophy = is_trophy
	b.shape = posmod(shape_index, OUTLINES.size())
	var k := TROPHY_SCALE if is_trophy else 1.0
	var points := PackedVector2Array()
	for p: Vector2 in OUTLINES[b.shape]:
		points.append(p * k)
	b.outline = points
	b.lug_position = LUG * k
	b.lug_facing = Vector2.LEFT
	b.mass = TROPHY_MASS if is_trophy else MASS
	b.label = TROPHY_LABEL if is_trophy else LABEL
	b.art = "scrap"
	return b

## The artifact (BuriedArtifact): a third of a Gate, towed by its back, heavier than plain scrap. Not yet in the tree.
static func make_artifact() -> ScrapBlock:
	var b := make(ARTIFACT_VALUE, false)
	b.artifact = true
	b.outline = ScrapArt.third_outline()
	b.lug_position = ScrapArt.third_back()
	b.grip_length = ScrapArt.third_hollow().x
	b.edge_color = ScrapArt.STONE_SEAM
	b.mass = TROPHY_MASS
	b.label = ARTIFACT_LABEL
	b.art = "artifact"
	return b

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
	if bool(row.get("scrap_artifact", false)):
		return make_artifact()
	var b := make(int(row.get("scrap_value", 0)), bool(row.get("scrap_trophy", false)),
		int(row.get("scrap_shape", 0)))
	for grade in row.get("scrap_cuts", []):
		b.cuts.append(int(grade))
	return b

## Whether this is too big for the cargo bay's beam: work for the arm.
func is_big() -> bool:
	var size := Freight.bounds(outline).size
	return maxf(size.x, size.y) >= BIG_LENGTH

func _art_scale() -> float:
	return TROPHY_SCALE if trophy else 1.0

## How many cuts fell scrap like this.
func _cut_count() -> int:
	return TROPHY_CUTS if trophy else CUTS

func _details() -> Array[Node2D]:
	var out: Array[Node2D] = []
	if artifact:
		_art_root = ScrapArt.third()
		out.append(_art_root)
		if not handled:
			_crust = ScrapArt.crust()
			out.append(_crust)
		return out
	_art_root = ScrapArt.bale(shape, _art_scale(), cuts, _cut_count())
	out.append(_art_root)
	return out

## Scrap wears a bracket; the artifact the plain flange.
func _lug_shape() -> PackedVector2Array:
	if artifact:
		return super._lug_shape()
	var k := _art_scale()
	var x := lug_position.x
	return PackedVector2Array([Vector2(x + 4 * k, -8 * k), Vector2(x, -8 * k), Vector2(x, 8 * k), Vector2(x + 4 * k, 8 * k)])

## Just felled: the cut faces glow and cool.
func glow_fresh() -> void:
	if _art_root == null or artifact:
		return
	var hot := ScrapArt.hot_edges(shape, _art_scale(), _cut_count())
	_art_root.add_sibling(hot)
	var tween := hot.create_tween()
	tween.tween_property(hot, "modulate:a", 0.0, ScrapArt.COOL_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(hot.queue_free)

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

## Where a clamped block is headed: SR-7's scrap intake (ScrapIntake), by group so this
## class never names it (the intake names this one).
func destination() -> TrackingTarget:
	var intake := get_tree().get_first_node_in_group("scrap_intakes") if is_inside_tree() else null
	if intake:
		return intake.call("tracking_target", self)
	return super.destination()

func to_row() -> Dictionary:
	var row := super.to_row()
	row["scrap_value"] = value
	row["scrap_trophy"] = trophy
	if artifact:
		row["scrap_artifact"] = true
	row["scrap_shape"] = shape
	row["scrap_cuts"] = cuts.duplicate()
	return row
