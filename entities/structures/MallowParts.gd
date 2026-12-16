extends Node2D
class_name MallowParts

## Keeps the three parts of the MALLOW's observation deck (GlobeParts) adrift round Rook, for the
## pilot to find and tow home to the arm, and turns the ones the bay holds into the observatory
## overnight. A child of the body they drift round.
##
## Each part is an ordinary loose ScrapBlock (ScrapBlock.make_part) at its own spot (PLACES), out
## from day 1, on no chart until it has been handled. All three are close in, a little past
## SRV-7's orbit, and never further from her than CrewChatter.STRAY_AT. The spots are bearings off
## the line to the planet the body goes round, so the aft glass is always on the way out to the
## Veld Gate.
##
## None is ever lost: while the crew are about, any the bay doesn't hold and that is nowhere in
## the world is put back at its spot, on every new game, load and new day (settle). One let go of
## stays where it is for the day, and overnight goes with the body (or with SRV-7, if it was left
## by her: HOME_RANGE), since every body moves between days and loose Freight does not.
##
## Overnight (EventBus.day_started) each part in the bay (Progress.GLOBE_PARTS_IN) goes up in the
## frame (GLOBE_PARTS_UP: Observatory shows it), and with all three up SRV-7 owns the globe
## (StationGoods.OBSERVATORY). A load is no night: it puts nothing up. After the storm nobody is
## left to: nothing more goes up, and the parts still out are gone. A save that bought the globe
## off MOSS has no parts.

## Where each part drifts: the turn off the line to the parent planet (rad), the distance from
## the body's centre (px) and how it lies (rad).
const PLACES := {
	GlobeParts.AFT: {"bearing": 0.0, "distance": 5000.0, "lie": 0.6},
	GlobeParts.GALLERY: {"bearing": 2.62, "distance": 6000.0, "lie": -0.5},
	GlobeParts.FORE: {"bearing": -1.92, "distance": 7000.0, "lie": 2.2},
}
## The slow turn they are found with (rad/s).
const SPIN := 0.04
## A part left this near SRV-7 (px) keeps its place beside her overnight.
const HOME_RANGE := 1200.0

## The day the world is laid out for, as of the last settle.
var _laid := Calendar.FIRST_DAY


func _ready() -> void:
	add_to_group("mallow_parts")
	EventBus.planets_restored.connect(settle)
	EventBus.day_started.connect(_on_day_started)


static func find(tree: SceneTree) -> MallowParts:
	return tree.get_first_node_in_group("mallow_parts") as MallowParts


## Part `id` wherever it is in the world (adrift, on a nose or a wreck's), or null.
static func find_part(tree: SceneTree, id: String) -> ScrapBlock:
	for node in tree.get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.part == id and not block.is_queued_for_deletion():
			return block
	return null


## Takes every copy of part `id` out of the world, off a ship's nose too.
static func clear_part(tree: SceneTree, id: String) -> void:
	var piece := find_part(tree, id)
	while piece:
		var ship := piece.get_parent() as Ship
		if ship:
			ship.discard_freight()
		piece.remove_from_group("freight")  # gone for saves this frame, not just at free
		piece.queue_free()
		piece = find_part(tree, id)


## Where part `id` drifts today, world space.
func place_of(id: String) -> Vector2:
	var place: Dictionary = PLACES[id]
	return _frame(Calendar.day) * (Vector2.from_angle(float(place["bearing"])) * float(place["distance"]))


# --- Overnight -----------------------------------------------------------------------------

func _on_day_started(_day: int) -> void:
	var gs := GameState.of(self)
	if gs and gs.progress.crew_about():
		put_up(gs.progress)
	_carry_over()
	settle()


## The crew's night's work: every part in the bay goes up, and the globe with the last of them.
static func put_up(progress: Progress) -> void:
	for id in GlobeParts.ALL:
		if progress.holds(Progress.GLOBE_PARTS_IN, id):
			progress.mark(Progress.GLOBE_PARTS_UP, id)
	if progress.count(Progress.GLOBE_PARTS_UP) >= GlobeParts.ALL.size():
		StationGoods.record(progress, StationGoods.OBSERVATORY, Calendar.day)


## A new game, a load or a new day: one of each part still to be found, and none of any other.
func settle() -> void:
	_laid = Calendar.day
	var gs := GameState.of(self)
	if gs == null:
		return
	var open := gs.progress.crew_about() and not StationGoods.owns(gs.progress, StationGoods.OBSERVATORY)
	for id in GlobeParts.ALL:
		if not open or gs.progress.holds(Progress.GLOBE_PARTS_IN, id):
			clear_part(get_tree(), id)
		elif find_part(get_tree(), id) == null:
			_put_out(id)
	var globe := Observatory.find(get_tree())
	if globe:
		globe.refresh()


func _put_out(id: String) -> void:
	var piece := ScrapBlock.make_part(id)
	var ship := get_tree().get_first_node_in_group("ship")
	(ship.get_parent() if ship else get_parent()).add_child(piece)
	_move(piece, Transform2D(float(PLACES[id]["lie"]), place_of(id)))
	piece.angular_velocity = SPIN


static func _move(piece: ScrapBlock, at: Transform2D) -> void:
	piece.global_transform = at
	PhysicsServer2D.body_set_state(piece.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, at)
	piece.linear_velocity = Vector2.ZERO


## The night carries every loose part with what it goes with, from where that was on the day the
## world was last laid out for (`_laid`) to where it is today. Off the orbits alone
## (OrbitalMotion.body_position_on): a body's node is also shifted about by the ship flying near it
## (PlanetDescent). Not on a load: what a save holds is already where that day has it.
func _carry_over() -> void:
	for id in GlobeParts.ALL:
		var piece := find_part(get_tree(), id)
		if piece == null or not piece.is_loose():
			continue
		var from := _frame(_laid)
		var to := _frame(Calendar.day)
		var home := _home()
		if home and OrbitalMotion.body_position_on(home, _laid).distance_to(piece.global_position) < HOME_RANGE:
			from = Transform2D(0.0, OrbitalMotion.body_position_on(home, _laid))
			to = Transform2D(0.0, OrbitalMotion.body_position_on(home, Calendar.day))
		_move(piece, to * from.affine_inverse() * piece.global_transform)


func _home() -> Node2D:
	for node in get_tree().get_nodes_in_group("space_stations"):
		if node.get_parent() == get_parent():
			return node as Node2D
	return null


## Where the body they drift round is on `day`, turned to the planet it goes round.
func _frame(day: int) -> Transform2D:
	var body := get_parent() as Node2D
	if body == null:
		return Transform2D(0.0, global_position)
	var at := OrbitalMotion.body_position_on(body, day)
	var planet := body.get_parent() as Node2D
	var toward := (OrbitalMotion.body_position_on(planet, day) - at).angle() if planet else 0.0
	return Transform2D(toward, at)
