extends RefCounted
class_name MinimapTarget


func get_minimap_position() -> Vector2:
	return Vector2.ZERO

func is_minimap_visible() -> bool:
	return true

func hidden_by_layer() -> bool:
	return false

func get_minimap_node() -> Node2D:
	return null

func echo_world_radius() -> float:
	return 0.0

func echo_strength() -> float:
	return 1.0

func echo_outline() -> PackedVector2Array:
	return PackedVector2Array()

func chart_outline() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	return out

func broken_points() -> PackedVector2Array:
	return PackedVector2Array()

func echo_color() -> Color:
	return Colors.SCOPE_ECHO

func is_body() -> bool:
	return false

func echo_is_diamond() -> bool:
	return false

func is_ping() -> bool:
	return false

func is_charted() -> bool:
	return false

const SEARCH_RADIUS := 2250.0

func search_radius() -> float:
	return 0.0

func charts_on_sight() -> bool:
	return false

func search_key() -> String:
	return ""

func chart_label() -> String:
	return Loc.t(&"NAV_CONTACT")

func in_play() -> bool:
	return is_minimap_visible()

func search_center() -> Vector2:
	return get_minimap_position() + search_offset(search_key(), search_radius())

static func search_offset(key: String, radius: float) -> Vector2:
	var h := hash(key)
	var angle := float(h & 0xFFFF) / 65536.0 * TAU
	var reach := lerpf(0.25, 0.7, float((h >> 16) & 0xFFFF) / 65535.0)
	return Vector2.from_angle(angle) * reach * radius
