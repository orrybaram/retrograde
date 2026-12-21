extends MinimapTarget
class_name AsteroidMinimapTarget

# Untyped: naming GateRock here would close a class cycle
var rock: Node2D
var key := ""

func _init(on: Node2D, chart_key: String) -> void:
	rock = on
	key = chart_key

func get_minimap_position() -> Vector2:
	return rock.global_position if is_minimap_visible() else Vector2.ZERO

func is_minimap_visible() -> bool:
	return rock != null and is_instance_valid(rock) and rock.is_inside_tree()

func get_minimap_node() -> Node2D:
	return rock if is_minimap_visible() else null

func echo_world_radius() -> float:
	return float(rock.get("RADIUS")) if is_minimap_visible() else 0.0

func echo_outline() -> PackedVector2Array:
	return rock.global_transform * (rock.get("outline") as PackedVector2Array) if is_minimap_visible() else PackedVector2Array()

func chart_outline() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if is_minimap_visible():
		out.append(echo_outline())
	return out

func charts_on_sight() -> bool:
	return true

func search_key() -> String:
	return key

func chart_label() -> String:
	return Loc.t(&"NAV_ASTEROID")
