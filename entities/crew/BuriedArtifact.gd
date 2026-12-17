extends RefCounted
class_name BuriedArtifact

const THRESHOLD := 1.6
const PULL_TIME := 1.6
const EXPOSED := 18.0
const ANSWER_RANGE := 700.0
const OFF_FAR_SIDE := deg_to_rad(38.0)


static func wanted(_progress: Progress) -> bool:
	return false


static func find(tree: SceneTree) -> ScrapBlock:
	for n in tree.get_nodes_in_group(&"freight"):
		if n is ScrapBlock and (n as ScrapBlock).artifact and not (n as ScrapBlock).tallow \
				and not (n as ScrapBlock).is_chunk() and not n.is_queued_for_deletion():
			return n
	return null


static func ensure(tree: SceneTree, world: Node, planet: Planet, home: Vector2) -> ScrapBlock:
	var piece := find(tree)
	if piece == null:
		if planet == null or world == null:
			return null
		piece = ScrapBlock.make_artifact()
		piece.buried = true
		world.add_child(piece)
	settle(piece, planet, home)
	return piece


static func settle(piece: ScrapBlock, planet: Planet, home: Vector2) -> void:
	if piece == null or planet == null or not piece.is_buried():
		return
	var dir := planet.global_transform.basis_xform_inv(planet.orbit_position() - home).normalized().rotated(OFF_FAR_SIDE)
	var half := Freight.bounds(piece.outline).size.x * 0.5
	var offset := dir * (Mount.authored_ground_radius(planet) + EXPOSED - half)
	piece.lodge_in(planet, offset)
	piece.global_position = piece.lodged_spot()
	piece.global_rotation = planet.global_rotation + offset.angle() + PI
	piece.pull_time = PULL_TIME
	piece.answer_range = ANSWER_RANGE
	piece.bury_in(planet, THRESHOLD)
