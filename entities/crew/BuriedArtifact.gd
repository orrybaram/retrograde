extends RefCounted
class_name BuriedArtifact

## A buried artifact: a ScrapBlock (ScrapBlock.make_artifact) sunk deep in Rook's ground
## on the far side from SRV-7 (OFF_FAR_SIDE round from dead opposite), only its back and Lug
## up. Nobody shows it to the pilot: it answers a Sweep from past the ring's reach
## (ANSWER_RANGE), so the pilot finds it alone. It holds
## harder than the Aux can pull (THRESHOLD), so only the Burn tears it free, and the Burn
## needs the boost open (Gear.BOOST); then it is towed to the cargo bay like any block.
##
## It is not spawned for now (`wanted` is always false): day 2 used to wait on it, and now
## asks only for a trophy (Progress.outcome_met). The code stays for a later chapter, which
## will say when the story wants it; CrewFleet still asks `wanted` and puts it in the ground
## then. One already out in an old save is saved like any Freight.

## See Freight.pull_threshold: over 1 is past the Aux, and the Burn pulls about 2.7.
const THRESHOLD := 1.6
const PULL_TIME := 1.6
## How much of it sticks out of the ground (px, out from the ground): a low hump of its back,
## the Lug just clear (the clamp reaches Freight.MAGNET_RANGE), both ends well under.
const EXPOSED := 18.0
## How far off (px) a Sweep still gets an answer from it while it is buried
## (Freight.answer_range): under half Rook's radius, so the pilot has to sweep along the far
## side low and slow to hear it, not ping once from anywhere round there.
const ANSWER_RANGE := 700.0
## How far round (radians) from the point dead opposite SRV-7 it lies, so the far side is
## where to look, not exactly where it is.
const OFF_FAR_SIDE := deg_to_rad(38.0)


## Whether the story wants it in the ground: never, for now. No chapter buries it yet (day 2
## no longer does); a later one will say when.
static func wanted(_progress: Progress) -> bool:
	return false


## The artifact in the world, or null.
static func find(tree: SceneTree) -> ScrapBlock:
	for n in tree.get_nodes_in_group(&"freight"):
		if n is ScrapBlock and (n as ScrapBlock).artifact and not (n as ScrapBlock).tallow \
				and not (n as ScrapBlock).is_chunk() and not n.is_queued_for_deletion():
			return n
	return null


## The artifact, buried in `planet` on the far side from `home` if there is none yet.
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


## A piece still buried sits in the ground on the far side from `home` (SRV-7 has moved on since: a day, a
## load). One out of the ground is left where it is.
static func settle(piece: ScrapBlock, planet: Planet, home: Vector2) -> void:
	if piece == null or planet == null or not piece.is_buried():
		return
	var dir := planet.global_transform.basis_xform_inv(planet.orbit_position() - home).normalized().rotated(OFF_FAR_SIDE)
	var half := Freight.bounds(piece.outline).size.x * 0.5
	# In the planet's authored frame (Freight.lodged_offset)
	var offset := dir * (Mount.authored_ground_radius(planet) + EXPOSED - half)
	piece.lodge_in(planet, offset)
	piece.global_position = piece.lodged_spot()
	piece.global_rotation = planet.global_rotation + offset.angle() + PI
	piece.pull_time = PULL_TIME
	piece.answer_range = ANSWER_RANGE
	piece.bury_in(planet, THRESHOLD)
