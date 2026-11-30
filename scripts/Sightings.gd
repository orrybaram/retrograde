extends Node
class_name Sightings

## What the ship has seen, for the chart (SystemMap): the chart starts black and fills in
## by sight. A body (planet, moon or the Sun) is sighted the first frame any of its disc is
## in the game camera's view (Progress.SIGHTED_BODIES), and the Void goes on the chart the
## first time the ship is out in it (Progress.VOID_CHARTED). Both are for good.
##
## Cheap: a rect-circle test for each of the dozen bodies, once a frame. Main adds it, so
## it only looks while the game runs (paused with the tree under the start menu).
##
## It looks away while a discovery reveal (DiscoveryReveal) has the camera out wide: what
## the wide view takes in is left for the ship to find for itself. And it looks away while
## the ship is boarded (InteriorHost): the camera rides the drone through an interior laid
## over the world's origin, where the Sun is.

## A body went on the chart by sight just now, for the first time (DiscoveryReveal plays
## it). The dev panel's CHART ALL marks the ledger directly and never comes through here.
signal body_sighted(planet: Planet)

var _game_state: GameState = null

func _process(_delta: float) -> void:
	var gs := _gs()
	if gs == null or not live(get_tree()) or revealing(get_tree()) or aboard(get_tree()):
		return
	var view := visible_world_rect()
	for node in get_tree().get_nodes_in_group("planets"):
		var planet := node as Planet
		if planet and disc_in_rect(planet.global_position, planet.radius, view):
			if gs.progress.mark(Progress.SIGHTED_BODIES, planet.save_key()):
				body_sighted.emit(planet)
	if VoidZone.is_inside():
		gs.progress.flag(Progress.VOID_CHARTED)

## The part of the world the game camera shows: the viewport's rect taken back through
## the canvas transform.
func visible_world_rect() -> Rect2:
	return world_rect_of(get_viewport())

## The part of the world `viewport`'s camera shows.
static func world_rect_of(viewport: Viewport) -> Rect2:
	return viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()

## Whether the clone is up and placed (Main is PLAYING). While a launch brings it up, the
## tree runs for a few frames with the ship and its camera still where the scene left them
## (on the Sun), and nothing seen then counts. Without a Main (tests) it is always live.
static func live(tree: SceneTree) -> bool:
	var main := tree.get_first_node_in_group("main")
	return main == null or not main.has_method("is_playing") or main.is_playing()

## Whether a discovery reveal has the camera out wide. The node is reached untyped: naming
## DiscoveryReveal here (the Minimap names Sightings) closes a class_name cycle through the
## ship and breaks the script class cache at boot.
static func revealing(tree: SceneTree) -> bool:
	var reveal = tree.get_first_node_in_group("discovery_reveal")
	return reveal != null and reveal.is_revealing()

## Whether the drone is inside a derelict (InteriorHost.is_inside). Reached untyped
## through its group, as with revealing(): no class_name cycle through the ship.
static func aboard(tree: SceneTree) -> bool:
	var host = tree.get_first_node_in_group(&"interior_host")
	return host != null and host.is_inside()

## Whether any part of the disc at `center` with `radius` lies inside `rect`.
static func disc_in_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var nearest := center.clamp(rect.position, rect.end)
	return nearest.distance_squared_to(center) <= radius * radius

func _gs() -> GameState:
	if _game_state == null or not is_instance_valid(_game_state):
		_game_state = get_tree().get_first_node_in_group("game_state") as GameState
	return _game_state
