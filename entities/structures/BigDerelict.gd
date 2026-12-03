extends RigidBody2D
class_name BigDerelict

## A big dead ship out past Rook: a long hull, far bigger than any of SRV-7's modules, with a
## breach torn in its flank. It is what answers SRV-7's dish (CommDish.ping, group
## `dish_listeners`): once the core has started it is `heard`, and pings on the minimap's
## rim (BigDerelictMinimapTarget) until it has been boarded. Its hull is on the scope the
## whole time as a solid echo at its own size (BigDerelictHullMinimapTarget), so nothing
## flies into it blind.
##
## Its hull is a PLATE outline (SonarSurface on the hull's collision): it shapes a Sweep
## ring like the station does. The breach is a gap in that outline.
##
## Rides Veld's system on the line out through Rook (`geosync_with`, as a Gate holds its
## moon): always on Rook's far side from Veld, a short flight from SRV-7's orbit. Like every
## orbiting body it is frozen and only moves when the day turns (OrbitalMotion).
##
## Boarding: the `Breach` Area2D (breach_area()) sits in the gap, inert until
## `arm_breach()`, which happens once the core has started (the dish has pinged it, or a
## load of a game past that), or on the prologue's DAY_3, when it is Sweep's unknown signal the
## Foreman sends the pilot to (heard_on, OddReturn); then a ship flying into it emits `breach_entered`, and the
## InteriorHost loads `interior_scene` and flies the ship in (BoardedState); it comes back
## out at breach_park(). The host marks Progress.BOARDED_DERELICTS with `key` (mark_boarded()),
## and the derelict's computer, once read, marks Progress.READ_COMPUTERS with
## `computer_key()` (HaulerWreck listens for that one).

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")

## The first derelict's key, for both its boarding and its computer.
const FIRST := "derelict_01"

## The ship flew into the armed breach (arm_breach). InteriorHost boards on it.
signal breach_entered(ship: Node2D)

## How far out past the breach's mouth a ship comes back out to (breach_park), and where a
## save made aboard puts it.
const PARK_OUT := 24.0

@export var key := FIRST
## The inside, loaded while boarded (InteriorHost): an Interior scene.
@export_file("*.tscn") var interior_scene := "res://scenes/interiors/Derelict01.tscn"
@export var orbital_distance: float = 29000.0
## The sibling body whose orbit this one holds the line on (Rook).
@export var geosync_with: NodePath
## Turned on the spot, degrees.
@export var heading_degrees := -18.0

## The hull, bow to +X, in local px: about 1520 x 500. The notch on the -Y flank between
## x = -150 and -30 is the breach.
const HULL := [
	Vector2(-720, -150), Vector2(-640, -210), Vector2(-380, -210), Vector2(-340, -250),
	Vector2(-150, -250), Vector2(-150, -210),
	# The breach: torn in from the flank
	Vector2(-138, -196), Vector2(-120, -150), Vector2(-90, -132), Vector2(-58, -140),
	Vector2(-38, -178), Vector2(-30, -210),
	Vector2(-30, -250), Vector2(120, -250), Vector2(160, -210), Vector2(260, -210),
	Vector2(420, -170), Vector2(600, -110), Vector2(730, -40), Vector2(760, 0),
	Vector2(730, 40), Vector2(600, 110), Vector2(420, 170), Vector2(260, 210),
	Vector2(-300, 210), Vector2(-340, 250), Vector2(-560, 250), Vector2(-600, 210),
	Vector2(-640, 210), Vector2(-720, 150), Vector2(-760, 90), Vector2(-760, -90),
]
## Where the breach is, local: its mouth on the flank, and the rect the Breach area covers.
const BREACH_MOUTH := Vector2(-90, -300)
const BREACH_RECT := Rect2(-130, -205, 90, 60)
## Frames across the hull (x positions) and the plating seams along it (y).
const RIBS := [-620.0, -500.0, -380.0, -260.0, 40.0, 160.0, 280.0, 400.0, 520.0]
const SEAMS := [-120.0, 0.0, 120.0]
## The bridge block raised on the spine, the engine bells at the stern, and the dead
## running lights down each flank.
const BRIDGE := [Vector2(160, -60), Vector2(340, -60), Vector2(400, 0), Vector2(340, 60), Vector2(160, 60)]
const ENGINES := [
	[Vector2(-760, -80), Vector2(-800, -96), Vector2(-800, -24), Vector2(-760, -40)],
	[Vector2(-760, 40), Vector2(-800, 24), Vector2(-800, 96), Vector2(-760, 80)],
]

