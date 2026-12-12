extends RigidBody2D
class_name CallowPod

## Stores pod 3 off the CALLOW, the hauler down on Veld (HaulerWreck): a battered length of
## cargo hull that blew off her on the way in and has circled Veld ever since, torn and
## scorched at one end, open at the other, its beacon still blinking. A seed drawer
## (ScrapBlock.make_seeds) sticks out of the open end. Nothing holds it but the fit: the
## ship's magnet slides it out on the Aux alone.
##
## Up in deep space (group `deep_space`), DISTANCE px from Veld's centre. Veld is shrunk far
## below there (PlanetDescent): its dust band ends 690 px out, as the ship flies it, and a ship
## easing out of its orbit comes up 860 to 1,100 px out. The pod is past both. As the ship
## sinks it rushes outward and fades with the rest of deep space, the drawer with it
## (Freight._sync_far), and from the first of that until deep space is whole again neither is
## solid. A ship leaving orbit flat out on its bearing comes up nearly 1,400 px out, right on it, so it
## waits for the ship to be CLEAR before it is.
##
## Half a turn round from the body it follows (`geosync_with`: Rook, as the Veld Gate does), so
## it is always across Veld from the Gate. Frozen like every orbiting body, it moves only when
## the day turns (OrbitalMotion).
##
## The drawer is never lost: while the story hasn't taken it (Progress.SEEDS_HELD) and no copy
## of it is anywhere in the world, one is put in the pod (ensure_drawer), on every new game and
## load. Taken out, it stays wherever it is let go of, and the pod stays, empty. Once the story
## has it, any copy a save still had a row for (on a wreck's nose, say) is freed the same way.
##
## Drawn in code. Its scorching is off its own RNG (a visual roll never touches RNG.rng).

const OrbitalMotionClass = preload("res://scripts/OrbitalMotion.gd")
const FONT := preload("res://assets/fonts/kongtext.ttf")

## How far out from Veld's centre it circles (px, deep space).
const DISTANCE := 1400.0
## Its open end faces out, away from Veld, turned this far round (rad).
const TILT := 0.4
## The hull, local px, its open end at +X: a collar round each end, the back torn off ragged,
## and the slot the drawer lies in, with room round it for the drawer to come out crooked.
const HULL := [
	Vector2(-50, -36), Vector2(48, -36), Vector2(52, -41), Vector2(66, -41), Vector2(66, -20),
	Vector2(24, -20), Vector2(24, 20), Vector2(66, 20), Vector2(66, 41), Vector2(52, 41),
	Vector2(48, 36), Vector2(-56, 36), Vector2(-66, 31), Vector2(-57, 23), Vector2(-71, 16),
	Vector2(-60, 8), Vector2(-76, -1), Vector2(-62, -9), Vector2(-69, -19), Vector2(-55, -25),
]
const SLOT := Rect2(24, -20, 42, 40)
## Where the hull's roof stops over the slot: past it the drawer is in plain sight.
const ROOF_TO := 54.0
## Where the drawer's middle is lodged: 34 px of its 60 in the open, past the collar or in it.
const DRAWER_AT := Vector2(58, 0)
const SCORCH_SEED := 3
## The beacon, on a stub of mast: lit for BEACON_ON of every BEACON_EVERY seconds.
const BEACON_AT := Vector2(-30, -45)
const BEACON_EVERY := 3.2
const BEACON_ON := 0.35
## The name on its side: worn paint (HullDecal.PAINT).
const PAINT := 0.75
## It turns solid again only with the ship this far off (px), never on top of it.
const CLEAR := 130.0
## The load comes out of the slot still half in it: the ship and the pod don't touch for this
## long (s) after the clamp.
const PART_TIME := 2.5

## The sibling body it stays across the planet from (Rook).
@export var geosync_with: NodePath

var parent_planet: Planet = null
var _orbital_motion = null
var _shell: Node2D
var _lamp: Node2D
var _clock := 0.0
var _lit := false
## Its collision layer and mask while solid.
var _solid_layers := Vector2i.ZERO


func _init() -> void:
	gravity_scale = 0.0
	mass = 1000000.0
	freeze = true
	freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	_solid_layers = Vector2i(collision_layer, collision_mask)


