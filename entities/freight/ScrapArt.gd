extends RefCounted
class_name ScrapArt

## How a ScrapBlock is drawn over its body: scrap as the pieces it was cut into, stacked
## and strapped like split logs, the artifact as a third of a Gate's ring under a crust of Rook's rock. Everything
## here is Node2Ds in the block's own space, Lug at -x.

const BRIGHT := Color(0.859, 0.820, 0.729)
const SHADE := Color(0.710, 0.671, 0.588)
const DEEP := Color(0.510, 0.475, 0.373)
const STONE_SEAM := Color(0.106, 0.098, 0.082)
const CRUST := [Color(0.353, 0.325, 0.290), Color(0.290, 0.267, 0.235), Color(0.416, 0.384, 0.337)]

## How long a fresh cut glows, cooling (s).
const COOL_TIME := 3.0

## The Gates' old ring (radius 100, 42 thick, 52 deg mouth, from before #369 made every Gate
## bigger) - copied, so a block never names a structure, and deliberately left at the old
## size: this is the buried artifact's own shape now, not a mirror of Gate. Drawn at two
## thirds of its size.
const GATE_SCALE := 0.67
const RING := 100.0
const RING_WIDTH := 42.0
const MOUTH := deg_to_rad(52.0)
const RING_SPAN := TAU - MOUTH
const BLOCK_GAP := deg_to_rad(3.4)
const THIRD := RING_SPAN / 3.0
## Where the ring's centre is from the piece's own, before scaling.
const RING_CENTRE := Vector2(85.0, 0.0)
## The whole blocks on the third, then the half one it snapped at, each as a share of it.
const THIRD_BLOCKS := [0.0, 0.4, 0.8, 1.0]


# --- Scrap -------------------------------------------------------------------

## A block's logs lie along x, their cut ends flush at +x, stacked down y in a box LOG_STACK
## high. They run from LOG_MIN to LOG_MAX long.
const LOG_STACK := 24.0
const LOG_END := 16.0
const LOG_MIN := 29.0
const LOG_MAX := 32.0
## How much longer than the piece it was a log is drawn: scrap's pieces are short.
const LOG_STRETCH := 1.7
## How far each log's end sits off flush, in turn.
const LOG_STAGGER := [0.0, 1.3, -0.6, 0.8, -1.0, 0.4]
## Where the two straps go round.
const STRAPS := [-5.0, 8.0]
## Where a PERFECT log's gold shows along it, in turn (between the straps and clear of their
## buckles), so the gold of logs stacked on each other doesn't run together into one smear.
const FLECK_AT := [1.5, -0.3, 3.3]
## The gold's half-height at most, and how much of the log's face it leaves showing above and below.
const FLECK_RADIUS := 2.0
const FLECK_MARGIN := 0.35

