extends RefCounted
class_name Rest

const FADE_OUT := 0.45
const DARK_HOLD := 0.3

static var _resting := false


static func is_resting() -> bool:
	return _resting


# Run on every new game and load: a rest cut off mid-way would keep REST and lift-off locked.
static func clear() -> void:
	_resting = false


static func run(ship: Ship, screen: Object = null, save := Callable()) -> void:
	if _resting or ship == null or not ship.is_inside_tree():
		return
	_resting = true
	var tree := ship.get_tree()
	await RollCall.run(tree, func() -> bool: return _resting)
	if not _resting or not is_instance_valid(ship) or not ship.is_inside_tree():
		_resting = false
		return
	var main: Object = screen if screen else tree.get_first_node_in_group("main")
	if main and main.has_method("_fade_to_black"):
		await main._fade_to_black(FADE_OUT)
	if main:
		await tree.create_timer(DARK_HOLD, true, false, true).timeout
	Calendar.end_day()
	if is_instance_valid(ship):
		ship.drive.fill()
	_persist(ship, save)
	if main and main.has_method("play_day_beat"):
		await main.play_day_beat(Calendar.day)
	if main and main.has_method("_wake_from_black"):
		await main._wake_from_black()
	_resting = false


static func _persist(ship: Ship, save: Callable) -> void:
	if not is_instance_valid(ship) or not ship.is_inside_tree():
		return
	var gs := ship.get_tree().get_first_node_in_group("game_state") as GameState
	if gs == null:
		return
	if save.is_valid():
		save.call(gs, ship)
	else:
		Save.save(gs, ship)
