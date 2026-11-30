extends Node2D
class_name Interior

## The inside of a big derelict, loaded while it is boarded (InteriorHost) and freed on the
## way out. The ship itself flies in it (BoardedState). It is a realm of its own for the
## Sweep (SonarSurface.REALM_GROUP): while the ship is aboard its rings meet only these walls
## (SonarPulse.enter_realm), and nothing in here shapes a ring outside.
##
## The geometry is `layout`, a grid of TILE px cells, one string per row:
##   `#` wall: solid bulkhead plate (SonarMaterial.BULKHEAD): it blocks a ring and gives
##       nothing back; runs of wall are merged into rectangles (wall_rects)
##   `.` deck, open
##   `B` the breach: open deck the ship came in by and leaves by (once it has been
##       EXIT_ARM_DISTANCE from where it started)
##   `S` where the ship starts, nose east (+X)
##   ` ` nothing: outside the hull, never drawn
##   `g` grate: solid to the ship, but a ring goes through at a cost (SonarMaterial.GRATE);
##       hatched bars, glowing mustard where a ring crosses
##   `1`..`9` a door (Door) across the deck, one run of cells per digit: solid until its
##       lock opens it
##   `a`..`f` the lock (GrateLock) of door `1`..`6`, in the wall behind a grate: a ring that
##       still reaches it opens its door
##   anything else: open deck, kept in `markers` for the pieces built on it
##       (_build_pieces). `C` is the console's cell.
##
## Pieces go in through markers: a letter in the layout and a node built on its cells in
## _build_pieces (its own StaticBody2D on INTERIOR_LAYER with a SonarSurface of its own
## material). Cells and positions: cells_of(), cell_rect(), cell_center().
##
## A door opened is marked in Progress (OPENED_DOORS, door_key()) as its lock hears the ring,
## and a door already marked starts open when the interior loads.
##
## The console (`C`) is the derelict's computer: the ship parked within CONSOLE_REACH of it,
## nearly still, gets a TERMINAL prompt (`prompt`, shown by IndicatorManager), and the
## confirm key opens the DerelictTerminal (%DerelictTerminal, group `derelict_terminal`) on
## computer_key(). While it is open the ship takes no input (FlyingState.ui_blocks_input).
##
## It is all but black inside: everything is drawn through the lamp shader at AMBIENT, with
## a faint glow round the ship, and the deck is lit full wherever the ship's Sweep ring has
## just passed (SonarReveal), fading back over REVEAL_FADE. The walls, grates and doors are
## drawn on their own (`_wall_art`, `_wall_material`) and the ring never lights them: they
## stand dark against the lit deck. The console's screen and the locks light themselves.
##
## What the Sweep has found is kept as a chart (chart_texture), which the minimap draws while
## the ship is aboard: deck faint, walls bright, only where a ring has been. The host keeps it
## between boardings in a session (InteriorHost).

## The ship flew back into the breach: the host takes it out.
signal left_through_breach

## Sized so the ship (about 22 x 18 px) has room: a corridor three cells wide is 120 px.
const TILE := 40.0
const WALL := "#"
const DECK := "."
const BREACH := "B"
const START := "S"
const VOID := " "
const CONSOLE := "C"
const GRATE := "g"
## Door digits, and the lock letter of each in the same place: lock `a` opens door `1`.
const DOORS := "123456789"
const LOCKS := "abcdef"
## How far (px) the ship has to get from where it started before the breach lets it out.
const EXIT_ARM_DISTANCE := 120.0
## How near the console (px, from its cell's centre) and how slow (px/s) the ship has to be
## for its terminal to open.
const CONSOLE_REACH := 60.0
const CONSOLE_STILL := 30.0
const INTERIOR_LAYER := FlyingState.INTERIOR_LAYER
## The dark (InteriorLamp.gdshader): how bright the interior is with nothing lighting it, the
## faint glow round the ship (px, and how bright at its heart), and how long (s) what a Sweep
## ring lit takes to fade back into the dark (SonarReveal).
const AMBIENT := 0.08
const GLOW_RADIUS := 60.0
const GLOW_STRENGTH := 0.45
const REVEAL_FADE := 1.5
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