## Log `i` of `count`, cut `length` px long at `grade` (HarvestTiming.Grade), `scale` times plain
## size: {at: its middle, polys: [[points, color], ...], hot: its cut end as two points (empty
## off a late cut), fleck: where a PERFECT one's gold shows, or null, fleck_radius: how big}.
## The more logs, the thinner each: the gold and a late cut's crumbs keep inside their own.
static func log_part(i: int, count: int, length: float, grade: int, scale := 1.0) -> Dictionary:
	var h := LOG_STACK / count
	var y := -LOG_STACK * 0.5 + h * (i + 0.5)
	var g := h * 0.5 - 0.65
	var right: float = LOG_END + LOG_STAGGER[i % LOG_STAGGER.size()]
	var left := right - clampf(length * LOG_STRETCH, LOG_MIN, LOG_MAX)
	# The torn end, leaning each way in turn
	var lean := 1.6 if i % 2 else -1.6
	var late := grade == HarvestTiming.Grade.LATE or grade == HarvestTiming.Grade.OVERLOAD
	var perfect := grade == HarvestTiming.Grade.PERFECT
	var polys := []
	if late:
		# Crumbs, with gaps between
		var step := (right - left) / 3.0
		for k in 3:
			var from := left + step * k + 0.9
			var to := left + step * (k + 1) - 0.9
			var drop := (k - 1) * minf(0.7, g * 0.3)
			polys.append([[Vector2(from + 0.9, y - g + drop), Vector2(to + 0.9, y - g + drop),
				Vector2(to - 0.9, y + g + drop), Vector2(from - 0.9, y + g + drop)], DEEP])
	else:
		var face := Colors.CREAM if perfect else (Colors.CREAM_SOFT if i % 2 else BRIGHT)
		polys.append([[Vector2(left + 1.0 + lean, y - g), Vector2(right, y - g), Vector2(right, y + g),
			Vector2(left + 1.0 - lean, y + g)], face])
		polys.append([[Vector2(left + 2.6, y + g - 1.4), Vector2(right, y + g - 1.4), Vector2(right, y + g),
			Vector2(left + 2.6, y + g)], Colors.CREAM_SOFT if perfect else Colors.HULL_LIGHT])
		polys.append([[Vector2(right - 2.6, y - g), Vector2(right, y - g), Vector2(right, y + g),
			Vector2(right - 2.6, y + g)], DEEP])
	for p: Array in polys:
		p[0] = Transform2D.IDENTITY.scaled(Vector2.ONE * scale) * PackedVector2Array(p[0])
	return {
		at = Vector2((left + right) * 0.5, y) * scale, polys = polys,
		hot = [] if late else [Vector2(right - 0.8, y - g) * scale, Vector2(right - 0.8, y + g) * scale],
		fleck = Vector2(FLECK_AT[i % FLECK_AT.size()], y) * scale if perfect else null,
		fleck_radius = minf(FLECK_RADIUS, g - FLECK_MARGIN) * scale,
	}

## Every log of a block: `lengths` and `grades` in the order they were cut. Either may be
## short (an older save, a block no cut made): the rest are plain logs of differing lengths.
static func log_parts(count: int, lengths: Array[float], grades: Array[int], scale := 1.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in count:
		var length: float = lengths[i] if i < lengths.size() else 15.0 + (i * 7 + count) % 5
		# One more log than cuts: the last cut's two halves share its grade
		var grade: int = grades[mini(i, grades.size() - 1)] if not grades.is_empty() else HarvestTiming.Grade.GOOD
		out.append(log_part(i, count, length, grade, scale))
	return out

## `logs` (log_part) on `ci`, with the first `straps` of the two straps round them. Their cut
## ends are `cooled` seconds hot (COOL_TIME or more: cold).
static func draw_logs(ci: CanvasItem, logs: Array[Dictionary], straps: int, scale: float, cooled: float) -> void:
	for part in logs:
		for p: Array in part.polys:
			ci.draw_colored_polygon(p[0], p[1])
		if part.fleck != null:
			var at: Vector2 = part.fleck
			var r: float = part.fleck_radius
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), Colors.PRIMARY)
		var glow := clampf(1.0 - cooled / COOL_TIME, 0.0, 1.0)
		if not part.hot.is_empty() and glow > 0.0:
			ci.draw_line(part.hot[0], part.hot[1], Color(Colors.ORANGE.lerp(Colors.YELLOW, glow), minf(glow * 1.4, 1.0)), 2.0 * scale)
	for i in straps:
		var x: float = STRAPS[i]
		ci.draw_rect(Rect2(Vector2(x - 1.4, -13.0) * scale, Vector2(2.8, 26.0) * scale), Colors.HULL_DARK)
		ci.draw_rect(Rect2(Vector2(x - 2.4, -2.4) * scale, Vector2(4.8, 4.8) * scale), Colors.ORANGE)


# --- A hold's containers -----------------------------------------------------