func _ready() -> void:
	add_to_group("callow_pods")
	add_to_group("deep_space")
	var shape := CollisionPolygon2D.new()
	shape.polygon = PackedVector2Array(HULL)
	add_child(shape)
	# The slot's dark is under the drawer (z 1), the hull's roof over it
	_shell = Node2D.new()
	_shell.name = "Shell"
	_shell.z_index = 2
	_shell.draw.connect(_draw_shell)
	add_child(_shell)
	_lamp = Node2D.new()
	_lamp.name = "Beacon"
	_lamp.position = BEACON_AT
	_lamp.z_index = 2
	_lamp.draw.connect(_draw_lamp)
	add_child(_lamp)
	parent_planet = get_parent() as Planet
	if parent_planet:
		_setup_orbital_motion(parent_planet)
	EventBus.planets_restored.connect(_settle)
	EventBus.day_started.connect(_settle.unbind(1))
	EventBus.freight_clamped.connect(_on_freight_clamped)


func _setup_orbital_motion(body: Node2D) -> void:
	_orbital_motion = OrbitalMotionClass.new()
	_orbital_motion.auto_initialize = false
	_orbital_motion.orbital_distance = DISTANCE
	_orbital_motion.initial_angle = PI
	_orbital_motion.position_mode = OrbitalMotionClass.PositionMode.LOCAL
	add_child(_orbital_motion)
	_orbital_motion.initialize(body)
	_face_out()
	# Deferred, as the Gate's is: the body it follows has to have built its own orbit first
	_lock_to_geosync.call_deferred()


## Run the followed body's orbit, half a turn round from it.
func _lock_to_geosync() -> void:
	if geosync_with.is_empty() or _orbital_motion == null:
		return
	var body := get_node_or_null(geosync_with)
	var source = body.get("_orbital_motion") if body else null
	if source == null:
		push_warning("CallowPod %s: geosync_with has no orbit to follow (%s)" % [name, geosync_with])
		return
	_orbital_motion.angle_source = source
	_orbital_motion.angle_offset = PI
	_orbital_motion.place_for_day(Calendar.day)
	_settle()


func _face_out() -> void:
	if _orbital_motion:
		rotation = _orbital_motion.orbital_angle + TILT
	_shell.queue_redraw()


## The first pod in `tree`, or null.
static func find(tree: SceneTree) -> CallowPod:
	return tree.get_first_node_in_group("callow_pods") as CallowPod


# --- The drawer ------------------------------------------------------------------------------

## The seed drawer, wherever it is in the world (in the pod, loose, on a nose or a wreck's), or
## null.
static func find_drawer(tree: SceneTree) -> ScrapBlock:
	for node in tree.get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.seeds and not block.is_queued_for_deletion():
			return block
	return null


## Take every seed drawer out of the world, off a ship's nose too.
static func clear_drawers(tree: SceneTree) -> void:
	var drawer := find_drawer(tree)
	while drawer:
		var ship := drawer.get_parent() as Ship
		if ship:
			ship.discard_freight()
		drawer.remove_from_group("freight")  # gone for saves this frame, not just at free
		drawer.queue_free()
		drawer = find_drawer(tree)


## A new game, a load or a new day: facing out from where the day has put it, the drawer in it.
func _settle() -> void:
	_face_out()
	ensure_drawer()


## The drawer in the pod, unless it is already out in the world or the story has it: see the
## class doc. One still lodged is lodged again where it was.
func ensure_drawer() -> void:
	var gs := _game_state()
	if gs == null:
		return
	if gs.progress.flagged(Progress.SEEDS_HELD):
		clear_drawers(get_tree())
		return
	var piece := find_drawer(get_tree())
	if piece == null:
		piece = ScrapBlock.make_seeds()
		piece.lodged = true
		_world().add_child(piece)
	if piece.lodged:
		_lodge(piece)


func _lodge(piece: ScrapBlock) -> void:
	piece.take_lug(0)
	piece.lodge_in(self, DRAWER_AT)
	piece.add_collision_exception_with(self)  # it slides out of the slot, never snags in it
	# Lug out
	var at := Transform2D(global_rotation + PI, piece.lodged_spot())
	piece.global_transform = at
	PhysicsServer2D.body_set_state(piece.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, at)


func _on_freight_clamped(freight: Node) -> void:
	var block := freight as ScrapBlock
	if block and block.seeds and block.global_position.distance_to(global_position) < CLEAR:
		_part_from(block.get_parent() as PhysicsBody2D)


func _part_from(ship: PhysicsBody2D) -> void:
	if ship == null:
		return
	add_collision_exception_with(ship)
	get_tree().create_timer(PART_TIME).timeout.connect(func() -> void:
		if is_instance_valid(self) and is_instance_valid(ship):
			remove_collision_exception_with(ship))


