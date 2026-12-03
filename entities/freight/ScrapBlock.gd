extends Freight
class_name ScrapBlock

## What the timed cuts fell a piece of scrap into: one block of salvage, too big for any
## hold, clamped and towed home like any Freight and let go at SR-7's cargo bay. Its `value`
## (Stores) is what the cuts earned. Each cut still rolls the gems it would once have
## knocked loose (ScrapNode.drops_for_hit) and adds what they are worth (GemData), so the
## economy holds and clean cuts make a richer block. A trophy fells a bigger, heavier one.
##
## Saved like any Freight; its row carries `scrap_value`, `scrap_trophy` and `scrap_shape`
## (Freight.from_row turns such a row back into a block).

const LABEL := "SCRAP BLOCK"
const TROPHY_LABEL := "TROPHY BLOCK"
## A third of the ship (3.0) at most for plain scrap: it tows easily. A trophy drags more.
const MASS := 1.0
const TROPHY_MASS := 1.6
## How much bigger a trophy's block is, every way.
const TROPHY_SCALE := 1.4

## Broken-edged chunks, like the scrap they come from, laid along x with a flat end at -x
## for the Lug (as every Freight is). Which one a block takes follows the scrap's shape.
const OUTLINES := [
	[Vector2(-16, -8), Vector2(-5, -12), Vector2(9, -10), Vector2(17, -3),
		Vector2(14, 8), Vector2(3, 12), Vector2(-9, 11), Vector2(-16, 8)],
	[Vector2(-16, -9), Vector2(-2, -11), Vector2(12, -12), Vector2(18, 0),
		Vector2(11, 10), Vector2(-4, 12), Vector2(-16, 9)],
	[Vector2(-16, -7), Vector2(-8, -12), Vector2(6, -13), Vector2(15, -7),
		Vector2(18, 4), Vector2(8, 12), Vector2(-8, 10), Vector2(-16, 7)],
]
const LUG := Vector2(-16, 0)
## A load at least this long (px) is big: SR-7's arm takes it, not the beam (ScrapIntake).
const BIG_LENGTH := 80.0
const ARTIFACT_LABEL := "ARTIFACT"
const ARTIFACT_VALUE := 40
const ARTIFACT_OUTLINE := [Vector2(-48, -7), Vector2(-20, -10), Vector2(18, -16), Vector2(40, -11),
	Vector2(50, 0), Vector2(40, 11), Vector2(18, 16), Vector2(-20, 10), Vector2(-48, 7)]

## Stores this block is worth, delivered.
var value := 0
var trophy := false
## The prologue's buried artifact (BuriedArtifact).
var artifact := false
## Index into OUTLINES.
var shape := 0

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

## The artifact (BuriedArtifact): long, and heavier than plain scrap. Not yet in the tree.
static func make_artifact() -> ScrapBlock:
	var b := make(ARTIFACT_VALUE, false)
	b.artifact = true
	b.outline = PackedVector2Array(ARTIFACT_OUTLINE)
	b.lug_position = Vector2(-48, 0)
	b.mass = TROPHY_MASS
	b.label = ARTIFACT_LABEL
	b.art = "artifact"
	return b

## Spawn a block worth `v` into `world` at `pos`, turned to `rot`, moving at `velocity`.
static func spawn_block(world: Node, v: int, is_trophy: bool, shape_index: int, pos: Vector2,
		rot := 0.0, velocity := Vector2.ZERO) -> ScrapBlock:
	var b := make(v, is_trophy, shape_index)
	world.add_child(b)
	b.global_position = pos
	b.global_rotation = rot
	b.linear_velocity = velocity
	return b

## A saved block's row, back as a blank block (Freight.from_row fills in the rest).
static func blank_from_row(row: Dictionary) -> ScrapBlock:
	if bool(row.get("scrap_artifact", false)):
		return make_artifact()
	return make(int(row.get("scrap_value", 0)), bool(row.get("scrap_trophy", false)),
		int(row.get("scrap_shape", 0)))

## Whether this is too big for the cargo bay's beam: work for the arm.
func is_big() -> bool:
	return Freight.bounds(outline).size.x >= BIG_LENGTH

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
	return row