## A hold container's ribs (HoldCrate) on `ci`, for a box `size` px centred on its origin: an
## inset frame, `ribs` panels across its length, and a stone `seam` down its middle. (The
## TALLOW's artifact is a chunk of the Veld Gate: draw_gate_chunk.)
static func draw_can(ci: CanvasItem, size: Vector2, ribs: int, seam: bool) -> void:
	var h := size * 0.5
	var inset := Rect2(-h + Vector2(4, 4), size - Vector2(8, 8))
	ci.draw_rect(inset, Colors.HULL_DARK, false, 1.0)
	for k in range(1, ribs):
		var x := -h.x + size.x * k / ribs
		ci.draw_line(Vector2(x, inset.position.y), Vector2(x, inset.end.y), Colors.HULL_DARK, 1.0)
	if seam:
		ci.draw_line(Vector2(-h.x + 6, 0), Vector2(h.x - 6, 0), STONE_SEAM, 2.0)


# --- The CALLOW's seed drawer ------------------------------------------------

const BRASS := Color(0.690, 0.541, 0.263)
## What shows through each cell's window, two rows of SEED_COLUMNS, top row first.
const SEED_COLUMNS := 6
const SEED_COLORS := [
	Colors.SAGE, Colors.MUSTARD, Colors.ORANGE, Colors.CREAM, Colors.SIGNAL_GREEN, Colors.MUSTARD,
	Colors.CREAM, Colors.SIGNAL_GREEN, Colors.SAGE, Colors.ORANGE, Colors.MUSTARD, Colors.SAGE,
]
## A cell's width, and from one to the next (px).
const SEED_CELL := 6.0
const SEED_PITCH := 7.0

## The seed drawer (ScrapBlock.make_seeds) on `ci`, `size` px centred on its origin: a brass
## label across its -x end, then two rows of sealed cells, the seeds showing in each.
static func draw_seed_drawer(ci: CanvasItem, size: Vector2) -> void:
	var h := size * 0.5
	var plate := Rect2(-h.x + 5.0, -h.y + 4.0, 8.0, size.y - 8.0)
	ci.draw_rect(plate, BRASS)
	for i in 3:
		var x := plate.position.x + 2.0 + i * 2.0
		ci.draw_line(Vector2(x, plate.position.y + 2.0), Vector2(x, plate.end.y - 2.0 - i * 3.0), Colors.SPACE, 1.0)
	var from := plate.end.x + 2.0
	ci.draw_rect(Rect2(from, -h.y + 3.0, SEED_COLUMNS * SEED_PITCH + 1.0, size.y - 6.0), Colors.SPACE)
	for i in SEED_COLORS.size():
		var cell := Rect2(from + 1.0 + (i % SEED_COLUMNS) * SEED_PITCH, -h.y + 4.0 + (i / SEED_COLUMNS) * 9.0, SEED_CELL, 7.0)
		ci.draw_rect(cell, Colors.HULL_DARK)
		ci.draw_rect(Rect2(cell.position + Vector2(1, 2), Vector2(SEED_CELL - 2.0, 4.0)), SEED_COLORS[i])


# --- The TALLOW's gate stone ------------------------------------------------

## The TALLOW's gate stone (chunk STONE_1 of the Veld Gate) as it stands in the dark hold
## (HoldCrate): the day-2 third's colour, so it reads under the hold's lamp. Out in the world
## a chunk is the ring's own rock (CHUNK_STONE).
const GATE_STONE := Color(0.475, 0.459, 0.420)


# --- A chunk of the Veld Gate --------------------------------------------------

## A chunk loose in the world (ScrapBlock.body_tint): the same rock as the ring it broke from
## (Gate._stone() dormant, HULL_MID darkened 0.18), a touch lighter (lightened 0.1) so it
## still reads as a thing to tow. The screen's glow lifts pale stone a long way, so GATE_STONE
## out here read as cream beside the ring.
const CHUNK_STONE := Color(0.314, 0.303, 0.271)