## The ship flying in here (set by the host as it boards), or null.
var ship: Node2D = null
## The prompt shown under the ship while it is aboard (IndicatorManager): "" for none.
var prompt := ""
## Marker letter -> the cells it is on (Array[Vector2i]), for every letter that isn't
## wall, deck, void or breach.
var markers := {}
var walls: StaticBody2D = null
var grates: StaticBody2D = null
## Door number -> Door, and -> its GrateLock.
var doors := {}
var locks := {}
var _grid: Array[String] = []
var _spawn := Vector2.ZERO
var _exit_armed := false
var _left := false
var _art: Node2D = null
## The dark: the lamp shader the art and the doors are drawn through, and what the ship's
## Sweep has lit (SonarReveal), on the interior's own clock (`_now`).
var _lamp_material: ShaderMaterial = null
## The walls' own: the same dark, but a ring never lights them (`use_reveal` off).
var _wall_material: ShaderMaterial = null
var _wall_art: Node2D = null
var reveal: SonarReveal = null
## The minimap's chart of what the Sweep has found (chart_texture): one pixel per
## SonarReveal cell, deck faint and walls bright where seen, clear where not.
var _chart: Image = null
var _chart_tex: ImageTexture = null
var _now := 0.0
## The breach's look: a few stars through the tear, on their own RNG (never RNG.rng).
var _stars := PackedVector2Array()
var _terminal: DerelictTerminal = null
var _console_t := 0.0
var _console_fx: Node2D = null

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
	_build_console_fx()

func _physics_process(_dt: float) -> void:
	if not _has_ship() or _left:
		return
	var at := ship_position()
	if not _exit_armed and at.distance_to(_spawn) > EXIT_ARM_DISTANCE:
		_exit_armed = true
	if _exit_armed and cell_char(cell_of(at)) == BREACH:
		_left = true
		prompt = ""
		left_through_breach.emit()
		return
	prompt = EventBus.key_prompt("menu_accept", "TERMINAL") if can_open_terminal() else ""

func _process(dt: float) -> void:
	_console_t += dt
	_now += dt
	_update_dark()
	if _console_fx:
		_console_fx.queue_redraw()

## The confirm key at the console opens its terminal. Only a press nothing over the game
## took (a radio line on air, a menu).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"menu_accept") and not event.is_echo() and can_open_terminal():
		if open_terminal():
			get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if is_terminal_open():
		_terminal.close()

# --- The console ---------------------------------------------------------------

## Whether the ship is parked at the console: within CONSOLE_REACH of it and no faster
## than CONSOLE_STILL.
func at_console() -> bool:
	if not _has_ship() or _left or cells_of(CONSOLE).is_empty():
		return false
	return ship_position().distance_to(console_position()) <= CONSOLE_REACH \
			and ship_velocity().length() <= CONSOLE_STILL

## Where the ship is, in this node's space (the spawn with no ship).
func ship_position() -> Vector2:
	return to_local(ship.global_position) if _has_ship() else _spawn

## The ship's velocity (px/s, global), or zero.
func ship_velocity() -> Vector2:
	if not _has_ship():
		return Vector2.ZERO
	var v: Variant = ship.get("linear_velocity")
	return v if v is Vector2 else Vector2.ZERO

func _has_ship() -> bool:
	return ship != null and is_instance_valid(ship)

## Parked at the console with nothing over the game: the confirm key would open it.
func can_open_terminal() -> bool:
	return at_console() and not is_terminal_open() and not FlyingState.ui_blocks_input(get_tree())

## The key its computer is read under: the derelict's (BigDerelict.computer_key()), or
## this interior's derelict_key with no derelict about.
func computer_key() -> String:
	var d := BigDerelict.find_by_key(get_tree(), derelict_key) if is_inside_tree() else null
	return d.computer_key() if d else derelict_key

## Opens the console's terminal, the ship brought to rest. Returns whether it opened.
func open_terminal() -> bool:
	var t := _find_terminal()
	if t == null or t.visible or not _has_ship():
		return false
	var body := ship as RigidBody2D
	if body:
		body.linear_velocity = Vector2.ZERO
		body.angular_velocity = 0.0
	prompt = ""
	t.open(computer_key())
	return true

func is_terminal_open() -> bool:
	return _terminal != null and is_instance_valid(_terminal) and _terminal.visible

func _find_terminal() -> DerelictTerminal:
	if (_terminal == null or not is_instance_valid(_terminal)) and is_inside_tree():
		_terminal = get_tree().get_first_node_in_group("derelict_terminal") as DerelictTerminal
	return _terminal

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

