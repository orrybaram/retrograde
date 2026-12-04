extends RefCounted
class_name ArtifactJam

## The crew channel aboard the TALLOW (day 3, OddReturn): Dalla's radio is clear in there,
## except near the artifact container. As the ship nears it the odd character flickers into
## noise (never more than MAX_SHARE of a line: barely there, on purpose), and it cuts to NO
## CARRIER right beside it, and stays cut while the container is on the ship's nose aboard.
## Back out of the Tallow the channel clears (OddReturn), container or not.
##
## The seam for the interior and the container (#294, #295): the container is any node in
## GROUP inside the interior. With none there, the channel is clear. Nothing else needs
## calling: OddReturn sets RobotRadio.crew_signal = signal_for(ship) every frame aboard.
## Towed out through the breach it is world Freight (ScrapBlock.tallow) and still in GROUP, so
## carried_by knows it on the nose outside (Dalla's "you went quiet", her escort home); only
## a container still in a hold (find_aboard) jams the channel.
##
## Pure: no RNG (the scramble itself rolls on CrewChannel.garble's own generator).

## The artifact container's group.
const GROUP := &"tallow_artifact"
## Nearer than this (px, ship to the container's middle) nothing gets through: NO CARRIER.
## Wider than a big can clamped on the nose, so towing it keeps the channel dead.
const CUT_WITHIN := 120.0
## From here in (px) the channel starts to scramble; further off it is clear.
const SCRAMBLE_FROM := 420.0
## The most of a line the noise eats on the way in (CrewChannel.scramble_share), just outside
## CUT_WITHIN: a character or two, so the player half-notices rather than reads static.
const MAX_SHARE := 0.03
## The signal that gives MAX_SHARE: the weakest it gets before the cut.
const FAINTEST := CrewChannel.CLEAR_FROM * (1.0 - MAX_SHARE / CrewChannel.MAX_SCRAMBLE)


## The crew signal (RobotRadio.crew_signal, 0..1) with the ship `distance` px from the
## container: clear (1) from SCRAMBLE_FROM out, from CrewChannel.CLEAR_FROM down to FAINTEST
## as it closes in, and 0 (NO CARRIER) within CUT_WITHIN.
static func signal_at(distance: float) -> float:
	if distance >= SCRAMBLE_FROM:
		return 1.0
	if distance <= CUT_WITHIN:
		return 0.0
	var t := inverse_lerp(CUT_WITHIN, SCRAMBLE_FROM, distance)
	return lerpf(FAINTEST, CrewChannel.CLEAR_FROM, t)


## The artifact container in `tree`, or null.
static func find(tree: SceneTree) -> Node2D:
	return tree.get_first_node_in_group(GROUP) as Node2D if tree else null


## The artifact container in a hold aboard (not out in the frozen world as Freight, once
## towed out: ScrapBlock.tallow), or null.
static func find_aboard(tree: SceneTree) -> Node2D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group(GROUP):
		if not node.is_in_group(&"freight"):
			return node as Node2D
	return null


## Whether `ship` has the container on its nose (its `freight`).
static func carried_by(ship: Node2D) -> bool:
	if ship == null or not is_instance_valid(ship):
		return false
	var held: Variant = ship.get("freight")
	return held is Node and is_instance_valid(held) and (held as Node).is_in_group(GROUP)


## The crew signal for `ship` aboard: 0 with the container on its nose, else by its distance
## to the container (signal_at), and clear (1) with no container about.
static func signal_for(ship: Node2D) -> float:
	if ship == null or not ship.is_inside_tree():
		return 1.0
	if carried_by(ship):
		return 0.0
	var box := find_aboard(ship.get_tree())
	if box == null:
		return 1.0
	return signal_at(ship.global_position.distance_to(box.global_position))
