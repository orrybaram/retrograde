@tool
extends Node2D
class_name PlanetVisual

const LIGHT_REDRAW_THRESHOLD := 0.002

var planet: Planet = null
var _sun: Node2D = null
@export var base_color: Color = Colors.PLANET_DEFAULT : set = _set_base_color
@export var outline_width: float = 3.0 : set = _set_outline_width
@export var outline_color: Color = Colors.OUTLINE : set = _set_outline_color

@export var light_dir: Vector2 = Vector2.RIGHT : set = _set_light_dir
@export_range(0.0, 1.0) var shadow_strength: float = 0.55 : set = _set_shadow_strength
@export_range(-0.95, 0.95) var terminator_curve: float = 0.25 : set = _set_terminator_curve
@export var shadow_segments: int = 48
@export_range(0.0, 1.0) var glow_strength: float = 0.12 : set = _set_glow_strength
@export_range(0.0, 1.0) var glow_size: float = 0.18 : set = _set_glow_size
@export var glow_segments: int = 64
@export var glow_near_boost: float = 1.6
@export var glow_near_distance: float = 50000.0
@export var glow_far_distance: float = 250000.0
@export var glow_lit_gain: float = 2.5 : set = _set_glow_lit_gain
@export var glow_dark_gain: float = 0.35 : set = _set_glow_dark_gain

var _glow_boost: float = 1.0

var haze := 0.0:
	set(v):
		if not is_equal_approx(haze, v):
			haze = v
			queue_redraw()

const LIMB_INNER := 0.96
const LIMB_OUTER := 1.14
const LIMB_ALPHA := 0.75
const LIMB_COLOR := Color(0.59, 0.8, 0.9)

const SURFACE_SPEED := 30.0
const SURFACE_NEAR := 6.0
const CRATERS := 22
const SPOTS := 5
var _features: Array[Vector3] = []
var _turn := 0.0
# The turn the surface was last drawn at: what rides on it follows this
var drawn_turn := 0.0
var _drift := 0.0
var turning := 1.0
var _surface_disc: Sprite2D = null
# The glow again, behind what stands past the edge; _parted is how much of it, in what sector
var _air: Node2D = null
var _parted := Vector3.ZERO
const PART_FADE := 0.24
const SURFACE_SHADER := preload("res://entities/Planet/PlanetSurface.gdshader")

@export_group("Sun")
@export var sun_corona_size: float = 2.2
@export_range(0.0, 1.0) var sun_corona_strength: float = 0.9
@export var sun_ray_count: int = 28
@export var sun_ray_length: float = 0.7
@export_group("")

var _sun_time: float = 0.0
var _seen: VisibleOnScreenNotifier2D = null

func _ready() -> void:
	planet = NodeUtils.find_parent_of_type(self, Planet)
	if planet:
		base_color = planet.color
		if planet.surface and planet.surface.map:
			_make_surface_disc(planet.surface)
		else:
			_roll_features()
	if _is_sun():
		var additive := CanvasItemMaterial.new()
		additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = additive
		if not Engine.is_editor_hint():
			_seen = VisibleOnScreenNotifier2D.new()
			var reach := _get_radius() * sun_corona_size * 1.1
			_seen.rect = Rect2(-reach, -reach, reach * 2.0, reach * 2.0)
			add_child(_seen)
			var glare := SunGlare.new()
			glare.sun = self
			add_child(glare)

func _process(delta: float) -> void:
	if _is_sun():
		_sun_time += delta
		if _seen == null or _seen.is_on_screen():
			queue_redraw()
		return
	if Engine.is_editor_hint():
		return
	_spin(delta)
	_blow(delta)
	var sun := _get_sun()
	if sun == null:
		return
	var to_sun := sun.global_position - global_position
	var boost := glow_boost_for(to_sun.length(), glow_near_distance, glow_far_distance, glow_near_boost)
	if absf(boost - _glow_boost) > 0.01:
		_glow_boost = boost
		queue_redraw()
	if to_sun.is_zero_approx():
		return
	var local_dir := to_sun.rotated(-global_rotation).normalized()
	if absf(local_dir.angle_to(light_dir)) > LIGHT_REDRAW_THRESHOLD:
		light_dir = local_dir

func _roll_features() -> void:
	if _is_sun():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(planet.planet_name + "#surface")
	var giant := _is_giant()
	for i in (SPOTS if giant else CRATERS):
		var size := rng.randf_range(0.1, 0.22) if giant else 0.06 + pow(rng.randf(), 2.0) * 0.2
		_features.append(Vector3(rng.randf() * TAU, rng.randf_range(-1.1, 1.1) if giant else rng.randf_range(-1.3, 1.3), size))

