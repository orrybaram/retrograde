class_name TowReach

enum Reach { NEAR, MID, FAR }

const NEAR := 2500.0
const FAR := 10000.0


static func of(distance: float) -> Reach:
	if distance < NEAR:
		return Reach.NEAR
	if distance < FAR:
		return Reach.MID
	return Reach.FAR


static func from_home(tree: SceneTree, at: Vector2) -> Reach:
	var home := tree.get_first_node_in_group("space_stations") as Node2D
	if home == null:
		return Reach.MID
	return of(at.distance_to(home.global_position))
