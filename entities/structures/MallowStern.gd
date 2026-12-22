extends TallowArt
class_name MallowStern

const H := 172.0
const MIDDLE := Vector2(-800, 0)
const ORBIT_RADII := 1.72
const START_DEGREES := 260.0
const LIE := 0.35

var planet: Planet
var angle := deg_to_rad(START_DEGREES)


func _ready() -> void:
	planet = get_parent() as Planet
	z_index = MallowWreck.EDGE_Z
	_place()


func _physics_process(delta: float) -> void:
	var ship := get_tree().get_first_node_in_group("ship") as Ship
	if ship:
		var r := planet.radius * ORBIT_RADII
		var w := PlanetDescent.circular_speed(planet._get_gravity_strength(), r, ship.mass) / r
		angle = wrapf(angle + (w if planet.retrograde else -w) * delta, 0.0, TAU)
	_place()


func _place() -> void:
	var dir := Vector2.from_angle(angle)
	position = dir * planet.radius * ORBIT_RADII
	rotation = angle + PI * 0.5 + LIE
	scale = Vector2.ONE * planet.size_scale * MallowWreck.SIZE
	var descent := planet.get_node_or_null("Descent") as PlanetDescent
	modulate = OrbitalRingSpawner.orbit_look(descent.depth if descent else 1.0)[0]


func _draw() -> void:
	_rng.seed = 77
	draw_set_transform(-MIDDLE)
	_panel(Rect2(-1000, -650, 150, 380), true, 0.55)
	_stump(-764, -190, -1)
	_stump(-925, 190, 1)
	for y: float in [-110.0, 0.0, 110.0]:
		_plate([Vector2(-1068, y - 22), Vector2(-1122, y - 42), Vector2(-1122, y + 42), Vector2(-1068, y + 22)], DARK)
		_seam(-1086, y - 28, -1086, y + 28, LIGHT, 1.0)
		_seam(-1105, y - 35, -1105, y + 35, LIGHT, 1.0)
	_box(Rect2(-1072, -160, 42, 320), DARK)
	_seam(-1051, -156, -1051, 156, MID, 5.0)
	_module(-1030, 350, 190)
	_radiator(Rect2(-1000, -150, 130, 120))
	_radiator(Rect2(-1000, 30, 130, 120))
	_windows(Vector2(-806, -108), 5)
	_hazard(Rect2(-840, 150, 130, 8))
	_neck(-680, 72, 140)
	_flange(-604, 184)
	_shell(-596, 150, H, [0.0, 0.0, 0.0, 0.3, 0.55])
	_plate([Vector2(-596, -H), Vector2(-520, -H), Vector2(-534, -132), Vector2(-508, -96), Vector2(-538, -52), Vector2(-526, -20), Vector2(-596, -20)], MID)
	_windows(Vector2(-584, -112), 2)
	_seam(-596, -58, -536, -58)

func _stump(x: float, y: float, dir: int) -> void:
	_seam(x, y, x, y + dir * 46, LIGHT, 7.0)
	draw_circle(Vector2(x, y + dir * 24), 11.0, LIGHT)
	draw_circle(Vector2(x, y + dir * 24), 9.0, DARK)
	_seam(x, y + dir * 46, x + 12, y + dir * 62, LIGHT, 3.0)

func _shell(x: float, w: float, h: float, cut: Array) -> void:
	var n := cut.size()
	var pitch := w / n
	for i in n:
		var fx := x + pitch * (i + 0.55)
		var top: float = -h + 2 * h * float(cut[i]) * 0.8 + 40
		_seam(fx, h, fx, top, DARK.lerp(MID, 0.35), 6.0)
	for y: float in [-0.5, 0.0, 0.5]:
		var from := 0
		while from < n and -h + 2 * h * float(cut[from]) > y * h:
			from += 1
		var to := n - 1
		while to > from and -h + 2 * h * float(cut[to]) > y * h:
			to -= 1
		if to > from:
			_seam(x + from * pitch, y * h, x + (to + 0.7) * pitch, y * h, DARK, 7.0)
			_seam(x + from * pitch, y * h - 3, x + (to + 0.7) * pitch, y * h - 3, LIGHT, 1.5)
	for i in n:
		var fx := x + pitch * (i + 0.2)
		var share := float(cut[i])
		var top: float = -h + 2 * h * share
		var c := PackedVector2Array([Vector2(fx, h), Vector2(fx, top + 96)])
		if share < 0.1:
			for k in 6:
				var t := (k + 1) / 6.0
				c.append(Vector2(fx + 30 * t * t, top + 96 - 116 * t + 8 * t * t))
		else:
			c.append(Vector2(fx + 7, top))
		draw_polyline(c, LIGHT, 12.0)
		draw_polyline(c, MID, 8.0)
		var y := h - 16
		while y > top + 104:
			draw_rect(Rect2(fx - 2, y - 7, 4, 7), Colors.SPACE)
			y -= 18
	_box(Rect2(x, h - 10, w, 14), MID, 1.5)

# Local frame of one stretch of hull lying along the ground, centred on hull-x mid
