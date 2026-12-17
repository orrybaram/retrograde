extends Node2D
class_name GravityFieldVisual

const RING_INSET := 100.0

var planet: Planet = null
@export var base_color: Color = Color(0, 0, 0, 0.0): set = _set_base_color
@export var outline_width: float = 3.0: set = _set_outline_width
@export var outline_color: Color = Colors.OUTLINE: set = _set_outline_color
@export var ring_count: int = 6: set = _set_ring_count

func _set_ring_count(v: int) -> void:
	ring_count = max(0, v)
	queue_redraw()

func _ready() -> void:
	planet = NodeUtils.find_parent_of_type(self, Planet)

func _get_radius() -> float:
	if planet:
		return planet.radius
	return 160.0

func _set_base_color(c: Color) -> void:
	base_color = c
	queue_redraw()

func _set_outline_width(v: float) -> void:
	outline_width = max(0.0, v)
	queue_redraw()

func _set_outline_color(c: Color) -> void:
	outline_color = c
	queue_redraw()

static func ring_radius(index: int, count: int, planet_radius: float, max_radius: float) -> float:
	var t := float(index) / float(count - 1) if count > 1 else 1.0
	return lerpf(planet_radius - RING_INSET, max_radius, t)

static func inner_orbit_radius(planet_radius: float, max_radius: float, count: int) -> float:
	for i in count:
		var r := ring_radius(i, count, planet_radius, max_radius)
		if r > planet_radius:
			return r
	return max_radius

func _draw() -> void:
	var planet_radius = _get_radius()
	var max_radius_multiplier = planet.gravity_radius_multiplier if planet else 20.0
	var max_radius = planet_radius * max_radius_multiplier
	var min_radius = planet_radius - RING_INSET
	draw_circle(Vector2.ZERO, max_radius, base_color)

	var fade: float = planet.ring_fade if planet else 1.0
	if fade <= 0.0:
		return
	if outline_width > 0.0 and ring_count > 0 and planet:
		for i in range(ring_count):
			var ring_radius := GravityFieldVisual.ring_radius(i, ring_count, planet_radius, max_radius)

			var opacity_ratio = 1.0 - (float(i) / float(ring_count))
			var ring_alpha = outline_color.a * opacity_ratio * fade

			var ring_color = Color(outline_color.r, outline_color.g, outline_color.b, ring_alpha)
			draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 96, ring_color, outline_width)
