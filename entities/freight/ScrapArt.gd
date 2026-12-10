extends RefCounted
class_name ScrapArt

## How a ScrapBlock is drawn over its body: scrap as a strapped bale (one of three, by its
## shape), the artifact as a third of a Gate's ring under a crust of Rook's rock. Everything
## here is Node2Ds in the block's own space, Lug at -x.

## The bales, by ScrapBlock.shape.
enum Bale { CRUSHED, LAYERS, BURSTING }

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

## The bale `shape`, `scale` times plain size. `cuts` are the grades it was cut with
## (HarvestTiming.Grade; empty reads as all GOOD), `count` how many cuts fell it.
static func bale(shape: int, scale: float, cuts: Array[int], count: int) -> Node2D:
	var root := Node2D.new()
	root.scale = Vector2.ONE * scale
	match shape:
		Bale.LAYERS:
			_layers(root, cuts, count)
			_strap(root, -6.0, 12.5)
			_strap(root, 7.0, 12.5)
		Bale.BURSTING:
			_sheets(root, 1.8)
			_line(root, [Vector2(17, -4), Vector2(22, -6)], Colors.CREAM_SOFT, 1.8)
			_line(root, [Vector2(16, 8), Vector2(20, 12)], DEEP, 2.2)
			_line(root, [Vector2(9, -11), Vector2(14, -15)], BRIGHT, 2.2)
			_strap(root, -8.0, 9.6)
			_strap(root, 6.0, 9.6)
		_:
			_sheets(root, 1.1)
			_strap(root, -7.0, 13.0)
			_strap(root, 7.0, 13.0)
	if shape != Bale.LAYERS:
		_flecks(root, cuts.count(HarvestTiming.Grade.PERFECT))
	return root

## Where a bale's cut faces are, for the glow (hot_edges).
static func cut_lines(shape: int, count: int) -> Array:
	if shape != Bale.LAYERS:
		return [[Vector2(-15, -9), Vector2(-15, 9)], [Vector2(16, -8), Vector2(16, 8)]]
	var out := []
	var h := 24.0 / count
	for i in count - 1:
		var y := -12.0 + h * (i + 1)
		out.append([Vector2(-14, y), Vector2(16, y)])
	return out

## The cut faces still hot: they cool away over COOL_TIME and go.
static func hot_edges(shape: int, scale: float, count: int) -> Node2D:
	var root := Node2D.new()
	root.name = "HotEdges"
	root.scale = Vector2.ONE * scale
	for l: Array in cut_lines(shape, count):
		_line(root, l, Colors.ORANGE, 3.4)
		_line(root, l, Colors.YELLOW, 1.6)
	return root

static func _sheets(root: Node2D, bend: float) -> void:
	var rows := [[-8.6, BRIGHT, 2.6], [-5.0, DEEP, 2.0], [-1.5, Colors.CREAM_SOFT, 2.8],
		[3.0, Colors.HULL_MID, 1.4], [6.0, BRIGHT, 2.6], [8.8, DEEP, 1.6]]
	for i in rows.size():
		var y: float = rows[i][0]
		var b := bend if i % 2 else -bend
		_line(root, [Vector2(-14, y), Vector2(-5, y + b), Vector2(5, y - b), Vector2(14.5, y)], rows[i][1], rows[i][2])

## One layer a cut, as bright as the cut was clean.
static func _layers(root: Node2D, cuts: Array[int], count: int) -> void:
	var h := 24.0 / count
	for i in count:
		var grade: int = cuts[i] if i < cuts.size() else HarvestTiming.Grade.GOOD
		var y := -12.0 + i * h
		var sag := 0.0 if grade == HarvestTiming.Grade.PERFECT else (0.8 if grade == HarvestTiming.Grade.GOOD else 1.8)
		var tone := Colors.CREAM if grade == HarvestTiming.Grade.PERFECT \
			else (Colors.CREAM_SOFT if grade == HarvestTiming.Grade.GOOD else DEEP)
		if i % 2:
			tone = tone.darkened(0.07)
		_poly(root, [Vector2(-15, y + 0.4), Vector2(-4, y + 0.4 + sag), Vector2(7, y + 0.4),
			Vector2(16, y + 0.6), Vector2(16, y + h - 1.6), Vector2(5, y + h - 1.2 - sag * 0.5),
			Vector2(-15, y + h - 1.2)], tone)

static func _strap(root: Node2D, x: float, half: float) -> void:
	_rect(root, Rect2(x - 1.6, -half, 3.2, half * 2.0), Colors.HULL_DARK)
	_rect(root, Rect2(x - 2.4, -2.4, 4.8, 4.8), Colors.ORANGE)

static func _flecks(root: Node2D, count: int) -> void:
	var at := [Vector2(0, -5), Vector2(12, 5), Vector2(0, 6), Vector2(12, -6), Vector2(-12, 4)]
	for i in mini(count, at.size()):
		var p: Vector2 = at[i]
		_poly(root, [p + Vector2(0, -2.2), p + Vector2(2.2, 0), p + Vector2(0, 2.2), p + Vector2(-2.2, 0)], Colors.PRIMARY)


# --- A hold's containers -----------------------------------------------------