var parent_planet: Planet = null
## SRV-7's dish has reached it: it pings on the minimap until it has been boarded.
var heard := false
var _orbital_motion = null
var _breach: Area2D = null
var _minimap_target: BigDerelictMinimapTarget = null
var _hull_target: BigDerelictHullMinimapTarget = null

func _ready() -> void:
	add_to_group("big_derelicts")
	add_to_group("dish_listeners")
	mass = 1000000.0
	gravity_scale = 0.0
	lock_rotation = true
	rotation = deg_to_rad(heading_degrees)
	z_index = 1
	_build_hull()
	_build_breach()
	var parent := get_parent()
	if parent is Planet:
		parent_planet = parent as Planet
		_setup_orbital_motion(parent_planet)
	EventBus.planets_restored.connect(restore_heard)
	EventBus.progress_marked.connect(_on_progress_marked)
	EventBus.prologue_stage_changed.connect(func(_s: int) -> void: restore_heard())
	queue_redraw()
	_register_with_minimap.call_deferred()

func _build_hull() -> void:
	var hull := CollisionPolygon2D.new()
	hull.name = "Hull"
	hull.polygon = PackedVector2Array(HULL)
	add_child(hull)
	SonarSurface.attach(self, hull, SonarSurface.Preset.PLATE)

func _build_breach() -> void:
	_breach = Area2D.new()
	_breach.name = "Breach"
	_breach.position = BREACH_RECT.get_center()
	_breach.monitoring = false
	_breach.monitorable = false
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = BREACH_RECT.size
	shape.shape = rect
	_breach.add_child(shape)
	add_child(_breach)
	_breach.body_entered.connect(_on_breach_body_entered)

func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.new()
	_orbital_motion.auto_initialize = false
	_orbital_motion.orbital_distance = orbital_distance
	_orbital_motion.position_mode = OrbitalMotionClass.PositionMode.LOCAL
	add_child(_orbital_motion)
	_orbital_motion.initialize(body)
	_lock_to_geosync.call_deferred()

## Run the followed body's orbit, as a geosync Gate does (Gate._lock_to_geosync), with its
## eccentricity too, so the gap to it stays nearly the same all lap.
func _lock_to_geosync() -> void:
	if geosync_with.is_empty() or _orbital_motion == null:
		return
	var body := get_node_or_null(geosync_with)
	var source = body.get("_orbital_motion") if body else null
	if source == null:
		push_warning("BigDerelict %s: geosync_with has no orbit to follow (%s)" % [name, geosync_with])
		return
	_orbital_motion.angle_source = source
	_orbital_motion.eccentricity = source.eccentricity
	_orbital_motion.place_for_day(Calendar.day)

func _register_with_minimap() -> void:
	var minimap := Minimap.get_instance(get_tree())
	if minimap:
		_hull_target = BigDerelictHullMinimapTarget.new(self)
		minimap.register_target(_hull_target)
		_minimap_target = BigDerelictMinimapTarget.new(self)
		minimap.register_target(_minimap_target)

func _exit_tree() -> void:
	var minimap := Minimap.get_instance(get_tree())
	for target: MinimapTarget in [_hull_target, _minimap_target]:
		if target and minimap:
			minimap.unregister_target(target)
	_hull_target = null
	_minimap_target = null