## Whether `cell` is open deck: anything but wall, void, grate or lock (a door's cells are
## deck, shut or not).
func is_open(cell: Vector2i) -> bool:
	var c := cell_char(cell)
	return c != WALL and c != VOID and c != GRATE and not LOCKS.contains(c)

## Door `n` (its digit in the layout), or null.
func door(n: int) -> Door:
	return doors.get(n) as Door

## Door `n`'s lock, or null.
func lock(n: int) -> GrateLock:
	return locks.get(n) as GrateLock

func is_door_open(n: int) -> bool:
	var d := door(n)
	return d != null and d.is_open()

## Door `n`'s Progress key (OPENED_DOORS): `<derelict_key>/door_<n>`.
func door_key(n: int) -> String:
	return "%s/door_%d" % [derelict_key, n]

## Where the ship starts (this node's space).
func spawn_position() -> Vector2:
	return _spawn

## The console's spot, the centre of the `C` cell (this node's space), or the far end.
func console_position() -> Vector2:
	var cells := cells_of(CONSOLE)
	return cell_center(cells[0]) if not cells.is_empty() else Vector2(size_cells()) * TILE

## Whether the breach lets the ship out yet (it has been far enough from the start).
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

## Solid wall: one body, a collision polygon and a BULKHEAD surface per rectangle.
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

## Four slabs round the grid, a SonarSurface and no body: the ship never gets there.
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

## A solid rectangle `rect` (this node's space) under `body`, that a ring meets as `mat`,
## glowing where one touches it when `mat` is reactive (grates and locks; not walls). The pieces of later tickets (a door's leaf) are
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

## The pieces built on marker cells: grates, doors and their locks (the console is #214's).
func _build_pieces() -> void:
	_build_grates()
	for k in DOORS.length():
		var digit := DOORS[k]
		var cells := cells_of(digit)
		if cells.is_empty():
			continue
		var n := k + 1
		var d := _build_door(n, _cells_rect(cells))
		if k < LOCKS.length():
			for lock_cell in cells_of(LOCKS[k]):
				_build_lock(n, lock_cell, d)
	_open_what_was_opened()

## Every grate run, one body: GRATE pieces, glowing mustard where a ring crosses them.
func _build_grates() -> void:
	var rects := wall_rects(layout, GRATE)
	if rects.is_empty():
		return
	grates = StaticBody2D.new()
	grates.name = "Grates"
	grates.collision_layer = INTERIOR_LAYER
	grates.collision_mask = 0
	add_child(grates)
	var i := 0
	for r in rects:
		add_wall_piece(grates, Rect2(Vector2(r.position) * TILE, Vector2(r.size) * TILE), "Grate%d" % i, SonarMaterial.GRATE)
		i += 1
	for glow in grates.find_children("SonarGlow", "SonarGlow", true, false):
		(glow as SonarGlow).touch_color = Colors.MUSTARD

func _build_door(n: int, rect: Rect2) -> Door:
	var d := Door.new()
	d.name = "Door%d" % n
	d.number = n
	d.key = door_key(n)
	d.rect = rect
	d.collision_layer = INTERIOR_LAYER
	d.collision_mask = 0
	d.material = _wall_material
	add_child(d)
	d.opened.connect(_recolor_chart)
	d.collision = add_wall_piece(d, rect, "Leaf")
	doors[n] = d
	return d

func _build_lock(n: int, cell: Vector2i, d: Door) -> void:
	var l := GrateLock.new()
	l.name = "Lock%d" % n
	l.rect = cell_rect(cell)
	l.door = d
	l.collision_layer = INTERIOR_LAYER
	l.collision_mask = 0
	add_child(l)
	add_wall_piece(l, l.rect, "Plate", SonarMaterial.LOCK)
	l.glow = l.find_child("SonarGlow", true, false) as SonarGlow
	l.heard.connect(_on_lock_heard.bind(n))
	locks[n] = l

## The smallest rect (this node's space) round `cells`.
func _cells_rect(cells: Array[Vector2i]) -> Rect2:
	var r := cell_rect(cells[0])
	for c in cells:
		r = r.merge(cell_rect(c))
	return r

func _on_lock_heard(n: int) -> void:
	var gs := _game_state()
	if gs:
		gs.progress.mark(Progress.OPENED_DOORS, door_key(n))

## Doors already marked open (a load, a second boarding) start open, their locks lit.
func _open_what_was_opened() -> void:
	var gs := _game_state()
	if gs == null:
		return
	for n in doors:
		if gs.progress.holds(Progress.OPENED_DOORS, door_key(n)):
			(doors[n] as Door).open(false)
			if locks.has(n):
				(locks[n] as GrateLock).set_heard_quietly()

