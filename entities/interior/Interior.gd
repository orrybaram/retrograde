extends Node2D
class_name Interior

signal left_through_breach

const TILE := 40.0
const WALL := "#"
const DECK := "."
const BREACH := "B"
const START := "S"
const VOID := " "
const CONSOLE := "C"
const GRATE := "g"
const DOORS := "123456789"
const LOCKS := "abcdef"
const EXIT_ARM_DISTANCE := 120.0
const CONSOLE_REACH := 60.0
const CONSOLE_STILL := 30.0
const INTERIOR_LAYER := FlyingState.INTERIOR_LAYER
const LIP_LAYER := FlyingState.LIP_LAYER
const CARGO := "="
const LIP_DEPTH := 4.0
const FRAME := 12000.0
static var OUTSIDE := SonarMaterial.make(INF, 1.0, false)
const AMBIENT := 0.20
const GLOW_RADIUS := 178.0
const GLOW_STRENGTH := 0.55
const MAX_LIGHTS := 12
const CARGO_GLOW := 0.1
const CARGO_FLOOR := Color(0.141, 0.129, 0.102)
const DECK_FILL := Color(0.196, 0.184, 0.149)
const DECK_LINE := Color(0.239, 0.224, 0.180)
const DECK_TREAD := Color(0.129, 0.122, 0.098)
const PAINTS: Array[Color] = [
	Color(0.318, 0.220, 0.157),
	Color(0.243, 0.188, 0.157),
	Color(0.290, 0.259, 0.220),
	Color(0.267, 0.204, 0.157),
]
const WEIGHTS: Array[int] = [4, 5, 2, 2]
const PAINT_SEED := 7
const WALL_FILL := Color(0.361, 0.337, 0.278)
const WALL_EDGE := Color(0.761, 0.718, 0.588)
const CRATE_REACH := 26.0
const CREAK_GAP := Vector2(8.0, 20.0)

@export var layout: PackedStringArray = PackedStringArray()
@export var tile := TILE
@export var cargo: PackedStringArray = PackedStringArray()
@export var derelict_key := ""
@export var crew_door := 0

var ship: Node2D = null
var prompt := ""
var markers := {}
var walls: StaticBody2D = null
var grates: StaticBody2D = null
var doors := {}
var locks := {}
var _grid: Array[String] = []
var _spawn := Vector2.ZERO
var _exit_armed := false
var _left := false
var _art: Node2D = null
var _wall_art: Node2D = null
var _cargo_paint: Node2D = null
var _sweep_edges := PackedVector2Array()
var _sweep_dirty := true
var _stars := PackedVector2Array()
var _terminal: DerelictTerminal = null
var _answering := 0
var _console_t := 0.0
var _console_fx: Node2D = null
var _lamp: ShaderMaterial = null
var _cargo := {}
var lip: StaticBody2D = null
var shaft_lights := {}
var _emergency: Array[EmergencyLight] = []
var _creak_rng := RandomNumberGenerator.new()
var _creak_in := 0.0
var _creak_next := -1

func _init() -> void:
	add_to_group(SonarSurface.REALM_GROUP)

func _ready() -> void:
	add_to_group("interiors")
	_grid.assign(Array(layout))
	_find_markers()
	_build_art()
	_build_walls()
	_build_pieces()
	_hook_scene_pieces()
	_build_cargo()
	_build_holds()
	_build_console_fx()

func _physics_process(_dt: float) -> void:
	if not _has_ship() or _left:
		return
	var at := ship_position()
	if not _exit_armed and at.distance_to(_spawn) > EXIT_ARM_DISTANCE:
		_exit_armed = true
	if _exit_armed and (cell_char(cell_of(at)) == BREACH or load_at_breach()):
		_left = true
		prompt = ""
		left_through_breach.emit()
		return
	if can_open_terminal():
		prompt = EventBus.key_prompt("action", Loc.t(&"PROMPT_TERMINAL"))
	elif credit_crate_at_hand():
		prompt = EventBus.key_prompt("action", Loc.t(&"PROMPT_OPEN"))
	else:
		prompt = _ship_prompt()

func _ship_prompt() -> String:
	return str(ship.call("aboard_prompt")) if ship.has_method("aboard_prompt") else ""