## The first big derelict in `tree`, or null.
static func find(tree: SceneTree) -> BigDerelict:
	return tree.get_first_node_in_group("big_derelicts") as BigDerelict

## The big derelict boarded under `derelict_key`, or null.
static func find_by_key(tree: SceneTree, derelict_key: String) -> BigDerelict:
	for node in tree.get_nodes_in_group("big_derelicts"):
		var d := node as BigDerelict
		if d and d.key == derelict_key:
			return d
	return null

# --- The dish ------------------------------------------------------------------

## SRV-7's dish ping has reached it (CommDish.ping). The breach opens with it.
func on_dish_ping() -> void:
	heard = true
	arm_breach()

## A load, a new game or the story's stage moving on: the dish has already pinged if the
## core is running (a load skips the wake, so no ping will come to set it). Not in the
## prologue's first days: SRV-7 runs then, but nothing has heard the derelict yet. On DAY_3
## it is Sweep's unknown signal: heard, pinned and open with no cold start (heard_on). The
## breach is open exactly while it is heard.
func restore_heard() -> void:
	var gs := _game_state()
	heard = gs != null and heard_on(gs.progress)
	arm_breach(heard)

## Whether a game at `progress` has heard the derelict: SRV-7's core running after the
## prologue (the dish answered), or the prologue's DAY_3 once Sweep's unknown signal is up
## (Progress.SIGNAL_FOUND), or any time
## after the storm hit (Progress.STORM_HIT): the pilot has been inside, and the wreck the
## storm leaves (StormAftermath) has a dead core, so its breach must not close on them
## until the cold start. The computer is still to be read then.
static func heard_on(progress: Progress) -> bool:
	if progress.flagged(Progress.STORM_HIT) \
			or (progress.stage() == Progress.Stage.DAY_3 and progress.flagged(Progress.SIGNAL_FOUND)):
		return true
	return progress.flagged(Progress.CORE_STARTED) and not progress.in_prologue()

## The core started (however it did: the cold start, the dev panel, a scenario skipping
## the opening): the breach is open from then on, whether or not the ping got here yet.
## The prologue's running core (GameState.make_station_intact) opens nothing.
func _on_progress_marked(kind: String, _key: String) -> void:
	var gs := _game_state()
	if kind == Progress.CORE_STARTED and not (gs and gs.progress.in_prologue()):
		arm_breach()

# --- Boarding (the seam for the interior) --------------------------------------

## The key its computer is read under (Progress.READ_COMPUTERS).
func computer_key() -> String:
	return key

func is_boarded() -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.holds(Progress.BOARDED_DERELICTS, key)

## Records the boarding. Returns true when this call is what marked it.
func mark_boarded() -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.mark(Progress.BOARDED_DERELICTS, key)

func is_computer_read() -> bool:
	var gs := _game_state()
	return gs != null and gs.progress.holds(Progress.READ_COMPUTERS, computer_key())

## The Area2D in the breach: a ship flying into it boards, once armed.
func breach_area() -> Area2D:
	return _breach

## The breach's mouth in global space: where a ship lines up to fly in, and where it is
## put back on the way out.
func breach_position() -> Vector2:
	return to_global(BREACH_MOUTH)

## Straight out of the breach, global: the way a ship faces leaving it.
func breach_outward() -> Vector2:
	return Vector2.UP.rotated(global_rotation)

## Where a ship comes out of the breach, global: PARK_OUT past the mouth, nose pointed
## straight out (breach_outward). A save made aboard puts the ship here.
func breach_park() -> Transform2D:
	var out := breach_outward()
	return Transform2D(out.angle(), breach_position() + out * PARK_OUT)

## Whether the breach is open: a ship flying into it boards.
func is_breach_armed() -> bool:
	return _breach != null and _breach.monitoring

## Turns the breach on: from now a ship flying into it emits breach_entered.
func arm_breach(on := true) -> void:
	if _breach:
		_breach.set_deferred("monitoring", on)

