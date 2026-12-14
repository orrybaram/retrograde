extends RefCounted
class_name MinimapTarget

## Something the minimap's sonar can find (Minimap). A target says only where it is, how
## big it is, and whether it answers the beam with a ping; the minimap draws every one
## the same way, so size is all that tells them apart.

## The target's world position.
func get_minimap_position() -> Vector2:
	return Vector2.ZERO

## Whether the sonar can find it right now.
func is_minimap_visible() -> bool:
	return true

## Whether it would be on the scope but for the layer the ship is in (orbital scrap seen
## from deep space). The scope knows it is there, so sinking into orbit is not a discovery.
func hidden_by_layer() -> bool:
	return false

## The node it stands for (the nav target rings its echo).
func get_minimap_node() -> Node2D:
	return null

## How big the thing is, world px (a radius). The echo is drawn to scale, down to
## Minimap.ECHO_MIN_PX, so most small things come back the same size.
func echo_world_radius() -> float:
	return 0.0

## How strongly its echo comes back, 0..1: scales the smudge's brightness and flash.
func echo_strength() -> float:
	return 1.0

## Its outline, world space, for something big enough that its shape matters on the scope:
## the echo comes back as this shape rather than a round smudge. Empty for a smudge.
func echo_outline() -> PackedVector2Array:
	return PackedVector2Array()

## Its outline on the chart, world space, for something charted big enough that its shape
## matters: closed contours, traced in echo_color once it is HOME_MIN_PX across on the scope.
## Empty for a plain ring or diamond.
func chart_outline() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	return out

## Broken parts of a charted outline, world space: each a red square on it. Empty for most.
func broken_points() -> PackedVector2Array:
	return PackedVector2Array()

## The colour it comes back in, and is charted in: the scope's mustard, unless it is
## something to tell apart (a planet, home, a friend, cargo).
func echo_color() -> Color:
	return Colors.SCOPE_ECHO

## A planet: comes back as a disc at true scale rather than a smudge.
func is_body() -> bool:
	return false

## Comes back as a diamond rather than a smudge: home, so it can be picked out.
func echo_is_diamond() -> bool:
	return false

## Answers the beam with a ping (a hollow ring) rather than a solid echo.
func is_ping() -> bool:
	return false

## Charted rather than found: its place is known, so it is drawn steady at its live
## position every frame instead of waiting on the beam (Minimap._draw_chart).
func is_charted() -> bool:
	return false

## The search radius every heard-but-not-placed thing uses, world px.
const SEARCH_RADIUS := 2250.0

## How far off it can be heard but not placed, world px: the radius of the `? ? ?` search
## area the chart draws for it (SystemMap) until it has been in the game camera's view
## (Progress.PINPOINTED). 0 for no area: most things are only on the scope.
func search_radius() -> float:
	return 0.0

## What its search area is known by: the PINPOINTED key, and the seed of the area's offset.
func search_key() -> String:
	return ""

## Once its area has closed, the chart marks the thing itself (Minimap.located), under this
## name, and the mark can be set as a waypoint.
func chart_label() -> String:
	return "CONTACT"

## Whether the thing is still worth a mark on the chart once it has been located. Gone
## once it is out of play: a part seated in its Mount, a find fully worked.
func in_play() -> bool:
	return is_minimap_visible()

## The search area's centre: where the thing is, plus a fixed offset from its key, so the
## thing is always inside the area but never at its middle. It rides with the target, so
## an area over a part on a planet drifts with the planet as the days turn.
func search_center() -> Vector2:
	return get_minimap_position() + search_offset(search_key(), search_radius())

## The search area's fixed offset from the thing it hides: a pure hash of `key`, never a
## roll (RNG.rng stays untouched), between 0.25 and 0.7 of `radius` in a direction of its own.
static func search_offset(key: String, radius: float) -> Vector2:
	var h := hash(key)
	var angle := float(h & 0xFFFF) / 65536.0 * TAU
	var reach := lerpf(0.25, 0.7, float((h >> 16) & 0xFFFF) / 65535.0)
	return Vector2.from_angle(angle) * reach * radius
