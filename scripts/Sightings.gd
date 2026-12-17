extends Node
class_name Sightings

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

static func in_field(at: Vector2, planet: Planet) -> bool:
	var reach := planet.field_radius()
	return at.distance_squared_to(planet.global_position) <= reach * reach

static func world_rect_of(viewport: Viewport) -> Rect2:
	return viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()

static func live(tree: SceneTree) -> bool:
	var main := tree.get_first_node_in_group("main")
	return main == null or not main.has_method("is_playing") or main.is_playing()

# Untyped group lookups avoid closing a class_name cycle through Ship.
static func revealing(tree: SceneTree) -> bool:
	var reveal = tree.get_first_node_in_group("discovery_reveal")
	return reveal != null and reveal.is_revealing()

static func aboard(tree: SceneTree) -> bool:
	var host = tree.get_first_node_in_group(&"interior_host")
	return host != null and host.is_inside()

static func disc_in_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var nearest := center.clamp(rect.position, rect.end)
	return nearest.distance_squared_to(center) <= radius * radius

func _gs() -> GameState:
	if _game_state == null or not is_instance_valid(_game_state):
		_game_state = get_tree().get_first_node_in_group("game_state") as GameState
	return _game_state