## A hold container's ribs (HoldCrate) on `ci`, for a box `size` px centred on its origin: an
## inset frame, `ribs` panels across its length, and a stone `seam` down its middle. (The
## TALLOW's artifact is a gate stone: draw_gate_stone.)
static func draw_can(ci: CanvasItem, size: Vector2, ribs: int, seam: bool) -> void:
	var h := size * 0.5
	var inset := Rect2(-h + Vector2(4, 4), size - Vector2(8, 8))
	ci.draw_rect(inset, Colors.HULL_DARK, false, 1.0)
	for k in range(1, ribs):
		var x := -h.x + size.x * k / ribs
		ci.draw_line(Vector2(x, inset.position.y), Vector2(x, inset.end.y), Colors.HULL_DARK, 1.0)
	if seam:
		ci.draw_line(Vector2(-h.x + 6, 0), Vector2(h.x - 6, 0), STONE_SEAM, 2.0)


# --- The TALLOW's gate stone ------------------------------------------------

## One stone of a Gate's ring, cut loose long ago and stowed in the TALLOW's hold: a slab
## curved like the ring it came from (its outer face up, -y), ends cut along the ring's
## radius, the Gates' script along it. Dead stone, the day-2 third's colour.
const GATE_STONE := Color(0.475, 0.459, 0.420)
## How far round the ring it reaches either side of its middle (radians): little, so it fills
## its box and the Lugs sit on its faces.
const GATE_STONE_SPAN := 0.2

## The ring the stone is cut from, for a stone `size` px: [outer radius, centre (below the
## stone, +y), inner radius].
static func _stone_ring(size: Vector2) -> Array:
	var r := size.x * 0.5 / sin(GATE_STONE_SPAN)
	# Its box runs from the outer face's top down to the inner face's ends
	var inner := (r - size.y) / cos(GATE_STONE_SPAN)
	return [r, Vector2(0.0, r - size.y * 0.5), inner]

static func _stone_point(size: Vector2, at: float, radius: float) -> Vector2:
	var ring := _stone_ring(size)
	return (ring[1] as Vector2) + Vector2(sin(at), -cos(at)) * radius

## The stone's outline, `size` px round its origin (its box: `size`).
static func gate_stone_outline(size: Vector2) -> PackedVector2Array:
	var ring := _stone_ring(size)
	var out := PackedVector2Array()
	for i in 9:
		out.append(_stone_point(size, lerpf(-GATE_STONE_SPAN, GATE_STONE_SPAN, i / 8.0), ring[0]))
	for i in range(8, -1, -1):
		out.append(_stone_point(size, lerpf(-GATE_STONE_SPAN, GATE_STONE_SPAN, i / 8.0), ring[2]))
	return out

## Its seams and script on `ci`, `size` px round its origin: a dark groove under the outer
## face, a pale edge along the inner, a chip off one end, and the runes between.
static func draw_gate_stone(ci: CanvasItem, size: Vector2) -> void:
	var ring := _stone_ring(size)
	var outer: float = ring[0]
	var inner: float = ring[2]
	var span := GATE_STONE_SPAN * 0.92
	var groove := PackedVector2Array()
	var edge := PackedVector2Array()
	for i in 13:
		var a := lerpf(-span, span, i / 12.0)
		groove.append(_stone_point(size, a, outer - 4.5))
		edge.append(_stone_point(size, a, inner + 3.0))
	ci.draw_polyline(groove, Colors.HULL_DARK, 3.0)
	ci.draw_polyline(edge, Colors.HULL_LIGHT, 2.0)
	# The corner it broke at, long ago
	var chip := _stone_point(size, GATE_STONE_SPAN, inner)
	ci.draw_colored_polygon(PackedVector2Array([chip, chip + Vector2(-9, 0), chip + Vector2(-2, -9)]), STONE_SEAM)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mid := (outer + inner) * 0.5
	var glyphs := 5
	for g in glyphs:
		var a := lerpf(-span, span, (g + 0.5) / glyphs) * 0.85
		var at := _stone_point(size, a, mid - 1.0)
		var h := rng.randf_range(9.0, 12.0)
		var up := Vector2(sin(a), -cos(a))
		var across := up.orthogonal()
		ci.draw_line(at - up * h * 0.5, at + up * h * 0.5, STONE_SEAM, 2.0)
		for i in rng.randi_range(1, 3):
			var y := rng.randf_range(-h / 2 + 1, h / 2 - 1)
			var w := h * rng.randf_range(0.3, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0)
			ci.draw_line(at + up * y, at + up * (y + rng.randf_range(-2.0, 2.0)) + across * w, STONE_SEAM, 2.0)


# --- A chunk of the Veld Gate --------------------------------------------------

## Chunk `id`'s seams and script on `ci`, in the chunk's own frame (GateChunks.outline): the
## ring's groove under its outer face, the pale lip along its inner, and the Gates' script
## along the band the ring carries it on. Its own generator, seeded by the chunk: the same
## carving every time, and nothing drawn from the gameplay RNG.
static func draw_gate_chunk(ci: CanvasItem, id: int) -> void:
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
	ci.draw_polyline(groove, Colors.HULL_DARK, 3.0)
	ci.draw_polyline(edge, Colors.HULL_LIGHT, 2.0)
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

static func _rect(root: Node2D, r: Rect2, color: Color) -> void:
	_poly(root, [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], color)

static func _line(root: Node2D, points: Array, color: Color, width: float) -> void:
	var l := Line2D.new()
	l.points = PackedVector2Array(points)
	l.width = width
	l.default_color = color
	root.add_child(l)
