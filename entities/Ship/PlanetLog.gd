extends Node
class_name PlanetLog

var _ship: Ship = null
var _gs: GameState = null

func _ready() -> void:
	_ship = get_parent() as Ship

func _physics_process(_delta: float) -> void:
	if not _active():
		return
	mark_at(_ship.global_position)

func mark_at(pos: Vector2) -> Planet:
	var gs := _game_state()
	if not gs:
		return null
	var body := PlanetScan.deepest(pos, get_tree().get_nodes_in_group("planets"))
	if not body or not gs.progress.mark(Progress.VISITED_BODIES, body.save_key()):
		return null
	return body

func _game_state() -> GameState:
	if not is_instance_valid(_gs):
		_gs = get_tree().get_first_node_in_group("game_state") as GameState
	return _gs

func _active() -> bool:
	if not is_instance_valid(_ship) or _ship.is_destroyed():
		return false
	return Gameplay.is_playing(self)
