extends MinimapTarget
class_name BeltRockMinimapTarget

# A smaller rock is a couple of pixels on the scope: a plain echo, not a shape
const SHAPED_ABOVE := 65.0
const POINTS := 10

static var _coarse := {}

# Untyped: naming BeltRock here would close a class cycle
var rock: Node2D


func _init(on: Node2D) -> void:
	rock = on


func is_minimap_visible() -> bool:
	return rock != null and is_instance_valid(rock) and rock.is_inside_tree()


func get_minimap_position() -> Vector2:
	return rock.global_position if is_minimap_visible() else Vector2.ZERO


func get_minimap_node() -> Node2D:
	return rock if is_minimap_visible() else null


func echo_world_radius() -> float:
	return rock.art.reach() if is_minimap_visible() else 0.0


func echo_outline() -> PackedVector2Array:
	if not is_minimap_visible() or rock.art.reach() < SHAPED_ABOVE:
		return PackedVector2Array()
	return rock.global_transform * coarse(rock.art)


# With over a hundred rocks in range, drawing the full outlines took 13 ms a frame
static func coarse(art: AsteroidArt) -> PackedVector2Array:
	if not _coarse.has(art):
		var points := PackedVector2Array()
		for i in POINTS:
			points.append(art.outline[i * art.outline.size() / POINTS])
		_coarse[art] = points
	return _coarse[art]
