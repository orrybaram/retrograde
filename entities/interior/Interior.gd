extends Node2D
class_name Interior

## The inside of a big derelict, loaded while it is boarded (InteriorHost) and freed on the
## way out. It is a realm of its own for the Sweep (SonarSurface.REALM_GROUP): its walls are
## the only surfaces the drone's rings meet, and nothing in here shapes a ring outside.
##
## The geometry is `layout`, a grid of TILE px cells, one string per row:
##   `#` wall: solid bulkhead plate (SonarMaterial.BULKHEAD), glowing where a ring touches
##       it (SonarGlow); runs of wall are merged into rectangles (wall_rects)
##   `.` deck, open
##   `B` the breach: open deck the drone came in by and leaves by (once it has been
##       EXIT_ARM_DISTANCE from where it started)
##   `S` where the drone starts, nose east (+X)
##   ` ` nothing: outside the hull, never drawn
##   anything else: open deck, kept in `markers` for the pieces built on it
##       (_build_pieces). `C` is the console's cell.
##
## Later pieces go in through markers: a door, a grate run or a lock is a letter in the
## layout and a node built on its cell in _build_pieces (its own StaticBody2D on
## INTERIOR_LAYER with a SonarSurface of its own material: a door one that can open, a grate
## one rings pass through at a cost). Cells and positions: cells_of(), cell_rect(),
## cell_center().
##
## It is dark inside: everything drawn under `_art` goes through the lamp shader, at
## AMBIENT away from the drone and lit within Drone.LAMP_RADIUS of it.

## The drone flew back into the breach: the host takes the player out.
signal left_through_breach

const TILE := 24.0
const WALL := "#"
const DECK := "."
const BREACH := "B"
const START := "S"
const VOID := " "
const CONSOLE := "C"
## How far (px) the drone has to get from where it started before the breach lets it out.
const EXIT_ARM_DISTANCE := 72.0
const INTERIOR_LAYER := Drone.INTERIOR_LAYER
## How bright the dark is away from the lamp.
const AMBIENT := 0.3
## How far past the grid the solid frame round it runs (px): further than any charge a
## player will hold (a ring's reach is SonarPulse.END_RADIUS per strength).
const FRAME := 12000.0
## Solid, silent, unseen: what lies past the grid. A ring's amplitude spreads sideways round
## an edge (SonarRing), so without it the open void past the outer walls would fill a ring
## back in out there.
static var OUTSIDE := SonarMaterial.make(INF, 1.0, false)

@export var layout: PackedStringArray = PackedStringArray()
## The derelict this is the inside of (BigDerelict.key).
@export var derelict_key := ""

var drone: Drone = null
## Marker letter -> the cells it is on (Array[Vector2i]), for every letter that isn't
## wall, deck, void or breach.
var markers := {}
var walls: StaticBody2D = null
var _grid: Array[String] = []
var _spawn := Vector2.ZERO
var _exit_armed := false
var _left := false
var _art: Node2D = null
var _lamp_material: ShaderMaterial = null
## The breach's look: a few stars through the tear, on their own RNG (never RNG.rng).
var _stars := PackedVector2Array()

func _init() -> void:
	# A realm before anything under it enters the tree (SonarSurface.realm)
	add_to_group(SonarSurface.REALM_GROUP)

func _ready() -> void:
	add_to_group("interiors")
	_grid.assign(Array(layout))
	_find_markers()
	_build_art()
	_build_walls()
	_build_pieces()
	_spawn_drone()

func _physics_process(_dt: float) -> void:
	if drone == null or _left:
		return
	if not _exit_armed and drone.position.distance_to(_spawn) > EXIT_ARM_DISTANCE:
		_exit_armed = true
	if _exit_armed and cell_char(cell_of(drone.position)) == BREACH:
		_left = true
		left_through_breach.emit()

func _process(_dt: float) -> void:
	if _lamp_material and drone:
		_lamp_material.set_shader_parameter("lamp_pos", drone.global_position)

# --- The grid ------------------------------------------------------------------

func size_cells() -> Vector2i:
	var w := 0
	for row in _grid:
		w = maxi(w, row.length())
	return Vector2i(w, _grid.size())

