extends Node
class_name Sightings

## What the ship has reached, for the chart (SystemMap): the chart starts black and fills
## in as the ship goes places. A body (planet, moon or the Sun) is sighted the first frame
## the ship is inside its outer gravity ring (Planet.field_radius, Progress.SIGHTED_BODIES),
## and the Void goes on the chart the first time the ship is out in it
## (Progress.VOID_CHARTED). Both are for good. Seeing a body on screen is not enough: it
## has to be reached.
##
## Cheap: a distance test for each of the dozen bodies, once a frame. Main adds it, so it
## only looks while the game runs (paused with the tree under the start menu).
##
## It looks away while a discovery reveal (DiscoveryReveal) plays, so a ring crossed
## then waits for the next frame after it. And it looks away while the ship is boarded
## (InteriorHost): the ship is inside a derelict, not out in the system.

## The ship reached a body's gravity ring just now, and it went on the chart, for the first time (DiscoveryReveal plays
## it). The dev panel's CHART ALL marks the ledger directly and never comes through here.
signal body_sighted(planet: Planet)

var _game_state: GameState = null

func _process(_delta: float) -> void:
	var gs := _gs()
	if gs == null or not live(get_tree()) or revealing(get_tree()) or aboard(get_tree()):
		return
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship:
		for node in get_tree().get_nodes_in_group("planets"):
			var planet := node as Planet
			if planet and in_field(ship.global_position, planet):
				if gs.progress.mark(Progress.SIGHTED_BODIES, planet.save_key()):
					body_sighted.emit(planet)
	if VoidZone.is_inside():
		gs.progress.flag(Progress.VOID_CHARTED)

## Whether `at` is inside `planet`'s outer gravity ring.
static func in_field(at: Vector2, planet: Planet) -> bool:
	var reach := planet.field_radius()
	return at.distance_squared_to(planet.global_position) <= reach * reach

## The part of the world `viewport`'s camera shows.
static func world_rect_of(viewport: Viewport) -> Rect2:
	return viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()

## Whether the clone is up and placed (Main is PLAYING). While a launch brings it up, the
## tree runs for a few frames with the ship still where the scene left it (on the Sun),
## and nothing reached then counts. Without a Main (tests) it is always live.
static func live(tree: SceneTree) -> bool:
	var main := tree.get_first_node_in_group("main")
	return main == null or not main.has_method("is_playing") or main.is_playing()

## Whether a discovery reveal is playing. The node is reached untyped: naming
## DiscoveryReveal here (the Minimap names Sightings) closes a class_name cycle through the
## ship and breaks the script class cache at boot.
static func revealing(tree: SceneTree) -> bool:
	var reveal = tree.get_first_node_in_group("discovery_reveal")
	return reveal != null and reveal.is_revealing()

## Whether the ship is inside a derelict (InteriorHost): the world outside is frozen and out
## of sight, and nothing of it is seen. Reached untyped through its group, as with
## revealing(): no class_name cycle through the ship.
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
