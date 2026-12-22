extends Node2D
class_name MallowWreck

# The crash scar's middle in tools/bake_rook_surface.mjs
const LON := 2.34
const LAT := 0.5
const SIZE := 0.8
const STEP_PX := 0.4
const SHADER := preload("res://entities/structures/MallowWreck.gdshader")
# Under the ships past Rook's edge, over the surface on its disc
const EDGE_Z := -2
const DISC_Z := 1
const AIR_Z := -3
# How far she reaches north and south of LAT
const REACH := 0.42
const AIR_MARGIN := 0.1

var planet: Planet
var visual: PlanetVisual
var halves: Array[MallowHull] = []


func _ready() -> void:
	planet = get_parent() as Planet
	visual = planet.get_node("PlanetVisual") as PlanetVisual
	visual.add_back_air(AIR_Z - visual.z_index)
	for over in [false, true]:
		var hull := MallowHull.new()
		hull.over = over
		hull.ground = planet.authored_radius() / SIZE
		hull.z_index = DISC_Z if over else EDGE_Z
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter(&"over_disc", over)
		mat.set_shader_parameter(&"space_color", Colors.SPACE_BG)
		hull.material = mat
		add_child(hull)
		halves.append(hull)
	_follow()


func _process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	scale = Vector2.ONE * planet.size_scale * SIZE
	var moved := absf(angle_difference(halves[0].turn, visual.drawn_turn)) * planet.radius
	for hull in halves:
		var mat := hull.material as ShaderMaterial
		visual.shade(mat)
		mat.set_shader_parameter(&"centre", planet.global_position)
		mat.set_shader_parameter(&"radius", planet.radius)
		mat.set_shader_parameter(&"edge", 1.0 + visual.outline_width / maxf(planet.radius, 1.0))
		if moved > STEP_PX or (moved > 0.0 and visual.turning <= 0.0):
			hull.turn = visual.drawn_turn
			hull.queue_redraw()
	_part_air(LON + halves[0].turn)


func _part_air(lon: float) -> void:
	var north := Vector2(sin(lon) * cos(LAT - REACH), sin(LAT - REACH)).angle()
	var south := Vector2(sin(lon) * cos(LAT + REACH), sin(LAT + REACH)).angle()
	var half := angle_difference(north, south) * 0.5
	visual.part_air(north + half, absf(half) + AIR_MARGIN, past_edge(lon))


# 1 while any of her stands past Rook's edge, 0 while she is all on its face or behind it
static func past_edge(lon: float) -> float:
	var c := cos(lon)
	return (1.0 - smoothstep(0.81, 0.95, c)) * smoothstep(-0.93, MallowHull.HIDDEN, c)