## Chunk `id`'s seams and script on `ci`, in the chunk's own frame (GateChunks.outline): the
## ring's groove under its outer face, the pale lip along its inner, and the Gates' script
## along the band the ring carries it on, in shades of `stone`, its body. Its own generator, seeded by the chunk: the same
## carving every time, and nothing drawn from the gameplay RNG.
static func draw_gate_chunk(ci: CanvasItem, id: int, stone := CHUNK_STONE) -> void:
	var home := GateChunks.home(id)
	var mid := GateChunks.mid(id)
	var turn := PI - mid
	# How far round the ring it reaches either side of its middle
	var reach := 0.0
	for p in GateChunks.gate_polygon(id):
		reach = maxf(reach, absf(wrapf(p.angle() - mid, -PI, PI)))
	var at := func(a: float, radius: float) -> Vector2:
		return (Vector2(cos(a), sin(a)) * radius - home).rotated(turn)
	var groove := PackedVector2Array()
	var edge := PackedVector2Array()
	for i in 13:
		var a := mid + lerpf(-reach, reach, i / 12.0) * 0.7
		groove.append(at.call(a, GateChunks.SCRIPT_RADIUS + 39.5))
		edge.append(at.call(a, GateChunks.SCRIPT_RADIUS - 13.0))
	# As the ring draws its own (Gate._draw_block): a dark groove, a lighter lip
	ci.draw_polyline(groove, stone.darkened(0.42), 3.0)
	ci.draw_polyline(edge, stone.lightened(0.14), 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9431 + id
	var glyphs := 3
	for g in glyphs:
		var a := mid + lerpf(-reach, reach, (g + 0.5) / glyphs) * 0.6
		var spot: Vector2 = at.call(a, GateChunks.SCRIPT_RADIUS + 10.0)
		var h := rng.randf_range(9.0, 12.0)
		# Up the ring's radius, in the chunk's frame
		var up := Vector2(cos(a), sin(a)).rotated(turn)
		var across := up.orthogonal()
		ci.draw_line(spot - up * h * 0.5, spot + up * h * 0.5, STONE_SEAM, 2.0)
		for i in rng.randi_range(1, 3):
			var y := rng.randf_range(-h / 2 + 1, h / 2 - 1)
			var w := h * rng.randf_range(0.3, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0)
			ci.draw_line(spot + up * y, spot + up * (y + rng.randf_range(-2.0, 2.0)) + across * w, STONE_SEAM, 2.0)

# --- The artifact ------------------------------------------------------------

## A third of a Gate, its back (and Lug) to -x, for collision and its dark seams.
static func third_outline() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 9:
		out.append(_ring(i / 8.0, RING_WIDTH * 0.5))
	for i in range(8, -1, -1):
		out.append(_ring(i / 8.0, -RING_WIDTH * 0.5))
	return out

## Where the Lug sits: the middle of the third's back.
static func third_back() -> Vector2:
	return _ring(0.5, RING_WIDTH * 0.5)

## Where the far side of it is, straight in from the Lug: the hollow, not the tips.
static func third_hollow() -> Vector2:
	return _ring(0.5, -RING_WIDTH * 0.5)

## The quarried blocks and the writing cut into them, unlit.
static func third() -> Node2D:
	var root := Node2D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var stone := Colors.HULL_MID.lightened(0.08)
	var half := RING_WIDTH * 0.5
	for i in THIRD_BLOCKS.size() - 1:
		var pad := BLOCK_GAP / THIRD * 0.5
		var from: float = THIRD_BLOCKS[i] + (pad if i > 0 else 0.0)
		var to: float = THIRD_BLOCKS[i + 1]
		var snapped := i == THIRD_BLOCKS.size() - 2
		if not snapped:
			to -= pad
		var points := []
		for k in 7:
			points.append(_ring(lerpf(from, to, k / 6.0), half - rng.randf_range(0.0, 2.5)))
		if snapped:  # the end it broke off at
			points.append_array([_ring(to - 0.07, half * 0.55), _ring(to - 0.01, 0.0), _ring(to - 0.09, -half * 0.5)])
		for k in range(6, -1, -1):
			points.append(_ring(lerpf(from, to - (0.03 if snapped else 0.0), k / 6.0), -half + rng.randf_range(0.0, 1.8)))
		_poly(root, points, stone)
		_arc(root, from + 0.02, to - (0.09 if snapped else 0.02), half - 4.5, Colors.HULL_DARK, 3.4)
		_arc(root, from + 0.02, to - (0.09 if snapped else 0.02), -half + 4.0, Colors.HULL_LIGHT, 2.4)
		var glyphs := maxi(1, int((to - from) * THIRD * RING / 13.0))
		for g in glyphs:
			_rune(root, rng, lerpf(from, to, (g + 0.5) / glyphs))
	return root

## One character of a Gate's script, barely there: dead stone.
static func _rune(root: Node2D, rng: RandomNumberGenerator, t: float) -> void:
	var node := Node2D.new()
	node.position = _ring(t, -RING_WIDTH * 0.5 + 14.0)
	node.rotation = _ring_angle(t) + PI / 2.0
	node.scale = Vector2.ONE * GATE_SCALE
	root.add_child(node)
	var h := rng.randf_range(8.5, 11.5)
	var strokes := [[Vector2(0, -h / 2), Vector2(0, h / 2)]]
	for i in rng.randi_range(1, 3):
		var y := rng.randf_range(-h / 2 + 1, h / 2 - 1)
		var w := h * rng.randf_range(0.3, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0)
		strokes.append([Vector2(0, y), Vector2(w, y + rng.randf_range(-2.5, 2.5))])
	for s: Array in strokes:
		_line(node, s, STONE_SEAM, 2.6)

## Rook's rock stuck to it: lumps that come away when it is first clamped (shed).
static func crust() -> Node2D:
	var root := Node2D.new()
	root.name = "Crust"
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 26:
		var lump := Polygon2D.new()
		lump.color = CRUST[i % CRUST.size()]
		var r := rng.randf_range(4.0, 7.5)
		var pts := PackedVector2Array()
		for k in 7:
			pts.append(Vector2.from_angle(k * TAU / 7.0) * r * rng.randf_range(0.75, 1.15))
		lump.polygon = pts
		lump.position = _ring(rng.randf(), rng.randf_range(-19.0, 19.0))
		root.add_child(lump)
	return root

## Throw the crust off: each lump drifts out, turning, and fades, the writing left bare.
static func shed(lumps: Node2D) -> void:
	var rng := RandomNumberGenerator.new()
	var tween := lumps.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	for lump: Node2D in lumps.get_children():
		var wait := rng.randf_range(0.0, 0.7)
		var time := rng.randf_range(0.9, 1.6)
		var out := (lump.position - RING_CENTRE * GATE_SCALE).normalized().rotated(rng.randf_range(-0.8, 0.8))
		tween.tween_property(lump, "position", lump.position + out * rng.randf_range(14.0, 34.0), time).set_delay(wait)
		tween.tween_property(lump, "rotation", rng.randf_range(-2.5, 2.5), time).set_delay(wait)
		tween.tween_property(lump, "modulate:a", 0.0, time).set_delay(wait)
	tween.chain().tween_callback(lumps.queue_free)

## The ring's angle at `t` (0..1 along the third), its middle facing -x.
static func _ring_angle(t: float) -> float:
	return PI + (t - 0.5) * THIRD

static func _ring(t: float, off: float) -> Vector2:
	return (RING_CENTRE + Vector2.from_angle(_ring_angle(t)) * (RING + off)) * GATE_SCALE

static func _arc(root: Node2D, from: float, to: float, off: float, color: Color, width: float) -> void:
	var points := []
	for k in 9:
		points.append(_ring(lerpf(from, to, k / 8.0), off))
	_line(root, points, color, width)


# --- Shapes ------------------------------------------------------------------

static func _poly(root: Node2D, points: Array, color: Color) -> void:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array(points)
	p.color = color
	root.add_child(p)

static func _line(root: Node2D, points: Array, color: Color, width: float) -> void:
	var l := Line2D.new()
	l.points = PackedVector2Array(points)
	l.width = width
	l.default_color = color
	root.add_child(l)