func _make_surface_disc(surface: PlanetSurface) -> void:
	_surface_disc = Sprite2D.new()
	_surface_disc.name = "SurfaceDisc"
	_surface_disc.texture = surface.map
	_surface_disc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_surface_disc.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE_SHADER
	var craters := surface.craters.slice(0, PlanetSurface.MAX_CRATERS)
	mat.set_shader_parameter(&"crater_count", craters.size())
	craters.resize(PlanetSurface.MAX_CRATERS)
	mat.set_shader_parameter(&"craters", craters)
	mat.set_shader_parameter(&"space_color", Colors.SPACE_BG)
	mat.set_shader_parameter(&"tilt", surface.tilt)
	mat.set_shader_parameter(&"dust", surface.dust)
	_surface_disc.material = mat
	add_child(_surface_disc)

func _sync_surface_disc(radius: float) -> void:
	var size := _surface_disc.texture.get_size()
	_surface_disc.scale = Vector2(radius * 2.0 / size.x, radius * 2.0 / size.y)
	var mat := _surface_disc.material as ShaderMaterial
	shade(mat)
	drawn_turn = _turn
	mat.set_shader_parameter(&"turn", _turn)
	mat.set_shader_parameter(&"outline_color", _outline_ring_color())
	mat.set_shader_parameter(&"outline_share", maxf(outline_width * (1.0 - haze), 1.0) / maxf(radius, 1.0) if outline_width > 0.0 else 0.0)

func shade(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter(&"light_dir", light_dir)
	mat.set_shader_parameter(&"terminator_curve", terminator_curve)
	mat.set_shader_parameter(&"shadow_strength", shadow_strength)
	mat.set_shader_parameter(&"haze", haze)

func _outline_ring_color() -> Color:
	return Color(outline_color, outline_color.a * clampf(1.0 - haze * 1.2, 0.15, 1.0))

func _is_giant() -> bool:
	return planet != null and (planet.planet_type == Planet.PlanetType.GAS_GIANT \
			or planet.planet_type == Planet.PlanetType.ICE_GIANT)

func _blow(delta: float) -> void:
	if _surface_disc == null or planet.surface.dust <= 0.0:
		return
	_drift = wrapf(_drift + delta * SURFACE_SPEED / maxf(planet.authored_radius(), 1.0), 0.0, TAU)
	(_surface_disc.material as ShaderMaterial).set_shader_parameter(&"drift", _drift)

func _spin(delta: float) -> void:
	if (_features.is_empty() and _surface_disc == null) or turning <= 0.0:
		return
	_turn = wrapf(_turn + delta * turning * SURFACE_SPEED / maxf(planet.authored_radius(), 1.0), 0.0, TAU)
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	if ship and ship.global_position.distance_to(global_position) <= planet.radius * SURFACE_NEAR:
		queue_redraw()

static func feature_on_disc(lon: float, lat: float, turn: float, radius: float) -> Array:
	var facing := cos(lon + turn)
	var at := Vector2(sin(lon + turn) * cos(lat), sin(lat) * 0.9) * radius
	return [at, facing]

static func edge_fade(from_centre: float, reach: float, radius: float) -> float:
	var room := radius * 0.98 - from_centre - reach
	return clampf(room / maxf(reach * 0.5, 1.0), 0.0, 1.0)

func _is_sun() -> bool:
	return planet != null and planet.planet_type == Planet.PlanetType.SUN

func _get_sun() -> Node2D:
	if is_instance_valid(_sun):
		return _sun
	_sun = null
	for node in get_tree().get_nodes_in_group("planets"):
		if node is Planet and node.planet_type == Planet.PlanetType.SUN:
			_sun = node
			break
	return _sun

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

func _set_light_dir(v: Vector2) -> void:
	light_dir = v.normalized()
	queue_redraw()

func _set_shadow_strength(v: float) -> void:
	shadow_strength = clampf(v, 0.0, 1.0)
	queue_redraw()

func _set_terminator_curve(v: float) -> void:
	terminator_curve = clampf(v, -0.95, 0.95)
	queue_redraw()

func _set_glow_strength(v: float) -> void:
	glow_strength = clampf(v, 0.0, 1.0)
	queue_redraw()

func _set_glow_size(v: float) -> void:
	glow_size = clampf(v, 0.0, 1.0)
	queue_redraw()

func _set_glow_lit_gain(v: float) -> void:
	glow_lit_gain = maxf(0.0, v)
	queue_redraw()

func _set_glow_dark_gain(v: float) -> void:
	glow_dark_gain = maxf(0.0, v)
	queue_redraw()

static func glow_side_gain(dir: Vector2, to_light: Vector2, lit_gain: float, dark_gain: float) -> float:
	if to_light.is_zero_approx():
		return 1.0
	var t := (dir.normalized().dot(to_light.normalized()) + 1.0) * 0.5
	return lerpf(dark_gain, lit_gain, t * t)

static func glow_boost_for(distance: float, near: float, far: float, near_boost: float) -> float:
	if far <= near:
		return near_boost if distance <= near else 1.0
	var t := clampf((distance - near) / (far - near), 0.0, 1.0)
	return lerpf(near_boost, 1.0, t)

static func build_shadow_polygon(radius: float, to_light: Vector2, curve: float, segments: int = 48) -> PackedVector2Array:
	var points := PackedVector2Array()
	if radius <= 0.0 or to_light.is_zero_approx():
		return points
	var away := -to_light.normalized()
	var side := away.orthogonal()
	var n := maxi(segments, 4)
	for i in n + 1:
		var t := -PI / 2.0 + PI * float(i) / float(n)
		points.append((away * cos(t) + side * sin(t)) * radius)
	for i in range(n - 1, 0, -1):
		var t := -PI / 2.0 + PI * float(i) / float(n)
		points.append((away * cos(t) * curve + side * sin(t)) * radius)
	return points

static func add_radial_gradient(canvas_item: RID, stops: Array, segments: int, gains := PackedFloat32Array(), behind := PackedFloat32Array(), back := false) -> void:
	if stops.size() < 2:
		return
	var n := maxi(segments, 8)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var dirs: Array[Vector2] = []
	for i in n:
		dirs.append(Vector2.from_angle(TAU * i / n))
	var use_gains := gains.size() == n
	for stop in stops:
		for i in n:
			points.append(dirs[i] * float(stop[0]))
			var c: Color = stop[1]
			if use_gains:
				c.a = clampf(c.a * gains[i], 0.0, 1.0)
			if behind.size() == n:
				c.a = parted_alpha(c.a, behind[i], back)
			colors.append(c)
	for ring in stops.size() - 1:
		var a0 := ring * n
		var b0 := (ring + 1) * n
		for i in n:
			var j := (i + 1) % n
			indices.append_array([a0 + i, a0 + j, b0 + j, a0 + i, b0 + j, b0 + i])
	RenderingServer.canvas_item_add_triangle_array(canvas_item, indices, points, colors)

static func glare_alpha_for(distance: float, radius: float, reach: float, max_alpha: float) -> float:
	if radius <= 0.0 or reach <= 1.0:
		return 0.0
	var t := clampf((distance - radius) / (radius * (reach - 1.0)), 0.0, 1.0)
	return max_alpha * pow(1.0 - t, 3.0)

func _draw() -> void:
	var radius = _get_radius()

	if _is_sun():
		_draw_sun(radius)
		return

	var fill := _hazed(base_color)

	_draw_air(self)
	if _air:
		_air.queue_redraw()

	if _surface_disc:
		_sync_surface_disc(radius)
	else:
		draw_circle(Vector2.ZERO, radius, fill)
		_draw_surface(radius, fill)

	if shadow_strength > 0.0 and _surface_disc == null:
		var shadow_color := fill.lerp(Colors.SPACE_BG, shadow_strength)
		shadow_color.a = base_color.a
		var poly := build_shadow_polygon(radius, light_dir, terminator_curve, shadow_segments)
		if poly.size() >= 3:
			draw_colored_polygon(poly, shadow_color)

	if outline_width > 0.0:
		var ring := _outline_ring_color()
		var width := maxf(outline_width * (1.0 - haze), 1.0)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, ring, width)

