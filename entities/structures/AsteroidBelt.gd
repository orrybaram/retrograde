extends Node2D
class_name AsteroidBelt

const GROUP := &"asteroid_belt"
const INNER := BeltLayout.INNER
const OUTER := BeltLayout.OUTER
# Past the scope's 1,500 px, and the widest look out
const REACH := 1700.0
const LOOK_EVERY := 4
const CLEAR := 90.0

var layout := BeltLayout.new()
var clock := 0.0
var rocks := {}
var _data := {}
var _tick := 0
var strays: BeltStrays = null
var _dust: BeltDust = null
var _broken := {}


static func find(tree: SceneTree) -> AsteroidBelt:
	return tree.get_first_node_in_group(GROUP) as AsteroidBelt


func _ready() -> void:
	add_to_group(GROUP)
	_dust = BeltDust.new()
	strays = BeltStrays.new()
	_dust.visible = false
	add_child(_dust)
	add_child(strays)


func _physics_process(delta: float) -> void:
	clock += delta
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship == null or not reaches(ship.global_position):
		_clear()
		return
	_tick += 1
	if _tick % LOOK_EVERY == 0 or rocks.is_empty():
		_gather(ship.global_position)
	for key: Vector3i in rocks:
		rocks[key].global_transform = world_pose(_data[key])
	strays.tick(delta, self, ship.global_position)
	_note_reached(ship.global_position)


func _process(_delta: float) -> void:
	for key: Vector3i in rocks:
		rocks[key].light(global_position)
	strays.light(global_position)
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	_dust.visible = ship != null and reaches(ship.global_position)
	if _dust.visible:
		_dust.follow(global_position, ship.global_position, clock)


func reaches(at: Vector2) -> bool:
	var from_sun := at.distance_to(global_position)
	return from_sun > INNER - REACH and from_sun < OUTER + REACH


func depth_of(at: Vector2) -> float:
	return BeltLayout.depth_at(at.distance_to(global_position))


func world_pose(rock: Dictionary) -> Transform2D:
	return Transform2D(0.0, global_position) * layout.pose(rock, clock)


# The nearest open spot to a point, spiralling out
func clear_spot(at: Vector2) -> Vector2:
	for i in 400:
		var spot := at + Vector2.from_angle(i * 2.4) * 14.0 * sqrt(i)
		if layout.near(spot - global_position, CLEAR, clock).is_empty():
			return spot
	return at


func _gather(at: Vector2) -> void:
	var wanted := {}
	for data in layout.near(at - global_position, REACH, clock):
		if not _broken.has(data.key):
			wanted[data.key] = data
	for key: Vector3i in rocks.keys():
		if not wanted.has(key):
			_drop(key)
	for key: Vector3i in wanted:
		if not rocks.has(key):
			_data[key] = wanted[key]
			var rock := BeltRock.make(BeltLayout.arts()[wanted[key].art])
			rock.key = key
			# Placed first: a whole field entering at one point is seconds of overlaps to sort out
			rock.transform = global_transform.affine_inverse() * world_pose(wanted[key])
			add_child(rock)
			rocks[key] = rock


func _drop(key: Vector3i) -> void:
	rocks[key].queue_free()
	rocks.erase(key)
	_data.erase(key)


func break_rock(key: Vector3i) -> void:
	_broken[key] = true
	if rocks.has(key):
		_drop(key)


func snapshot() -> Dictionary:
	return {"clock": clock, "broken": _broken.keys()}


# The bands go back to where they were, or a ship saved in a gap could load inside a rock
func restore(saved: Dictionary) -> void:
	_clear()
	clock = float(saved.get("clock", 0.0))
	for key: Vector3i in saved.get("broken", []):
		_broken[key] = true


func _note_reached(at: Vector2) -> void:
	var depth := depth_of(at)
	if depth < 0.0 or depth > 1.0 or not Sightings.live(get_tree()):
		return
	var gs := get_tree().get_first_node_in_group("game_state") as GameState
	if gs:
		gs.progress.flag(Progress.BELT_CHARTED)


func _clear() -> void:
	# Flying out, the last rock goes before the ship is out of reach
	if not strays.loose.is_empty():
		strays.clear()
	_broken.clear()
	for key: Vector3i in rocks.keys():
		_drop(key)
