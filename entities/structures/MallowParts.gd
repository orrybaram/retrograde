extends Node2D
class_name MallowParts

const PLACES := {
	GlobeParts.AFT: {"bearing": 0.0, "distance": 4400.0, "lie": 0.6},
	GlobeParts.GALLERY: {"bearing": 1.1, "distance": 4800.0, "lie": -0.5},
	GlobeParts.FORE: {"bearing": -0.9, "distance": 5200.0, "lie": 2.2},
}
const SPIN := 0.04
const HOME_RANGE := 1200.0

var _laid := Calendar.FIRST_DAY


func _ready() -> void:
	add_to_group("mallow_parts")
	EventBus.planets_restored.connect(settle)
	EventBus.day_started.connect(_on_day_started)


static func find(tree: SceneTree) -> MallowParts:
	return tree.get_first_node_in_group("mallow_parts") as MallowParts


static func find_part(tree: SceneTree, id: String) -> ScrapBlock:
	for node in tree.get_nodes_in_group("freight"):
		var block := node as ScrapBlock
		if block and block.part == id and not block.is_queued_for_deletion():
			return block
	return null


static func clear_part(tree: SceneTree, id: String) -> void:
	var piece := find_part(tree, id)
	while piece:
		var ship := piece.get_parent() as Ship
		if ship:
			ship.discard_freight()
		piece.remove_from_group("freight")
		piece.queue_free()
		piece = find_part(tree, id)


func place_of(id: String) -> Vector2:
	var place: Dictionary = PLACES[id]
	return _frame(Calendar.day) * (Vector2.from_angle(float(place["bearing"])) * float(place["distance"]))


func _on_day_started(_day: int) -> void:
	var gs := GameState.of(self)
	if gs and gs.progress.crew_about():
		put_up(gs.progress)
	_carry_over()
	settle()


static func put_up(progress: Progress) -> void:
	for id in GlobeParts.ALL:
		if progress.holds(Progress.GLOBE_PARTS_IN, id):
			progress.mark(Progress.GLOBE_PARTS_UP, id)
	if progress.count(Progress.GLOBE_PARTS_UP) >= GlobeParts.ALL.size():
		StationGoods.record(progress, StationGoods.OBSERVATORY, Calendar.day)


func settle() -> void:
	_laid = Calendar.day
	var gs := GameState.of(self)
	if gs == null:
		return
	var open := gs.progress.crew_about() and not StationGoods.owns(gs.progress, StationGoods.OBSERVATORY)
	for id in GlobeParts.ALL:
		if not open or gs.progress.holds(Progress.GLOBE_PARTS_IN, id):
			clear_part(get_tree(), id)
		else:
			_put_out(id)
	var globe := Observatory.find(get_tree())
	if globe:
		globe.refresh()


func _put_out(id: String) -> void:
	var piece := find_part(get_tree(), id)
	if piece and (piece.handled or not piece.is_loose()):
		return
	if piece == null:
		piece = ScrapBlock.make_part(id)
		var ship := get_tree().get_first_node_in_group("ship")
		(ship.get_parent() if ship else get_parent()).add_child(piece)
	_move(piece, Transform2D(float(PLACES[id]["lie"]), place_of(id)))
	piece.angular_velocity = SPIN


static func _move(piece: ScrapBlock, at: Transform2D) -> void:
	piece.global_transform = at
	PhysicsServer2D.body_set_state(piece.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, at)
	piece.linear_velocity = Vector2.ZERO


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


func _frame(day: int) -> Transform2D:
	var body := get_parent() as Node2D
	if body == null:
		return Transform2D(0.0, global_position)
	var at := OrbitalMotion.body_position_on(body, day)
	var planet := body.get_parent() as Node2D
	var toward := (OrbitalMotion.body_position_on(planet, day) - at).angle() if planet else 0.0
	return Transform2D(toward, at)
