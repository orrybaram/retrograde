extends RigidBody2D
class_name GateRock

## The boulder out past the Veld Gate that stone 2 (GateChunks.STONE_2) is buried in. The
## chunk cracked off the ring long ago and flew straight out from its hole into this rock, so
## the rock lies DISTANCE px out along that hole's own radial (Gate frame), well past the
## screen's edge: a Sweep near the Gate gets the chunk's faint answer (ANSWER_RANGE) and the
## pilot goes looking. Rook's buried artifact (BuriedArtifact) is the pattern: the chunk sits in
## the rock's ground with only its outer face and Lug out (EXPOSED), and holds harder than the
## Aux can pull (THRESHOLD), so only the Burn tears it free (Freight.pull). Freight's ground
## pull asks its host for `ground_radius`, so the rock holds it the way a planet's ground does.
##
## A child of the Gate, frozen, so it rides the Gate's orbit and nothing shoves it. The chunk
## is put back in it on every new game and load while it is still buried (Gate.ensure_stone_2).
##
## Junk plating drifts round it in a loose halo (ensure_plating), put out once a save, lodged
## to the rock so it rides along: worth a debris block each, and in the way. The magnet and
## the stack take it like any junk; nothing needs it cleared.
##
## Drawn in code: a lumpy round boulder, its shape fixed by SHAPE_SEED on its own RNG (a visual
## roll never touches RNG.rng).
##
## Names no Gate: the Gate names this class.

## How far out from the Gate's centre it lies (px), along stone 2's hole.
const DISTANCE := 2500.0
## Its rough radius (px); the lumps go RADIUS * (1 +- LUMP).
const RADIUS := 175.0
const LUMP := 0.09
const SIDES := 28
const SHAPE_SEED := 4207
## See Freight.pull_threshold: over 1 is past the Aux, and the Burn pulls about 2.7.
const THRESHOLD := 1.6
const PULL_TIME := 1.6
## How far off (px) a Sweep still gets an answer from the buried chunk (Freight.answer_range).
const ANSWER_RANGE := 700.0
## How much of the chunk sticks out of the rock (px, out from its ground): its outer face and
## Lug clear, the rest sunk.
const EXPOSED := 30.0
## Which way round the rock the chunk is sunk, in the rock's frame: back toward the Gate, a
## little off, so a pilot coming from the Gate sees it.
const SUNK_TURN := deg_to_rad(28.0)

## The plating: how many, and how far out from the rock's middle (px) they drift.
const PLATING := 8
const PLATING_FROM := RADIUS + 90.0
const PLATING_TO := RADIUS + 380.0
## Its layout and worth are fixed (the same halo in every save), off their own RNG.
const PLATING_SEED := 943
## How fast a piece turns where it hangs (rad/s), at most.
const PLATING_SPIN := 0.06

## Its outline, rock frame.
var outline := PackedVector2Array()
var _craters: Array = []  # [centre, radius]


func _init() -> void:
	gravity_scale = 0.0
	mass = 1000000.0
	freeze = true
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	z_index = 1
	_shape()


func _ready() -> void:
	add_to_group("gate_rocks")
	var shape := CollisionPolygon2D.new()
	shape.polygon = outline
	add_child(shape)


## Where the rock sits in the Gate's frame: DISTANCE out along stone 2's hole.
static func home() -> Vector2:
	return Vector2.from_angle(GateChunks.mid(GateChunks.STONE_2)) * DISTANCE


## The ground's radius, for Freight's ground pull (Freight.ground_point): the rock's middle
## radius, so a piece sunk to it is in rock all round.
func ground_radius() -> float:
	return RADIUS


## Which way out of the rock (rock frame) the chunk is sunk: back toward the Gate's centre
## (the rock's own position is in the Gate's frame), turned SUNK_TURN.
func sunk_direction() -> Vector2:
	return (-position).normalized().rotated(SUNK_TURN)


## Bury `piece` in the rock (a still-buried one is re-sunk where it was): only its outer face
## and Lug out, held past the Aux, answering a Sweep from ANSWER_RANGE.
func bury(piece: Freight) -> void:
	if piece == null:
		return
	var dir := sunk_direction()
	var half := Freight.bounds(piece.outline).size.x * 0.5
	if not piece.is_buried() or not piece.lodged:
		piece.lodge_in(self, dir * (RADIUS + EXPOSED - half))
	else:
		piece.lodge_in(self, piece.lodged_offset)
	piece.global_position = piece.lodged_spot()
	piece.global_rotation = global_rotation + piece.lodged_offset.angle() + PI
	piece.pull_time = PULL_TIME
	piece.answer_range = ANSWER_RANGE
	piece.bury_in(self, THRESHOLD)


## Put the plating out round the rock once a save (Progress.ROCK_PLATING), into `world`; on a
## load, plating still lodged is lodged to the rock again where it was. Taken away, it stays
## wherever it was let go of.
func ensure_plating(progress: Progress, world: Node) -> void:
	if progress == null:
		return
	if progress.flag(Progress.ROCK_PLATING):
		var rng := RandomNumberGenerator.new()
		rng.seed = PLATING_SEED
		for i in PLATING:
			var block := ScrapBlock.make(_junk_value(rng), false,
				rng.randi_range(0, ScrapBlock.OUTLINES.size() - 1))
			block.junk = true
			block.plating = true
			var at := Vector2.from_angle(TAU * (i + rng.randf_range(0.1, 0.9)) / PLATING) \
				* rng.randf_range(PLATING_FROM, PLATING_TO)
			world.add_child(block)
			block.lodge_in(self, at)
			block.global_position = block.lodged_spot()
			block.global_rotation = rng.randf() * TAU
			block.lodged_spin = plating_spin(at)
		return
	for node in get_tree().get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.plating and block.lodged and not block.is_queued_for_deletion():
			block.lodge_in(self, block.lodged_offset)
			block.lodged_spin = plating_spin(block.lodged_offset)


## How fast plating lodged at `at` (rock frame) turns where it hangs: from where it is, so a
## load turns it the same way again.
static func plating_spin(at: Vector2) -> float:
	return PLATING_SPIN * sin(at.angle() * 3.0)


## What a block of junk plating is worth: a debris block cut GOOD all the way
## (InteriorHost.roll_crate_value's sum, off `rng`).
static func _junk_value(rng: RandomNumberGenerator) -> int:
	var v := 0
	for cut in ScrapBlock.CUTS:
		v += GemData.ids_value(GemData.junk_drops(HarvestTiming.Grade.GOOD, cut == ScrapBlock.CUTS - 1, rng))
	return v


func _shape() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SHAPE_SEED
	outline.clear()
	for i in SIDES:
		var a := TAU * i / SIDES
		outline.append(Vector2.from_angle(a) * RADIUS * (1.0 + rng.randf_range(-LUMP, LUMP)))
	_craters.clear()
	for i in 9:
		var at := Vector2.from_angle(rng.randf() * TAU) * RADIUS * sqrt(rng.randf()) * 0.72
		_craters.append([at, rng.randf_range(7.0, 20.0)])


func _draw() -> void:
	draw_colored_polygon(outline, Colors.HULL_DARK)
	# Lit from one side: a paler rim on the upper left, the far side in shadow
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var lit := (a + b).normalized().dot(Vector2(-0.7, -0.7)) > 0.2
		draw_line(a, b, Colors.HULL_LIGHT if lit else Colors.HULL_MID, 4.0)
	for c in _craters:
		draw_circle(c[0], c[1], Colors.HULL_MID)
		draw_arc(c[0], c[1], PI * 0.75, PI * 1.75, 10, Colors.SPACE, 2.0)