func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null

# --- Looks ---------------------------------------------------------------------

## The dark brought up to date: the glow on the ship, and what its rings have swept lit.
func _update_dark() -> void:
	if _lamp_material == null:
		return
	for m: ShaderMaterial in [_lamp_material, _wall_material]:
		m.set_shader_parameter("now", _now)
		m.set_shader_parameter("reveal_origin", global_position)
		if _has_ship():
			m.set_shader_parameter("lamp_pos", ship.global_position)
	if _has_ship():
		var sonar := ship.get("sonar") as SonarPulse
		if sonar:
			reveal.stamp(sonar.rings(), _now, global_position)
	_lamp_material.set_shader_parameter("reveal", reveal.texture())
	_update_chart()

# --- The chart (the minimap aboard) --------------------------------------------

## The chart colours: deck the Sweep has found, and the walls round it.
static var CHART_DECK := Color(Colors.PRIMARY, 0.18)
static var CHART_WALL := Color(Colors.PRIMARY, 1.0)

## What the Sweep has found of this interior, for the minimap: one pixel per SonarReveal
## cell (chart_cell() px), from chart_origin(). Deck seen is a faint fill, walls (and grates,
## locks, shut doors) seen are bright, the rest clear.
func chart_texture() -> Texture2D:
	return _chart_tex

## The chart's top-left, global px.
func chart_origin() -> Vector2:
	return global_position

## World px per chart pixel.
func chart_cell() -> float:
	return SonarReveal.CELL

## What the chart shows at `local` once seen: CHART_WALL, CHART_DECK, or clear off the hull.
func chart_color(local: Vector2) -> Color:
	var cell := cell_of(local)
	var c := cell_char(cell)
	if c == VOID:
		return Color(0, 0, 0, 0)
	if c == WALL or c == GRATE or LOCKS.contains(c):
		return CHART_WALL
	if DOORS.contains(c) and not is_door_open(DOORS.find(c) + 1):
		return CHART_WALL
	return CHART_DECK

## Newly seen cells onto the chart.
func _update_chart() -> void:
	if reveal == null or _chart == null:
		return
	var fresh := reveal.take_fresh()
	if fresh.is_empty():
		return
	for k in fresh:
		_chart.set_pixel(k % reveal.size.x, k / reveal.size.x, chart_color(reveal.cell_center(k)))
	_chart_tex.update(_chart)

## Every seen cell coloured again (a door opened: its cells are deck now).
func _recolor_chart() -> void:
	if reveal == null or _chart == null:
		return
	for k in reveal.seen.size():
		if reveal.seen[k] == 1:
			_chart.set_pixel(k % reveal.size.x, k / reveal.size.x, chart_color(reveal.cell_center(k)))
	_chart_tex.update(_chart)

func _build_art() -> void:
	# Behind it all, black out past the hull as far as the camera can see: the space round a
	# derelict's insides is darker than its darkest deck
	var backdrop := Node2D.new()
	backdrop.name = "Backdrop"
	backdrop.z_index = -2
	backdrop.draw.connect(func() -> void:
		backdrop.draw_rect(Rect2(Vector2.ZERO, Vector2(size_cells()) * TILE).grow(FRAME), Color.BLACK))
	add_child(backdrop)
	_art = Node2D.new()
	_art.name = "Art"
	_art.z_index = -1
	reveal = SonarReveal.new(Vector2(size_cells()) * TILE)
	_lamp_material = ShaderMaterial.new()
	_lamp_material.shader = preload("res://entities/interior/InteriorLamp.gdshader")
	_lamp_material.set_shader_parameter("ambient", AMBIENT)
	_lamp_material.set_shader_parameter("lamp_radius", GLOW_RADIUS)
	_lamp_material.set_shader_parameter("lamp_strength", GLOW_STRENGTH)
	_lamp_material.set_shader_parameter("reveal_fade", REVEAL_FADE)
	_lamp_material.set_shader_parameter("reveal_size", Vector2(reveal.size) * SonarReveal.CELL)
	_lamp_material.set_shader_parameter("lamp_pos", Vector2(-1.0e6, -1.0e6))
	_art.material = _lamp_material
	_art.draw.connect(_draw_art)
	_wall_material = _lamp_material.duplicate() as ShaderMaterial
	_wall_material.set_shader_parameter("use_reveal", false)
	_wall_art = Node2D.new()
	_wall_art.name = "WallArt"
	_wall_art.z_index = -1
	_wall_art.material = _wall_material
	_wall_art.draw.connect(_draw_walls)
	_chart = Image.create_empty(reveal.size.x, reveal.size.y, false, Image.FORMAT_RGBA8)
	_chart.fill(Color(0, 0, 0, 0))
	_chart_tex = ImageTexture.create_from_image(_chart)
	add_child(_art)
	add_child(_wall_art)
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
	# The console: a desk against the bulkhead, its screen drawn lit (_draw_console_screen)
	for cell in cells_of(CONSOLE):
		var r := cell_rect(cell)
		var desk := Rect2(r.position + Vector2(5, 3), Vector2(TILE - 8, TILE - 6))
		_art.draw_rect(desk, Colors.HULL_MID)
		_art.draw_rect(desk, Colors.HULL_LIGHT, false, 1.0)
		_art.draw_line(desk.position + Vector2(2, desk.size.y - 4), desk.end - Vector2(2, 4), Colors.HULL_DARK, 1.0)