func _hazed(c: Color) -> Color:
	var out := c.lerp(Colors.SPACE_BG, haze)
	out.a = c.a
	return out

func add_back_air(z: int) -> void:
	_air = Node2D.new()
	_air.name = "Air"
	_air.z_index = z
	_air.draw.connect(func() -> void: _draw_air(_air))
	add_child(_air)
	queue_redraw()

# Moves `share` of the glow behind the sector `half` radians either side of `middle`
func part_air(middle: float, half: float, share: float) -> void:
	var next := Vector3(middle, half, share) if share > 0.0 else Vector3.ZERO
	if next.is_equal_approx(_parted):
		return
	_parted = next
	queue_redraw()

func behind_at(angle: float) -> float:
	var past := absf(angle_difference(angle, _parted.x)) - _parted.y
	return _parted.z * (1.0 - smoothstep(0.0, PART_FADE, past))

# The two layers over each other come to the same glow as one
static func parted_alpha(alpha: float, behind: float, back: bool) -> float:
	var over := alpha * (1.0 - behind)
	return (alpha - over) / maxf(1.0 - over, 0.001) if back else over

func _behind_all(n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = behind_at(TAU * i / n)
	return out

func _draw_air(on: CanvasItem) -> void:
	if on == _air and _parted.z <= 0.0:
		return
	var radius := _get_radius()
	if glow_strength > 0.0 and glow_size > 0.0:
		_draw_glow(on, radius)
	_draw_limb(on, radius)

func _draw_limb(on: CanvasItem, radius: float) -> void:
	var alpha := LIMB_ALPHA * (1.0 - haze * 0.4)
	var n := maxi(glow_segments, 8)
	var gains := PackedFloat32Array()
	gains.resize(n)
	for i in n:
		gains[i] = glow_side_gain(Vector2.from_angle(TAU * i / n), light_dir, 1.3, 0.6)
	add_radial_gradient(on.get_canvas_item(), [
		[radius * LIMB_INNER, Color(LIMB_COLOR, alpha)],
		[lerpf(radius * LIMB_INNER, radius * LIMB_OUTER, 0.35), Color(LIMB_COLOR, alpha * 0.53)],
		[radius * LIMB_OUTER, Color(LIMB_COLOR, 0.0)],
	], n, gains, _behind_all(n), on == _air)

func _draw_surface(radius: float, fill: Color) -> void:
	var giant := _is_giant()
	var pit := Color(fill.darkened(0.45), 0.6)
	var rim := Color(fill.lightened(0.35), 0.5)
	var spot := Color(fill.lightened(0.25), 0.55)
	for f in _features:
		var on := feature_on_disc(f.x, f.y, _turn, radius)
		var facing: float = on[1]
		if facing < 0.05:
			continue
		var size := f.z * radius
		var squash := Vector2(facing * 1.6, cos(f.y) * 0.7) if giant else Vector2(facing, cos(f.y))
		var fade := edge_fade((on[0] as Vector2).length(), size * maxf(squash.x, squash.y), radius)
		if fade <= 0.0:
			continue
		draw_set_transform(on[0], 0.0, squash)
		if giant:
			draw_circle(Vector2.ZERO, size, Color(spot, spot.a * fade))
			continue
		draw_circle(Vector2.ZERO, size, Color(pit, pit.a * fade))
		var lit := light_dir.angle()
		draw_arc(Vector2.ZERO, size, lit - PI * 0.5, lit + PI * 0.5, 16, Color(rim, rim.a * fade), maxf(radius * 0.012, 1.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_glow(on: CanvasItem, radius: float) -> void:
	var outer := radius * (1.0 + glow_size)
	var strength := glow_strength * _glow_boost
	var n := maxi(glow_segments, 8)
	var gains := PackedFloat32Array()
	gains.resize(n)
	for i in n:
		gains[i] = glow_side_gain(Vector2.from_angle(TAU * i / n), light_dir, glow_lit_gain, glow_dark_gain)
	add_radial_gradient(on.get_canvas_item(), [
		[radius, Color(_hazed(base_color), base_color.a * strength)],
		[lerpf(radius, outer, 0.35), Color(_hazed(base_color), base_color.a * strength * 0.35)],
		[outer, Color(_hazed(base_color), 0.0)],
	], n, gains, _behind_all(n), on == _air)

func _draw_sun(radius: float) -> void:
	var ci := get_canvas_item()
	var hot := Colors.CREAM
	var warm := base_color
	var ember := Colors.ORANGE
	var pulse := 1.0 + 0.04 * sin(_sun_time * 0.9) + 0.02 * sin(_sun_time * 2.3)
	var reach := radius * sun_corona_size * pulse
	var s := sun_corona_strength

	add_radial_gradient(ci, [
		[radius, Color(hot, s)],
		[lerpf(radius, reach, 0.08), Color(warm, s * 0.7)],
		[lerpf(radius, reach, 0.25), Color(warm, s * 0.35)],
		[lerpf(radius, reach, 0.55), Color(ember, s * 0.12)],
		[reach, Color(ember, 0.0)],
	], 96)

	var n := maxi(sun_ray_count, 0)
	for i in n:
		var phase := float(i) * 2.399
		var angle := TAU * float(i) / float(n) + _sun_time * 0.015 + 0.08 * sin(phase)
		var long_ray := 1.0 if i % 2 == 0 else 0.55
		var length := radius * sun_ray_length * long_ray * (0.65 + 0.35 * sin(_sun_time * 0.6 + phase))
		var half_width := PI / float(n) * 0.35
		var base_a := Vector2.from_angle(angle - half_width) * radius * 0.98
		var base_b := Vector2.from_angle(angle + half_width) * radius * 0.98
		var tip := Vector2.from_angle(angle) * (radius + length)
		draw_polygon(
			PackedVector2Array([base_a, tip, base_b]),
			PackedColorArray([Color(hot, 0.45), Color(warm, 0.0), Color(hot, 0.45)]))

	add_radial_gradient(ci, [
		[0.0, hot],
		[radius * 0.55, hot],
		[radius * 0.85, hot.lerp(warm, 0.5)],
		[radius, warm],
	], 96)