func _on_breach_body_entered(body: Node2D) -> void:
	if body.is_in_group("ship"):
		breach_entered.emit(body)

func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null

# --- Looks ---------------------------------------------------------------------

func _draw() -> void:
	var hull := PackedVector2Array(HULL)
	for engine in ENGINES:
		var e := PackedVector2Array(engine)
		draw_colored_polygon(e, Colors.HULL_MID)
		draw_polyline(e + PackedVector2Array([e[0]]), Colors.HULL_LIGHT, 1.0)
	# Behind the breach, the dark inside it was torn open onto
	var inside := PackedVector2Array([
		Vector2(-150, -212), Vector2(-150, -196), Vector2(-120, -140), Vector2(-90, -120),
		Vector2(-52, -130), Vector2(-28, -178), Vector2(-30, -212),
	])
	draw_colored_polygon(inside, Colors.SPACE.lerp(Colors.HULL_DARK, 0.45))
	# A deck torn through, and what is left of a bulkhead, just inside
	draw_line(Vector2(-140, -176), Vector2(-40, -168), Color(Colors.HULL_MID, 0.8), 2.0)
	draw_line(Vector2(-96, -168), Vector2(-92, -128), Color(Colors.HULL_MID, 0.6), 2.0)
	draw_colored_polygon(hull, Colors.HULL_DARK)
	_draw_frames(hull)
	var bridge := PackedVector2Array(BRIDGE)
	draw_colored_polygon(bridge, Colors.HULL_MID)
	draw_polyline(bridge + PackedVector2Array([bridge[0]]), Colors.HULL_LIGHT, 1.0, true)
	for i in 4:
		draw_rect(Rect2(200 + i * 36, -10, 20, 8), Color(Colors.HULL_LIGHT, 0.3))
	# Dead running lights down each flank
	for x in range(-560, 560, 80):
		if x < -160 or x > -20:
			draw_circle(Vector2(x, -196), 2.5, Color(Colors.HULL_LIGHT, 0.35))
		draw_circle(Vector2(x, 196), 2.5, Color(Colors.HULL_LIGHT, 0.35))
	draw_polyline(hull + PackedVector2Array([hull[0]]), Colors.HULL_LIGHT, 1.5, true)
	_draw_breach_marks()

## Ribs across and seams along the hull, kept inside its outline.
func _draw_frames(hull: PackedVector2Array) -> void:
	for x: float in RIBS:
		var a := Vector2(x, -240)
		var b := Vector2(x, 240)
		var cut := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), hull)
		for seg in cut:
			_draw_inset(seg, 6.0, Colors.HULL_MID, 2.0)
	for y: float in SEAMS:
		var cut := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(-780, y), Vector2(780, y)]), hull)
		for seg in cut:
			_draw_inset(seg, 10.0, Color(Colors.HULL_MID, 0.7), 1.0)

## A clipped line, drawn `inset` px short of the outline at each end.
func _draw_inset(seg: PackedVector2Array, inset: float, color: Color, width: float) -> void:
	if seg.size() < 2:
		return
	var a := seg[0]
	var b := seg[seg.size() - 1]
	if a.distance_to(b) <= inset * 2.0:
		return
	var d := (b - a).normalized() * inset
	draw_line(a + d, b - d, color, width)

## The breach is marked: hazard dashes either side of the mouth and a faint chevron in.
func _draw_breach_marks() -> void:
	var mark := Colors.MUSTARD_FADED
	for side: float in [-1.0, 1.0]:
		var x0: float = -90.0 + side * 80.0
		for i in 3:
			var x := x0 + side * i * 14.0
			draw_line(Vector2(x, -232), Vector2(x - side * 8.0, -218), mark, 3.0)
	for i in 2:
		var y := -262.0 - i * 14.0
		draw_polyline(PackedVector2Array([Vector2(-106, y), Vector2(-90, y + 10), Vector2(-74, y)]), Color(Colors.MUSTARD, 0.7 - i * 0.25), 2.0)
