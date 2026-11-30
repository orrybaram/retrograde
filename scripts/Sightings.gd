extends Node
class_name Sightings

## What the ship has seen, for the chart (SystemMap): the chart starts black and fills in
## by sight. A body (planet, moon or the Sun) is sighted the first frame any of its disc is
## in the game camera's view (Progress.SIGHTED_BODIES), and the Void goes on the chart the
## first time the ship is out in it (Progress.VOID_CHARTED). Both are for good.
##
## Cheap: a rect-circle test for each of the dozen bodies, once a frame. Main adds it, so
## it only looks while the game runs (paused with the tree under the start menu).

var _game_state: GameState = null

func _process(_delta: float) -> void:
	var gs := _gs()
	if gs == null or not live(get_tree()):
		return
	var view := visible_world_rect()
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet and disc_in_rect(planet.global_position, planet.radius, view):
			gs.progress.mark(Progress.SIGHTED_BODIES, planet.save_key())
	if VoidZone.is_inside():
		gs.progress.flag(Progress.VOID_CHARTED)

## The part of the world the game camera shows: the viewport's rect taken back through
## the canvas transform.
func visible_world_rect() -> Rect2:
	var viewport := get_viewport()
	return viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()

## Whether the clone is up and placed (Main is PLAYING). While a launch brings it up, the
## tree runs for a few frames with the ship and its camera still where the scene left them
## (on the Sun), and nothing seen then counts. Without a Main (tests) it is always live.
static func live(tree: SceneTree) -> bool:
	var main := tree.get_first_node_in_group("main")
	return main == null or not main.has_method("is_playing") or main.is_playing()

## Whether any part of the disc at `center` with `radius` lies inside `rect`.
static func disc_in_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var nearest := center.clamp(rect.position, rect.end)
	return nearest.distance_squared_to(center) <= radius * radius

func _gs() -> GameState:
	if _game_state == null or not is_instance_valid(_game_state):
		_game_state = get_tree().get_first_node_in_group("game_state") as GameState
	return _game_state