## The letter at `cell` (VOID off the grid).
func cell_char(cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= _grid.size() or cell.x < 0 or cell.x >= _grid[cell.y].length():
		return VOID
	return _grid[cell.y][cell.x]

## The cell under `local` (this node's space).
func cell_of(local: Vector2) -> Vector2i:
	return Vector2i(floori(local.x / TILE), floori(local.y / TILE))

func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * TILE, Vector2(TILE, TILE))

func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * TILE

## Every cell carrying `letter`, row by row.
func cells_of(letter: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in _grid.size():
		for x in _grid[y].length():
			if _grid[y][x] == letter:
				out.append(Vector2i(x, y))
	return out

## Whether `cell` is open: anything but wall or void.
func is_open(cell: Vector2i) -> bool:
	var c := cell_char(cell)
	return c != WALL and c != VOID

## Where the drone starts (this node's space).
func spawn_position() -> Vector2:
	return _spawn

## The console's spot, the centre of the `C` cell (this node's space), or the far end.
func console_position() -> Vector2:
	var cells := cells_of(CONSOLE)
	return cell_center(cells[0]) if not cells.is_empty() else Vector2(size_cells()) * TILE

## Whether the breach lets the drone out yet (it has been far enough from the start).
func is_exit_armed() -> bool:
	return _exit_armed

## The cells of `letters` merged into rectangles (in cells): runs along each row, joined
## down the rows while a run below covers exactly the same columns.
static func wall_rects(rows: PackedStringArray, letters := WALL) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var open := {}  # Vector2i(x0, x1) -> Rect2i still growing
	for y in rows.size():
		var row := rows[y]
		var runs: Array[Vector2i] = []
		var x := 0
		while x < row.length():
			if letters.contains(row[x]):
				var x0 := x
				while x < row.length() and letters.contains(row[x]):
					x += 1
				runs.append(Vector2i(x0, x))
			else:
				x += 1
		var still := {}
		for run in runs:
			if open.has(run):
				var r: Rect2i = open[run]
				r.size.y += 1
				still[run] = r
			else:
				still[run] = Rect2i(run.x, y, run.y - run.x, 1)
		for run in open:
			if not still.has(run):
				out.append(open[run])
		open = still
	for run in open:
		out.append(open[run])
	return out

func _find_markers() -> void:
	markers.clear()
	for y in _grid.size():
		for x in _grid[y].length():
			var c := _grid[y][x]
			if c in [WALL, DECK, VOID, BREACH]:
				continue
			if not markers.has(c):
				markers[c] = []
			markers[c].append(Vector2i(x, y))
	var starts: Array = markers.get(START, [])
	_spawn = cell_center(starts[0]) if not starts.is_empty() else Vector2.ZERO

# --- Building ------------------------------------------------------------------

## Solid wall: one body, a collision polygon and a glowing BULKHEAD surface per rectangle.
func _build_walls() -> void:
	walls = StaticBody2D.new()
	walls.name = "Walls"
	walls.collision_layer = INTERIOR_LAYER
	walls.collision_mask = 0
	add_child(walls)
	_build_frame()
	var i := 0
	for r in wall_rects(layout):
		add_wall_piece(walls, Rect2(Vector2(r.position) * TILE, Vector2(r.size) * TILE), "Wall%d" % i)
		i += 1

## Four slabs round the grid, a SonarSurface and no body: the drone never gets there.
func _build_frame() -> void:
	var box := Rect2(Vector2.ZERO, Vector2(size_cells()) * TILE)
	var outer := box.grow(FRAME)
	var slabs: Array[PackedVector2Array] = []
	for r: Rect2 in [
		Rect2(outer.position, Vector2(outer.size.x, FRAME)),
		Rect2(Vector2(outer.position.x, box.end.y), Vector2(outer.size.x, FRAME)),
		Rect2(Vector2(outer.position.x, box.position.y), Vector2(FRAME, box.size.y)),
		Rect2(Vector2(box.end.x, box.position.y), Vector2(FRAME, box.size.y)),
	]:
		slabs.append(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
	var frame := SonarSurface.new()
	frame.name = "Outside"
	frame.sonar_material = OUTSIDE
	add_child(frame)
	frame.set_polygons(slabs)

## A solid rectangle `rect` (this node's space) under `body`, that a ring meets as `mat`
## and that glows where one touches it. The pieces of later tickets (a door's leaf) are
## built the same way on their own bodies. Returns the collision polygon.
func add_wall_piece(body: CollisionObject2D, rect: Rect2, piece_name: String, mat: SonarMaterial = SonarMaterial.BULKHEAD) -> CollisionPolygon2D:
	var cp := CollisionPolygon2D.new()
	cp.name = piece_name
	cp.polygon = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	body.add_child(cp)
	var surface := SonarSurface.attach(body, cp, SonarSurface.Preset.PLATE, mat)
	surface.name = piece_name + "Sonar"
	if mat.reactive:
		SonarGlow.on(surface)
	return cp

## The pieces built on marker cells (doors, grates, locks, the console). None yet.
func _build_pieces() -> void:
	pass

func _spawn_drone() -> void:
	drone = Drone.new()
	drone.name = "Drone"
	drone.position = _spawn
	add_child(drone)

# --- Looks ---------------------------------------------------------------------

func _build_art() -> void:
	_art = Node2D.new()
	_art.name = "Art"
	_art.z_index = -1
	_lamp_material = ShaderMaterial.new()
	_lamp_material.shader = preload("res://entities/interior/InteriorLamp.gdshader")
	_lamp_material.set_shader_parameter("lamp_radius", Drone.LAMP_RADIUS)
	_lamp_material.set_shader_parameter("ambient", AMBIENT)
	_lamp_material.set_shader_parameter("lamp_pos", _spawn)
	_art.material = _lamp_material
	_art.draw.connect(_draw_art)
	add_child(_art)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(derelict_key)
	for cell in cells_of(BREACH):
		for k in 3:
			_stars.append(cell_rect(cell).position + Vector2(rng.randf_range(3, TILE - 3), rng.randf_range(3, TILE - 3)))

func _draw_art() -> void:
	var dims := size_cells()
	for y in dims.y:
		for x in dims.x:
			var cell := Vector2i(x, y)
			var c := cell_char(cell)
			var r := cell_rect(cell)
			if c == BREACH:
				_art.draw_rect(r, Colors.SPACE)
			elif is_open(cell):
				_art.draw_rect(r, Colors.NEBULA_HAZE)
				_art.draw_rect(r.grow(-1.0), Colors.HULL_DARK, false, 1.0)
			elif c == WALL and _touches_open(cell):
				_art.draw_rect(r, Colors.HULL_MID)
	# The wall's faces onto the deck
	for y in dims.y:
		for x in dims.x:
			var cell := Vector2i(x, y)
			if cell_char(cell) != WALL:
				continue
			var r := cell_rect(cell)
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if is_open(cell + side):
					var a := r.get_center() + Vector2(side) * TILE * 0.5 + Vector2(side).orthogonal() * TILE * 0.5
					var b := r.get_center() + Vector2(side) * TILE * 0.5 - Vector2(side).orthogonal() * TILE * 0.5
					_art.draw_line(a, b, Colors.HULL_LIGHT, 2.0)
	# Through the breach: space, a few stars, and the hazard chevrons pointing out
	for p in _stars:
		_art.draw_circle(p, 0.8, Colors.CREAM_SOFT)
	var breach := cells_of(BREACH)
	if not breach.is_empty():
		var top := cell_rect(breach[0])
		var bottom := cell_rect(breach[breach.size() - 1])
		var mid := (top.get_center() + bottom.get_center()) * 0.5 + Vector2(TILE, 0)
		for i in 2:
			var x := mid.x + 6.0 - i * 9.0
			_art.draw_polyline(PackedVector2Array([Vector2(x + 5, mid.y - 7), Vector2(x, mid.y), Vector2(x + 5, mid.y + 7)]),
				Color(Colors.MUSTARD, 0.8 - i * 0.3), 2.0)
	# Where the console will stand
	for cell in cells_of(CONSOLE):
		_art.draw_rect(cell_rect(cell).grow(-5.0), Colors.MUSTARD_DARK)
		_art.draw_rect(cell_rect(cell).grow(-5.0), Colors.MUSTARD, false, 1.0)

func _touches_open(cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if is_open(cell + Vector2i(dx, dy)):
				return true
	return false