## The bulkheads, grates and lock housings, and the walls' faces onto the deck: drawn through
## _wall_material, so a ring never lights them.
func _draw_walls() -> void:
	var dims := size_cells()
	for y in dims.y:
		for x in dims.x:
			var cell := Vector2i(x, y)
			var c := cell_char(cell)
			var r := cell_rect(cell)
			if c == GRATE:
				_draw_grate(r)
			elif LOCKS.contains(c):
				_wall_art.draw_rect(r, Colors.HULL_MID)
			elif c == WALL and _touches_open(cell):
				_wall_art.draw_rect(r, Colors.HULL_MID)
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
					_wall_art.draw_line(a, b, Colors.HULL_LIGHT, 2.0)

## The console's screen, on the last of the aux power, with a slow cursor. Over the art and
## under the ship.
func _build_console_fx() -> void:
	if cells_of(CONSOLE).is_empty():
		return
	_console_fx = Node2D.new()
	_console_fx.name = "ConsoleScreen"
	_console_fx.draw.connect(_draw_console_screen)
	add_child(_console_fx)

func _draw_console_screen() -> void:
	for cell in cells_of(CONSOLE):
		var r := cell_rect(cell)
		var screen := Rect2(r.position + Vector2(8, 6), Vector2(TILE - 14, TILE - 16))
		var glow := 0.75 + 0.25 * sin(_console_t * TAU * 0.4)
		_console_fx.draw_rect(screen.grow(2.0), Color(Colors.PRIMARY, 0.12 * glow))
		_console_fx.draw_rect(screen, Color(Colors.PRIMARY_DIM, 0.9))
		_console_fx.draw_rect(screen, Color(Colors.PRIMARY, glow), false, 1.0)
		for k in 2:
			var y := screen.position.y + 2.5 + k * 2.5
			_console_fx.draw_line(Vector2(screen.position.x + 2, y), Vector2(screen.end.x - 3 - k * 3, y), Color(Colors.PRIMARY, 0.7 * glow), 1.0)
		if fmod(_console_t, 1.0) < 0.55:
			var c := Vector2(screen.position.x + 2, screen.end.y - 2.5)
			_console_fx.draw_rect(Rect2(c, Vector2(2, 1.5)), Colors.CREAM)

func _touches_open(cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var near := cell + Vector2i(dx, dy)
			if is_open(near) or cell_char(near) == GRATE:
				return true
	return false

## A grate cell: the dark behind it, a frame, and hatched bars across it (on the walls' art).
func _draw_grate(r: Rect2) -> void:
	_wall_art.draw_rect(r, Colors.SPACE)
	_wall_art.draw_rect(r.grow(-1.0), Colors.HULL_MID, false, 2.0)
	var bars := 4
	for k in bars:
		var x := r.position.x + (k + 0.5) * r.size.x / bars
		_wall_art.draw_line(Vector2(x, r.position.y + 2.0), Vector2(x, r.end.y - 2.0), Colors.HULL_LIGHT, 1.5)
	# The hatch across them
	for k in 3:
		var y := r.position.y + (k + 0.5) * r.size.y / 3.0
		_wall_art.draw_line(Vector2(r.position.x + 2.0, y + 3.0), Vector2(r.end.x - 2.0, y - 3.0), Color(Colors.HULL_LIGHT, 0.6), 1.0)
