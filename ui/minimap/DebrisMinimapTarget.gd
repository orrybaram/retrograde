extends MinimapTarget
class_name DebrisMinimapTarget

## MinimapTarget for the junk in an orbital ring: DebrisNodes (cuttable, low value), and scrap no Sweep has found
## yet. Both come back as the same small smudge, so the scope can't tell unfound scrap from
## debris any more than the eye can. Once a Sweep lights scrap up this goes quiet and its
## ResourceMinimapTarget takes over, which rings out as a discovery.

## The same reach as a chunk of scrap (ResourceMinimapTarget.ECHO_RADIUS).
const ECHO_RADIUS := ResourceMinimapTarget.ECHO_RADIUS
const STRENGTH := 0.45

var node: OrbitalNode

func _init(n: OrbitalNode) -> void:
	node = n

func get_minimap_position() -> Vector2:
	if not node or not is_instance_valid(node):
		return Vector2.ZERO
	# Nothing moves in flight: the Calendar places the node when the day turns
	return node.global_position

func echo_world_radius() -> float:
	return ECHO_RADIUS

## Faint: the ring's junk is background, so it mustn't drown what is worth flying to.
func echo_strength() -> float:
	return STRENGTH

func is_minimap_visible() -> bool:
	if not node or not is_instance_valid(node):
		return false
	# Orbital scrap seen from deep space is out of reach: no echo
	if node.untouchable:
		return false
	var scrap := node as ScrapNode
	return scrap == null or scrap.echoes_as_debris()

func hidden_by_layer() -> bool:
	if not node or not is_instance_valid(node) or not node.untouchable:
		return false
	var scrap := node as ScrapNode
	return scrap == null or scrap.echoes_as_debris()

func get_minimap_node() -> Node2D:
	return node
