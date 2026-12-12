extends RigidBody2D
class_name BigDerelict

## A big dead ship out past Rook: MV TALLOW, a long-haul cargo carrier far bigger than any of
## SRV-7's modules (its looks are TallowArt). The way in, its breach, is the middle hold's cargo
## doors, hanging open underneath. It is what answers SRV-7's dish (CommDish.ping, group
## `dish_listeners`): once the core has started it is `heard`, and pings on the minimap's
## rim (BigDerelictMinimapTarget) until it has been boarded. Its hull is on the scope the
## whole time as a solid echo at its own size (BigDerelictHullMinimapTarget), so nothing
## flies into it blind. Its solar panels are only drawn: not solid, not on the scope.
##
## Its hull is a PLATE outline (SonarSurface on the hull's collision): it shapes a Sweep
## ring like the station does. The breach is a gap in that outline. A few containers drift
## beside it (TallowArt.FLOTSAM), one of them empty, so it reads as already picked over: each
## is a plate of its own, held still with the hull.
##
## Rides Veld's system on the line out through Rook (`geosync_with`, as a Gate holds its
## moon): always on Rook's far side from Veld, a short flight from SRV-7's orbit. Like every
## orbiting body it is frozen and only moves when the day turns (OrbitalMotion).
##
## Boarding: the `Breach` Area2D (breach_area()) sits in the gap, inert until
## `arm_breach()`, which happens once the core has started (the dish has pinged it, or a
## load of a game past that), or in the prologue once the heading is given, when it is Sweep's unknown signal the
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

## The hull, bow to +X, in local px: about 2270 x 590, the antenna and the solar panels
## (TallowArt) not in it. Three equal holds (TallowArt.HOLDS); the notch under the middle one,
## between x = -71 and 129, is the breach: its cargo doors, hanging open. The crew cabin's
## sealed pod (TallowArt.POD) hangs under the bow hold.
const HULL := [
	Vector2(-1260, -193), Vector2(-1208, -205), Vector2(-1160, -205), Vector2(-1160, -232), Vector2(-1146, -246),
	Vector2(-704, -246), Vector2(-690, -232), Vector2(-690, -196), Vector2(-600, -196), Vector2(-600, -256),
	# The stern hold, a neck, the middle hold, a neck, the bow hold: each flanged both ends
	Vector2(-584, -256), Vector2(-584, -226), Vector2(-574, -236), Vector2(-246, -236), Vector2(-236, -226),
	Vector2(-236, -256), Vector2(-220, -256), Vector2(-220, -200), Vector2(-161, -200), Vector2(-161, -256),
	Vector2(-145, -256), Vector2(-145, -226), Vector2(-135, -236), Vector2(193, -236), Vector2(203, -226),
	Vector2(203, -256), Vector2(219, -256), Vector2(219, -200), Vector2(278, -200), Vector2(278, -256),
	Vector2(294, -256), Vector2(294, -226), Vector2(304, -236), Vector2(632, -236), Vector2(642, -226),
	Vector2(642, -256), Vector2(658, -256), Vector2(658, -204), Vector2(700, -168), Vector2(798, -168),
	Vector2(798, -218), Vector2(812, -232), Vector2(960, -232), Vector2(974, -218), Vector2(974, -150),
	Vector2(1008, -150), Vector2(1008, 160), Vector2(974, 160), Vector2(974, 218), Vector2(960, 232),
	Vector2(812, 232), Vector2(798, 218), Vector2(798, 168), Vector2(700, 168), Vector2(658, 204),
	Vector2(658, 256), Vector2(642, 256), Vector2(642, 226), Vector2(632, 236),
	# The cabin pod under the bow hold
	Vector2(612, 236), Vector2(604, 258), Vector2(578, 328), Vector2(366, 328), Vector2(342, 294),
	Vector2(329, 236), Vector2(304, 236), Vector2(294, 226), Vector2(294, 256), Vector2(278, 256),
	Vector2(278, 200), Vector2(219, 200), Vector2(219, 256), Vector2(203, 256), Vector2(203, 226),
	Vector2(193, 236),
	# The breach under the middle hold: one door's flap, the hold above, the other's
	Vector2(136, 236), Vector2(171, 316), Vector2(155, 322), Vector2(129, 252),
	Vector2(129, 140), Vector2(99, 118), Vector2(-41, 118), Vector2(-71, 140),
	Vector2(-71, 252), Vector2(-97, 322), Vector2(-113, 316), Vector2(-78, 236),
	Vector2(-135, 236), Vector2(-145, 226), Vector2(-145, 256), Vector2(-161, 256), Vector2(-161, 200),
	Vector2(-220, 200), Vector2(-220, 256), Vector2(-236, 256), Vector2(-236, 226), Vector2(-246, 236),
	Vector2(-574, 236), Vector2(-584, 226), Vector2(-584, 256), Vector2(-600, 256), Vector2(-600, 196),
	Vector2(-690, 196), Vector2(-690, 232), Vector2(-704, 246), Vector2(-1146, 246), Vector2(-1160, 232),
	Vector2(-1160, 205), Vector2(-1208, 205), Vector2(-1260, 193),
]
## The box round everything drawn, the panels and the antenna too, local px.
const LOOKS := Rect2(-1262, -772, 2570, 1546)
## Where the breach is, local: its mouth below the open doors, and the rect the Breach area covers.
const BREACH_MOUTH := Vector2(29, 340)
const BREACH_RECT := Rect2(-51, 135, 160, 75)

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
	_build_art()
	_register_with_minimap.call_deferred()

func _build_hull() -> void:
	var hull := CollisionPolygon2D.new()
	hull.name = "Hull"
	hull.polygon = PackedVector2Array(HULL)
	add_child(hull)
	SonarSurface.attach(self, hull, SonarSurface.Preset.PLATE)
	# The containers adrift beside it (TallowArt.FLOTSAM): solid plates of their own
	for i in TallowArt.FLOTSAM.size():
		var f: Array = TallowArt.FLOTSAM[i]
		var can := CollisionPolygon2D.new()
		can.name = "Flotsam%d" % i
		can.polygon = TallowArt.flotsam_outline(f[0], f[1], f[2])
		add_child(can)
		SonarSurface.attach(self, can, SonarSurface.Preset.PLATE).name = "FlotsamSonar%d" % i

func _build_art() -> void:
	var art := TallowArt.new()
	art.name = "Art"
	add_child(art)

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
## prologue's first days: SRV-7 runs then, but nothing has heard the derelict yet. Once the
## heading is given it is Sweep's unknown signal: heard, pinned and open with no cold start (heard_on). The
## breach is open exactly while it is heard.
func restore_heard() -> void:
	var gs := _game_state()
	heard = gs != null and heard_on(gs.progress)
	arm_breach(heard)

## Whether a game at `progress` has heard the derelict: SRV-7's core running after the
## prologue (the dish answered), or in the prologue once Sweep's unknown signal is up
## (Progress.SIGNAL_FOUND, which holds from then on), or any time
## after the storm hit (Progress.STORM_HIT): the pilot has been inside, and the wreck the
## storm leaves (StormAftermath) has a dead core, so its breach must not close on them
## until the cold start. The computer is still to be read then.
static func heard_on(progress: Progress) -> bool:
	if progress.flagged(Progress.STORM_HIT) \
			or (progress.in_prologue() and progress.flagged(Progress.SIGNAL_FOUND)):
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
	return Vector2.DOWN.rotated(global_rotation)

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