func _process(dt: float) -> void:
	_console_t += dt
	if _console_fx:
		_console_fx.queue_redraw()
	_light_lamps()
	_creak(dt)
	if _answering > 0:
		_raise_computer()
	_lamp.set_shader_parameter("lamp_pos", ship.global_position if _has_ship() else Vector2(-1.0e6, -1.0e6))

func _creak(dt: float) -> void:
	if not _has_ship() or _left:
		return
	if _creak_in <= 0.0:
		_creak_in = _creak_rng.randf_range(CREAK_GAP.x, CREAK_GAP.y)
		return
	_creak_in -= dt
	if _creak_in > 0.0:
		return
	if _creak_next < 0:
		_creak_next = _creak_rng.randi_range(0, 3)
	match _creak_next:
		0: Sfx.play(&"creak_groan")
		1: Sfx.play(&"creak_ticks")
		2: Sfx.play(&"creak_strain")
		_: Sfx.play(&"creak_pop")
	_creak_next = (_creak_next + 1) % 4

func _unhandled_input(event: InputEvent) -> void:
	if (event.is_action_pressed(&"action") or event.is_action_pressed(&"menu_accept")) and not event.is_echo() and can_open_terminal():
		if open_terminal():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"action") and not event.is_echo():
		var crate := credit_crate_at_hand()
		if crate and open_credit_crate(crate):
			if ship.has_method("swallow_action"):
				ship.call("swallow_action")
			get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if is_terminal_open():
		_terminal.close()


func at_console() -> bool:
	if not _has_ship() or _left or cells_of(CONSOLE).is_empty():
		return false
	return ship_position().distance_to(console_position()) <= CONSOLE_REACH \
			and ship_velocity().length() <= CONSOLE_STILL

func ship_position() -> Vector2:
	return to_local(ship.global_position) if _has_ship() else _spawn

func ship_velocity() -> Vector2:
	if not _has_ship():
		return Vector2.ZERO
	var v: Variant = ship.get("linear_velocity")
	return v if v is Vector2 else Vector2.ZERO

func _has_ship() -> bool:
	return ship != null and is_instance_valid(ship)

func can_open_terminal() -> bool:
	return at_console() and not is_terminal_open() and not FlyingState.ui_blocks_input(get_tree())

func computer_key() -> String:
	var d := BigDerelict.find_by_key(get_tree(), derelict_key) if is_inside_tree() else null
	return d.computer_key() if d else derelict_key

func open_terminal(l: GrateLock = null) -> bool:
	var t := _find_terminal()
	if t == null or t.visible or not _has_ship():
		return false
	var body := ship as RigidBody2D
	if body:
		body.linear_velocity = Vector2.ZERO
		body.angular_velocity = 0.0
	prompt = ""
	t.open(computer_key(), l)
	return true

func _raise_computer() -> void:
	var l := lock(_answering)
	if _left or l == null:
		_answering = 0
	elif _find_terminal() == null:
		_answering = 0
		l.unlock()
	elif not FlyingState.ui_blocks_input(get_tree()):
		_answering = 0
		open_terminal(l)

func is_terminal_open() -> bool:
	return _terminal != null and is_instance_valid(_terminal) and _terminal.visible

func _find_terminal() -> DerelictTerminal:
	if (_terminal == null or not is_instance_valid(_terminal)) and is_inside_tree():
		_terminal = get_tree().get_first_node_in_group("derelict_terminal") as DerelictTerminal
	return _terminal


func size_cells() -> Vector2i:
	var w := 0
	for row in _grid:
		w = maxi(w, row.length())
	return Vector2i(w, _grid.size())

func cell_char(cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= _grid.size() or cell.x < 0 or cell.x >= _grid[cell.y].length():
		return VOID
	return _grid[cell.y][cell.x]

func cell_of(local: Vector2) -> Vector2i:
	return Vector2i(floori(local.x / tile), floori(local.y / tile))

func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * tile, Vector2(tile, tile))

func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * tile