func _game_state() -> GameState:
	return get_tree().get_first_node_in_group("game_state") as GameState if is_inside_tree() else null


## Where the drawer is put: beside the ship, as any Freight is.
func _world() -> Node:
	var ship := get_tree().get_first_node_in_group("ship")
	return ship.get_parent() if ship else get_parent()


# --- Play ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_sync_solid()
	_clock = fmod(_clock + delta, BEACON_EVERY)
	var lit := _clock < BEACON_ON
	if lit != _lit:
		_lit = lit
		_lamp.queue_redraw()


func is_solid() -> bool:
	return collision_layer != 0


## Solid only while deep space is whole (PlanetDescent fades it as the ship sinks).
func _sync_solid() -> void:
	var here := modulate.a >= 0.999
	if here == is_solid():
		return
	if here:
		var ship := get_tree().get_first_node_in_group("ship") as Node2D
		if ship and ship.global_position.distance_to(global_position) < CLEAR:
			return
	collision_layer = _solid_layers.x if here else 0
	collision_mask = _solid_layers.y if here else 0


# --- Drawing ---------------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(SLOT, Colors.SPACE)
	# The rails the drawer runs on
	for y: float in [-14.0, 14.0]:
		draw_line(Vector2(SLOT.position.x, y), Vector2(SLOT.end.x, y), Colors.HULL_MID, 1.5)


func _draw_shell() -> void:
	# The hull, its roof carried on over the slot
	var hull := PackedVector2Array()
	for p: Vector2 in HULL:
		hull.append(Vector2(ROOF_TO, p.y) if p.x == SLOT.position.x else p)
	_shell.draw_colored_polygon(hull, Colors.HULL_DARK.lerp(Colors.HULL_MID, 0.55))
	# Round: lit along the top, dark along the belly
	_shell.draw_rect(Rect2(-50, -33, 98, 7), Colors.HULL_MID.lightened(0.12))
	_shell.draw_rect(Rect2(-50, 24, 98, 10), Colors.HULL_DARK)
	for x: float in [-27.0, 45.0]:
		_shell.draw_line(Vector2(x, -36), Vector2(x, 36), Colors.HULL_DARK, 2.0)
		_shell.draw_line(Vector2(x + 2, -36), Vector2(x + 2, 36), Colors.HULL_LIGHT.darkened(0.35), 1.0)
	# The collar round the open end, hazard orange worn off it
	for y: float in [-41.0, 20.0]:
		_shell.draw_rect(Rect2(52, y, 14, 21), Colors.HULL_MID)
		_shell.draw_rect(Rect2(59, y + 2, 4, 17), Color(Colors.ORANGE, 0.8))
	_draw_scorch()
	_shell.draw_polyline(hull + PackedVector2Array([hull[0]]), Colors.HULL_LIGHT, 1.5)
	_shell.draw_line(Vector2(-30, -36), BEACON_AT, Colors.HULL_LIGHT, 2.0)
	# Painted to read the right way up, whichever side of Veld it is on
	var flip := PI if cos(global_rotation) < 0.0 else 0.0
	_shell.draw_set_transform(Vector2(10, 0), flip)
	_shell.draw_string(FONT, Vector2(-30, 2), "CALLOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Colors.CREAM, PAINT))
	_shell.draw_string(FONT, Vector2(-28, 15), "STORES 3", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(Colors.MUSTARD_PALE, PAINT))
	_shell.draw_set_transform(Vector2.ZERO)


## Burnt black from the torn end in, the frames behind it bent out.
func _draw_scorch() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SCORCH_SEED
	for i in 16:
		var reach := rng.randf()
		var at := Vector2(lerpf(-56.0, -32.0, reach * reach), rng.randf_range(-28.0, 28.0))
		_shell.draw_circle(at, lerpf(8.0, 3.0, reach), Color(Colors.SPACE, 0.5))
	for y: float in [-14.0, 3.0, 20.0]:
		var bend := rng.randf_range(-7.0, 7.0)
		_shell.draw_polyline(PackedVector2Array([Vector2(-56, y), Vector2(-74, y + bend * 0.4), Vector2(-83, y + bend)]),
			Colors.HULL_LIGHT.darkened(0.3), 2.0)


func _draw_lamp() -> void:
	if _lit:
		_lamp.draw_circle(Vector2.ZERO, 11.0, Color(Colors.RUST_RED, 0.25))
	_lamp.draw_circle(Vector2.ZERO, 3.5, Colors.RUST_RED if _lit else Colors.RUST_RED.darkened(0.65))
