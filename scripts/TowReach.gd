class_name TowReach

## How far out the ship was when its reserve ran out and SRV-7 had to tow it in (Main.tow_home):
## the crew (CrewLines.TOWED) and UNIT-7 (RobotRadio.towed_message) each have their own take on
## a ship dead in sight of the bay, one out in the ring, and one that had strayed past it.

enum Reach { NEAR, MID, FAR }

## Inside this of SRV-7 (px) the ship was all but home: the bay in sight.
const NEAR := 2500.0
## Past this the ship was out beyond the ring (its far edge is about 9600), near where the
## crew yell at strays (CrewChatter.STRAY_AT).
const FAR := 10000.0


static func of(distance: float) -> Reach:
	if distance < NEAR:
		return Reach.NEAR
	if distance < FAR:
		return Reach.MID
	return Reach.FAR


## How far `at` is from SRV-7 (the first of "space_stations"); MID with no station to measure by.
static func from_home(tree: SceneTree, at: Vector2) -> Reach:
	var home := tree.get_first_node_in_group("space_stations") as Node2D
	if home == null:
		return Reach.MID
	return of(at.distance_to(home.global_position))