func cells_of(letter: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in _grid.size():
		for x in _grid[y].length():
			if _grid[y][x] == letter:
				out.append(Vector2i(x, y))
	return out

func is_open(cell: Vector2i) -> bool:
	var c := cell_char(cell)
	return c != WALL and c != VOID and c != GRATE and not LOCKS.contains(c)

func door(n: int) -> Door:
	return doors.get(n) as Door

func lock(n: int) -> GrateLock:
	return locks.get(n) as GrateLock

func is_door_open(n: int) -> bool:
	var d := door(n)
	return d != null and d.is_open()

func door_key(n: int) -> String:
	return "%s/door_%d" % [derelict_key, n]

func spawn_position() -> Vector2:
	return _spawn

func console_position() -> Vector2:
	var cells := cells_of(CONSOLE)
	return cell_center(cells[0]) if not cells.is_empty() else Vector2(size_cells()) * tile

func inward() -> Vector2:
	for cell in cells_of(BREACH):
		for side: Vector2i in [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]:
			if is_open(cell + side) and cell_char(cell + side) != BREACH:
				return Vector2(side)
	return Vector2.RIGHT

func depth() -> float:
	return depth_at(ship_position())

func depth_at(local: Vector2) -> float:
	var span := _spawn.distance_to(console_position())
	if span <= 0.0:
		return 0.0
	return clampf(1.0 - local.distance_to(console_position()) / span, 0.0, 1.0)

func load_at_breach() -> bool:
	if not _has_ship() or not ship.has_method("is_carrying") or not ship.call("is_carrying"):
		return false
	var f := ship.get("freight") as Freight
	if f == null or not is_instance_valid(f) or not f.is_inside_tree():
		return false
	var box := Freight.bounds(f.outline)
	var to_here := get_global_transform().affine_inverse() * f.get_global_transform()
	var corners := [box.position, box.position + Vector2(box.size.x, 0.0), box.end,
			box.position + Vector2(0.0, box.size.y)]
	var reach := Rect2(to_here * box.position, Vector2.ZERO)
	for c: Vector2 in corners:
		reach = reach.expand(to_here * c)
	reach = reach.grow(LIP_DEPTH + 2.0)
	for cell in cells_of(BREACH):
		if reach.intersects(cell_rect(cell)):
			return true
	return false

func is_exit_armed() -> bool:
	return _exit_armed

static func wall_rects(rows: PackedStringArray, letters := WALL) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var open := {}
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
	_spawn = Vector2.ZERO
	for c: Vector2i in starts:
		_spawn += cell_center(c) / starts.size()


func _build_walls() -> void:
	walls = StaticBody2D.new()
	walls.name = "Walls"
	walls.collision_layer = INTERIOR_LAYER
	walls.collision_mask = 0
	add_child(walls)
	_build_frame()
	var i := 0
	for r in wall_rects(layout):
		add_wall_piece(walls, Rect2(Vector2(r.position) * tile, Vector2(r.size) * tile), "Wall%d" % i)
		i += 1

func _build_frame() -> void:
	var box := Rect2(Vector2.ZERO, Vector2(size_cells()) * tile)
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
		add_wall_piece(grates, Rect2(Vector2(r.position) * tile, Vector2(r.size) * tile), "Grate%d" % i, SonarMaterial.GRATE)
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
	add_child(d)
	d.opened.connect(func() -> void: _sweep_dirty = true)
	d.collision = add_wall_piece(d, rect, "Leaf")
	d.material = _lamp
	doors[n] = d
	return d

func _build_lock(n: int, cell: Vector2i, d: Door) -> void:
	var l := GrateLock.new()
	l.name = "Lock%d" % n
	l.rect = cell_rect(cell)
	l.door = d
	l.lamp = _lamp
	l.collision_layer = INTERIOR_LAYER
	l.collision_mask = 0
	add_child(l)
	add_wall_piece(l, l.rect, "Plate", SonarMaterial.LOCK)
	l.glow = l.find_child("SonarGlow", true, false) as SonarGlow
	l.heard.connect(_on_lock_heard.bind(n))
	l.linked = n == crew_door
	l.answered.connect(func() -> void: _answering = n)
	locks[n] = l
	_build_shaft_lights(n, cell, l)

func _hook_scene_pieces() -> void:
	for l in _emergency:
		if l.door > 0:
			l.door_node = door(l.door)
	for child in get_children():
		if child is Conduit:
			var c := child as Conduit
			c.z_index = -1
			c.attach(locks.get(c.door) as GrateLock, _lamp, func(p: Vector2) -> bool:
				var ch := cell_char(cell_of(p))
				return ch == WALL or LOCKS.contains(ch))

func _build_shaft_lights(n: int, cell: Vector2i, l: GrateLock) -> void:
	var shaft := shaft_of(cell)
	if shaft.size() < 2:
		return
	var lights: Array[ShaftLight] = []
	for k in shaft.size():
		var s := ShaftLight.new()
		s.name = "ShaftLight%d_%d" % [n, k]
		s.position = cell_center(shaft[shaft.size() - 1 - k])
		s.lock = l
		add_child(s)
		lights.append(s)
	shaft_lights[n] = lights

func shaft_of(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {cell: true}
	var queue: Array[Vector2i] = [cell]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var near := c + side
			if seen.has(near) or cell_char(near) != GRATE:
				continue
			seen[near] = true
			out.append(near)
			queue.append(near)
	return out

func _cells_rect(cells: Array[Vector2i]) -> Rect2:
	var r := cell_rect(cells[0])
	for c in cells:
		r = r.merge(cell_rect(c))
	return r

func _on_lock_heard(n: int) -> void:
	var gs := GameState.of(self)
	if gs:
		gs.progress.mark(Progress.OPENED_DOORS, door_key(n))
	if n == crew_door and doors.has(n) and not (doors[n] as Door).opened.is_connected(_tell_the_crew):
		(doors[n] as Door).opened.connect(_tell_the_crew, CONNECT_ONE_SHOT)

func _tell_the_crew() -> void:
	var odd := get_tree().get_first_node_in_group(&"odd_return") if is_inside_tree() else null
	if odd and odd.has_method("left_door_opened"):
		odd.call("left_door_opened")

func _open_what_was_opened() -> void:
	var gs := GameState.of(self)
	if gs == null:
		return
	for n in doors:
		if gs.progress.holds(Progress.OPENED_DOORS, door_key(n)):
			(doors[n] as Door).open(false)
			if locks.has(n):
				(locks[n] as GrateLock).set_heard_quietly()


func add_cargo(cells: Array[Vector2i]) -> void:
	for c in cells:
		_cargo[c] = true
	_build_lip()
	if _art:
		_art.queue_redraw()
	if _wall_art:
		_wall_art.queue_redraw()
	if _cargo_paint:
		_cargo_paint.queue_redraw()

func add_cargo_area(origin: Vector2i, size: Vector2i, ship_only: Array[Vector2i] = []) -> void:
	var cells: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			if not ship_only.has(Vector2i(x, y)):
				cells.append(origin + Vector2i(x, y))
	add_cargo(cells)

func is_cargo(cell: Vector2i) -> bool:
	return _cargo.has(cell)

func lip_rects() -> Array[Rect2]:
	var runs := {}
	var sides: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	for c: Vector2i in _cargo:
		for k in sides.size():
			var near: Vector2i = c + sides[k]
			if is_cargo(near) or not is_open(near):
				continue
			var line := c.x if k < 2 else c.y
			var along := c.y if k < 2 else c.x
			var key := Vector2i(k, line)
			if not runs.has(key):
				runs[key] = []
			runs[key].append(along)
	var out: Array[Rect2] = []
	for key: Vector2i in runs:
		var at: Array = runs[key]
		at.sort()
		var start: int = at[0]
		for i in range(1, at.size() + 1):
			if i < at.size() and at[i] == at[i - 1] + 1:
				continue
			out.append(_lip_rect(sides[key.x], key.y, start, at[i - 1]))
			if i < at.size():
				start = at[i]
	return out

func _lip_rect(side: Vector2i, line: int, from: int, to: int) -> Rect2:
	var length := (to - from + 1) * tile
	match side:
		Vector2i.LEFT:
			return Rect2(Vector2(line * tile - LIP_DEPTH, from * tile), Vector2(LIP_DEPTH, length))
		Vector2i.RIGHT:
			return Rect2(Vector2((line + 1) * tile, from * tile), Vector2(LIP_DEPTH, length))
		Vector2i.UP:
			return Rect2(Vector2(from * tile, line * tile - LIP_DEPTH), Vector2(length, LIP_DEPTH))
	return Rect2(Vector2(from * tile, (line + 1) * tile), Vector2(length, LIP_DEPTH))

func _build_cargo() -> void:
	var cells: Array[Vector2i] = []
	for y in cargo.size():
		for x in cargo[y].length():
			if cargo[y][x] == CARGO:
				cells.append(Vector2i(x, y))
	if not cells.is_empty():
		add_cargo(cells)

func _build_lip() -> void:
	if lip == null:
		lip = StaticBody2D.new()
		lip.name = "Lip"
		lip.collision_layer = LIP_LAYER
		lip.collision_mask = 0
		add_child(lip)
	for child in lip.get_children():
		lip.remove_child(child)
		child.queue_free()
	var i := 0
	for r in lip_rects():
		var shape := RectangleShape2D.new()
		shape.size = r.size
		var cs := CollisionShape2D.new()
		cs.name = "Lip%d" % i
		cs.shape = shape
		cs.position = r.get_center()
		lip.add_child(cs)
		i += 1

func add_container(kind: HoldCrate.Kind, cells: Array[Vector2i], fixed := false) -> HoldCrate:
	var c := HoldCrate.make(kind, tile)
	c.lamp = _lamp
	c.fixed = fixed
	c.home_cell = cells[0]
	for cell in cells:
		c.home_cell = c.home_cell.min(cell)
	c.name = "Container"
	var r := _cells_rect(cells)
	c.position = r.get_center()
	if kind == HoldCrate.Kind.ARTIFACT:
		c.position += _clear_of_walls(Freight.bounds(c.outline), r, cells)
	elif r.size.y > r.size.x:
		c.rotation = PI / 2.0
	add_child(c, true)
	return c

func _clear_of_walls(box: Rect2, r: Rect2, cells: Array[Vector2i]) -> Vector2:
	var inside := r.grow(-HoldCrate.GAP * 0.5)
	box.position += r.get_center()
	var shift := Vector2.ZERO
	for axis in 2:
		var back := Vector2i.ZERO
		back[axis] = -1
		if box.position[axis] < inside.position[axis] and not _all_cargo_beside(cells, back):
			shift[axis] = inside.position[axis] - box.position[axis]
		elif box.end[axis] > inside.end[axis] and not _all_cargo_beside(cells, -back):
			shift[axis] = inside.end[axis] - box.end[axis]
	return shift

func _all_cargo_beside(cells: Array[Vector2i], side: Vector2i) -> bool:
	for cell in cells:
		var next := cell + side
		if not cells.has(next) and not is_cargo(next):
			return false
	return true

func place_containers(rows: PackedStringArray, origin := Vector2i.ZERO, artifact_out := false) -> Array[HoldCrate]:
	var cans := {}
	var order: Array[String] = []
	var out: Array[HoldCrate] = []
	for y in rows.size():
		for x in rows[y].length():
			var ch := rows[y][x]
			var cell := origin + Vector2i(x, y)
			if ch == "s" or ch == "c":
				out.append(add_container(HoldCrate.Kind.CREDIT if ch == "c" else HoldCrate.Kind.CRATE, [cell], _off_cargo([cell])))
			elif ch == "X" and artifact_out:
				continue
			elif ch >= "A" and ch <= "Z":
				if not cans.has(ch):
					cans[ch] = []
					order.append(ch)
				cans[ch].append(cell)
	for ch in order:
		var kind := HoldCrate.Kind.ARTIFACT if ch == "X" else HoldCrate.Kind.CAN
		var cells: Array[Vector2i] = []
		cells.assign(cans[ch])
		out.append(add_container(kind, cells, _off_cargo(cells)))
	return out

func _off_cargo(cells: Array[Vector2i]) -> bool:
	if _cargo.is_empty():
		return false
	for c in cells:
		if not is_cargo(c):
			return true
	return false

func _build_holds() -> void:
	var all := holds()
	if all.is_empty():
		return
	var cells: Array[Vector2i] = []
	for h in all:
		cells.append_array(h.cargo_cells())
	add_cargo(cells)
	var gs := GameState.of(self)
	var out := gs != null and gs.progress.holds(Progress.ARTIFACT_OUT, derelict_key)
	for h in all:
		place_containers(h.rows, h.origin, out)
	for c in containers():
		if gs and gs.progress.holds(Progress.CRATES_OUT, crate_key(c)):
			c.free()
	paint_fixed()
	for c in containers():
		if c.kind == HoldCrate.Kind.CREDIT and gs and gs.progress.holds(Progress.OPENED_CRATES, crate_key(c)):
			c.set_opened(true)

func paint_fixed() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PAINT_SEED
	var done: Array[HoldCrate] = []
	for c in get_tree().get_nodes_in_group(HoldCrate.FIXED_GROUP) if is_inside_tree() else []:
		var crate := c as HoldCrate
		if crate == null or crate.hold != self or crate.kind == HoldCrate.Kind.CREDIT or crate.kind == HoldCrate.Kind.ARTIFACT:
			continue
		var taken := {}
		for o in done:
			if _touching(o, crate):
				taken[o.paint] = true
		crate.set_paint(PAINTS[_pick_paint(rng, taken)])
		done.append(crate)

func _pick_paint(rng: RandomNumberGenerator, taken: Dictionary) -> int:
	var free: Array[int] = []
	for i in PAINTS.size():
		if not taken.has(PAINTS[i]):
			free.append(i)
	if free.is_empty():
		free.assign(range(PAINTS.size()))
	var total := 0
	for i in free:
		total += WEIGHTS[i]
	var roll := rng.randi_range(0, total - 1)
	for i in free:
		roll -= WEIGHTS[i]
		if roll < 0:
			return i
	return free[0]

static func _touching(a: HoldCrate, b: HoldCrate) -> bool:
	var meet := a.footprint().grow(6.0).intersection(b.footprint())
	return meet.size.x > 8.0 or meet.size.y > 8.0

func holds() -> Array[HoldLayout]:
	var out: Array[HoldLayout] = []
	for child in get_children():
		if child is HoldLayout:
			out.append(child)
	return out

func containers_in(hold: HoldLayout) -> Array[HoldCrate]:
	var out: Array[HoldCrate] = []
	for c in containers():
		if hold.has_cell(c.home_cell):
			out.append(c)
	return out


func crate_key(c: HoldCrate) -> String:
	return "%s/crate_%d_%d" % [derelict_key, c.home_cell.x, c.home_cell.y]

func credit_crate_at_hand() -> HoldCrate:
	if not _has_ship() or _left or ship_velocity().length() > CONSOLE_STILL:
		return null
	if ship.has_method("is_carrying") and ship.call("is_carrying"):
		return null
	if FlyingState.ui_blocks_input(get_tree()):
		return null
	var best: HoldCrate = null
	var best_d := CRATE_REACH
	for c in containers():
		if not c.can_open():
			continue
		var d := crate_distance(c, ship.global_position)
		if d <= best_d and is_square_beside(c, ship.global_position):
			best = c
			best_d = d
	return best

static func crate_distance(c: HoldCrate, global: Vector2) -> float:
	var local := c.to_local(global)
	var h := c.size * 0.5
	return (local - local.clamp(-h, h)).length()

static func is_square_beside(c: HoldCrate, global: Vector2) -> bool:
	var local := c.to_local(global)
	var h := c.size * 0.5
	return absf(local.x) <= h.x or absf(local.y) <= h.y

func open_credit_crate(c: HoldCrate) -> bool:
	if c == null or not c.can_open():
		return false
	c.paid = HoldCrate.roll_credits(RNG.rng)
	c.set_opened(true, true)
	c.punch()
	var gs := GameState.of(self)
	if gs:
		gs.stores += c.paid
		gs.progress.mark(Progress.OPENED_CRATES, crate_key(c))
		EventBus.credits_gained.emit(c.paid, c.get_global_transform_with_canvas().origin)
	var rm := get_tree().get_first_node_in_group("resource_manager") if is_inside_tree() else null
	if rm and _has_ship():
		rm.call("show_gain_indicator", c.paid, ship.global_position, Loc.t(&"COMMON_CR"), Colors.PRIMARY, "ST")
	return true

func containers() -> Array[HoldCrate]:
	var out: Array[HoldCrate] = []
	for child in get_children():
		if child is HoldCrate:
			out.append(child)
	return out


func sweep_edges() -> PackedVector2Array:
	if _sweep_dirty:
		_sweep_dirty = false
		_sweep_edges = PackedVector2Array()
		var dims := size_cells()
		for y in dims.y:
			for x in dims.x:
				var cell := Vector2i(x, y)
				if not _is_solid(cell):
					continue
				var mid := cell_center(cell)
				for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var near := cell + side
					if not is_open(near) or _is_solid(near):
						continue
					var face := mid + Vector2(side) * tile * 0.5
					var along := Vector2(side).orthogonal() * tile * 0.5
					_sweep_edges.append(global_position + face - along)
					_sweep_edges.append(global_position + face + along)
	return _sweep_edges

func _is_solid(cell: Vector2i) -> bool:
	var c := cell_char(cell)
	if c == WALL or c == GRATE or LOCKS.contains(c):
		return true
	return c != "" and DOORS.contains(c) and not is_door_open(DOORS.find(c) + 1)

func _build_art() -> void:
	_art = Node2D.new()
	_art.name = "Art"
	_art.z_index = -1
	_art.draw.connect(_draw_art)
	_wall_art = Node2D.new()
	_wall_art.name = "WallArt"
	_wall_art.z_index = -1
	_wall_art.draw.connect(_draw_walls)
	var backdrop := Node2D.new()
	backdrop.name = "Backdrop"
	backdrop.z_index = -2
	backdrop.draw.connect(func() -> void:
		backdrop.draw_rect(Rect2(Vector2.ZERO, Vector2(size_cells()) * tile).grow(FRAME), Color.BLACK))
	add_child(backdrop)
	_lamp = ShaderMaterial.new()
	_lamp.shader = preload("res://entities/interior/InteriorLamp.gdshader")
	_lamp.set_shader_parameter("ambient", AMBIENT)
	_lamp.set_shader_parameter("lamp_radius", GLOW_RADIUS)
	_lamp.set_shader_parameter("lamp_strength", GLOW_STRENGTH)
	_art.material = _lamp
	_wall_art.material = _lamp
	add_child(_art)
	_take_in_scene_pieces()
	add_child(_wall_art)
	_cargo_paint = Node2D.new()
	_cargo_paint.name = "CargoPaint"
	_cargo_paint.z_index = -1
	_cargo_paint.draw.connect(_draw_cargo_paint)
	add_child(_cargo_paint)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(derelict_key)
	for cell in cells_of(BREACH):
		for k in 3:
			_stars.append(cell_rect(cell).position + Vector2(rng.randf_range(3, tile - 3), rng.randf_range(3, tile - 3)))

func _take_in_scene_pieces() -> void:
	for child in get_children():
		if child is InteriorDressing:
			child.z_index = -1
			child.material = _lamp
			move_child(child, -1)
		elif child is EmergencyLight:
			_emergency.append(child)
	if _emergency.size() > MAX_LIGHTS:
		push_warning("Interior: only the first %d emergency lights are drawn" % MAX_LIGHTS)
	_light_lamps()

func _light_lamps() -> void:
	var lights := PackedVector4Array()
	var colors := PackedVector3Array()
	lights.resize(MAX_LIGHTS)
	colors.resize(MAX_LIGHTS)
	var k := 0
	for l in _emergency:
		if k >= MAX_LIGHTS:
			break
		lights[k] = Vector4(l.global_position.x, l.global_position.y, l.radius, l.strength * l.brightness())
		var c := l.current_color()
		colors[k] = Vector3(c.r, c.g, c.b)
		k += 1
	for n in locks:
		if k >= MAX_LIGHTS:
			break
		var lock := locks[n] as GrateLock
		var bc := lock.beacon_color()
		lights[k] = lock.beacon_light()
		colors[k] = Vector3(bc.r, bc.g, bc.b)
		k += 1
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group(ArtifactJam.GROUP):
			if k < MAX_LIGHTS and n is HoldCrate and (n as HoldCrate).glow_light() != Vector4.ZERO:
				lights[k] = (n as HoldCrate).glow_light()
				colors[k] = Vector3(HoldCrate.GLOW.r, HoldCrate.GLOW.g, HoldCrate.GLOW.b)
				k += 1
	_lamp.set_shader_parameter("lights", lights)
	_lamp.set_shader_parameter("light_colors", colors)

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
				if is_cargo(cell):
					_draw_cargo_cell(cell, r)
				else:
					_draw_deck_cell(r)
	for p in _stars:
		_art.draw_circle(p, 0.8, Colors.CREAM_SOFT)
	var breach := cells_of(BREACH)
	if not breach.is_empty():
		var top := cell_rect(breach[0])
		var bottom := cell_rect(breach[breach.size() - 1])
		var into := inward()
		var across := into.orthogonal() * 7.0
		var mid := (top.get_center() + bottom.get_center()) * 0.5 + into * tile
		for i in 2:
			var tip := mid + into * (6.0 - i * 9.0)
			_art.draw_polyline(PackedVector2Array([tip + into * 5.0 - across, tip, tip + into * 5.0 + across]),
				Color(Colors.MUSTARD, 0.8 - i * 0.3), 2.0)
	for cell in cells_of(CONSOLE):
		var r := cell_rect(cell)
		var desk := Rect2(r.position + Vector2(5, 3), Vector2(tile - 8, tile - 6))
		_art.draw_rect(desk, Colors.HULL_MID)
		_art.draw_rect(desk, Colors.HULL_LIGHT, false, 1.0)
		_art.draw_line(desk.position + Vector2(2, desk.size.y - 4), desk.end - Vector2(2, 4), Colors.HULL_DARK, 1.0)

func _draw_walls() -> void:
	_draw_lip()
	var dims := size_cells()
	for y in dims.y:
		for x in dims.x:
			var cell := Vector2i(x, y)
			var c := cell_char(cell)
			var r := cell_rect(cell)
			if c == GRATE:
				_draw_grate(r)
			elif LOCKS.contains(c):
				_wall_art.draw_rect(r, WALL_FILL)
			elif c == WALL and _touches_open(cell):
				_wall_art.draw_rect(r, WALL_FILL)
	for y in dims.y:
		for x in dims.x:
			var cell := Vector2i(x, y)
			if cell_char(cell) != WALL:
				continue
			var r := cell_rect(cell)
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if is_open(cell + side):
					var a := r.get_center() + Vector2(side) * tile * 0.5 + Vector2(side).orthogonal() * tile * 0.5
					var b := r.get_center() + Vector2(side) * tile * 0.5 - Vector2(side).orthogonal() * tile * 0.5
					_wall_art.draw_line(a, b, WALL_EDGE, 2.0)

func _draw_deck_cell(r: Rect2) -> void:
	_art.draw_rect(r, DECK_FILL)
	_art.draw_rect(r.grow(-1.5), DECK_LINE, false, 1.0)
	var step := r.size / 3.0
	for i in 3:
		for j in 3:
			var c := r.position + Vector2((i + 0.5) * step.x + (j % 2) * 3.0 - 1.5, (j + 0.5) * step.y)
			_art.draw_line(c + Vector2(-3, 2), c + Vector2(3, -2), DECK_TREAD, 1.5)

func _draw_cargo_cell(cell: Vector2i, r: Rect2) -> void:
	_art.draw_rect(r, CARGO_FLOOR)
	_art.draw_rect(r.grow(-3.0), CARGO_FLOOR.darkened(0.12))
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if is_cargo(cell + side):
			continue
		var inset := r.grow(-3.5)
		var mid := inset.get_center() + Vector2(side) * inset.size * 0.5
		var along := Vector2(side).orthogonal() * inset.size * 0.5
		_art.draw_line(mid - along, mid + along, Color(Colors.MUSTARD, 0.55), 1.5)

func _draw_cargo_paint() -> void:
	var c := Color(Colors.MUSTARD, CARGO_GLOW)
	for cell: Vector2i in _cargo:
		var inset := cell_rect(cell).grow(-3.5)
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if is_cargo(cell + side) or not is_open(cell + side):
				continue
			var mid := inset.get_center() + Vector2(side) * inset.size * 0.5
			var along := Vector2(side).orthogonal() * inset.size * 0.5
			_cargo_paint.draw_line(mid - along, mid + along, c, 1.5)
			for k in 3:
				var at := mid - along + along * (0.5 + k) * 2.0 / 3.0
				_cargo_paint.draw_line(at, at - Vector2(side) * 4.0, c, 1.0)

func _draw_lip() -> void:
	for r in lip_rects():
		_wall_art.draw_rect(r, Colors.HULL_MID)
		var top := r.size.x > r.size.y
		var a := r.position
		var b := Vector2(r.end.x, r.position.y) if top else Vector2(r.position.x, r.end.y)
		_wall_art.draw_line(a, b, Colors.HULL_LIGHT, 1.0)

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
		var screen := Rect2(r.position + Vector2(8, 6), Vector2(tile - 14, tile - 16))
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

func _draw_grate(r: Rect2) -> void:
	_wall_art.draw_rect(r, Colors.SPACE)
	_wall_art.draw_rect(r.grow(-1.0), Colors.HULL_MID, false, 2.0)
	var bars := 4
	for k in bars:
		var x := r.position.x + (k + 0.5) * r.size.x / bars
		_wall_art.draw_line(Vector2(x, r.position.y + 2.0), Vector2(x, r.end.y - 2.0), Colors.HULL_LIGHT, 1.5)
	for k in 3:
		var y := r.position.y + (k + 0.5) * r.size.y / 3.0
		_wall_art.draw_line(Vector2(r.position.x + 2.0, y + 3.0), Vector2(r.end.x - 2.0, y - 3.0), Color(Colors.HULL_LIGHT, 0.6), 1.0)
